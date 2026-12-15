import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class LibraryScanner: @unchecked Sendable {
    public static let shared = LibraryScanner()
    private init() {}

    private let supportedExts: Set<String> = [
        "flac", "mp3", "m4a", "m4b", "aac", "alac", "wav", "aif", "aiff", "dsf", "dff", "ape", "wma"
    ]

    private let dbPath: String = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".walkman_library_cache.db").path
    }()

    private func getDB() -> OpaquePointer? {
        var db: OpaquePointer?
        if sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) != SQLITE_OK {
            return nil
        }
        sqlite3_exec(db, "PRAGMA journal_mode = WAL;", nil, nil, nil)
        sqlite3_exec(db, "PRAGMA synchronous = NORMAL;", nil, nil, nil)
        sqlite3_exec(db, """
            CREATE TABLE IF NOT EXISTS tracks_cache (
                full_path TEXT PRIMARY KEY,
                mtime REAL,
                size INTEGER,
                format TEXT,
                title TEXT,
                artist TEXT,
                album TEXT,
                track_num TEXT,
                year TEXT,
                genre TEXT,
                duration_seconds REAL,
                bitrate_kbps INTEGER,
                sample_rate INTEGER,
                bits_per_sample INTEGER,
                has_artwork INTEGER,
                relative_path TEXT,
                date_added REAL
            );
            CREATE INDEX IF NOT EXISTS idx_cache_path ON tracks_cache(full_path);
        """, nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN date_added REAL DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN is_senseme INTEGER DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN senseme_bpm REAL DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN senseme_valence REAL DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN senseme_arousal REAL DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN senseme_channels TEXT DEFAULT '';", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN senseme_highlight_sec REAL DEFAULT 0;", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN album_artist TEXT DEFAULT '';", nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE tracks_cache ADD COLUMN album_artist_checked INTEGER DEFAULT 0;", nil, nil, nil)
        return db
    }

    /// Computes a clean Walkman-relative path from an absolute track path and its scanned root directory (`MUSIC` or `LEARNING`).
    public static func extractRelativePath(fullPath: String, baseDirPath: String) -> String {
        WalkmanEngine.canonicalPlaylistRelativePath(fullPath, baseDirPath: baseDirPath)
    }

    /// Repairs legacy SQLite `relative_path` values poisoned with `Volumes/<Drive>/MUSIC/...` or leading root prefixes.
    public static func repairRelativePathIfNeeded(_ storedRelPath: String, fullPath: String, baseDirPath: String? = nil) -> String {
        guard WalkmanEngine.needsPathCanonicalization(storedRelPath) else {
            return storedRelPath
        }
        let repaired = WalkmanEngine.canonicalPlaylistRelativePath(fullPath, baseDirPath: baseDirPath)
        if !repaired.isEmpty {
            return repaired
        }
        let fallback = WalkmanEngine.canonicalPlaylistRelativePath(storedRelPath, baseDirPath: baseDirPath)
        return fallback.isEmpty ? storedRelPath : fallback
    }

    private func persistRepairedRelativePaths(_ updates: [(fullPath: String, relPath: String)], using existingDB: OpaquePointer? = nil) {
        guard !updates.isEmpty else { return }
        let ownsDB = (existingDB == nil)
        guard let db = existingDB ?? getDB() else { return }
        defer {
            if ownsDB {
                sqlite3_close(db)
            }
        }
        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
        let sql = "UPDATE tracks_cache SET relative_path = ? WHERE full_path = ?;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            for row in updates {
                sqlite3_bind_text(stmt, 1, (row.relPath as NSString).utf8String, -1, SQLITE_TRANSIENT)
                sqlite3_bind_text(stmt, 2, (row.fullPath as NSString).utf8String, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
                sqlite3_reset(stmt)
            }
            sqlite3_finalize(stmt)
        }
        sqlite3_exec(db, "COMMIT;", nil, nil, nil)
    }

    public func scan(musicDir: URL, additionalDirs: [URL] = []) async -> (tracks: [Track], albums: [String], artists: [String]) {
        var allDirs: [URL] = [musicDir]
        for dir in additionalDirs {
            if !allDirs.contains(dir) {
                allDirs.append(dir)
            }
        }
        return await scan(directories: allDirs)
    }

    public func scan(directories: [URL]) async -> (tracks: [Track], albums: [String], artists: [String]) {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                let fileManager = FileManager.default
                let validDirs = directories.filter { fileManager.fileExists(atPath: $0.path) }
                guard !validDirs.isEmpty else {
                    continuation.resume(returning: ([], [], []))
                    return
                }

                var cachedTracks: [String: Track] = [:]
                var cachedMtimes: [String: Double] = [:]
                var cachedSizes: [String: Int64] = [:]
                var cachedAlbumArtistChecked: [String: Bool] = [:]
                var albumsSet = Set<String>()
                var artistsSet = Set<String>()
                var repairedRelPathRows: [(fullPath: String, relPath: String)] = []

                // 1. Read existing cache from SQLite
                if let db = self.getDB() {
                    let query = """
                    SELECT full_path, mtime, size, format, title, artist, album, track_num, year, genre,
                           duration_seconds, bitrate_kbps, sample_rate, bits_per_sample, has_artwork, relative_path, date_added,
                           is_senseme, senseme_bpm, senseme_valence, senseme_arousal, senseme_channels, senseme_highlight_sec,
                           album_artist, album_artist_checked
                    FROM tracks_cache
                    WHERE full_path LIKE ?;
                    """
                    for dir in validDirs {
                        var stmt: OpaquePointer?
                        let searchPrefix = "\(dir.path)/%"
                        if sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK {
                            sqlite3_bind_text(stmt, 1, (searchPrefix as NSString).utf8String, -1, SQLITE_TRANSIENT)
                            while sqlite3_step(stmt) == SQLITE_ROW {
                                let fPath = String(cString: sqlite3_column_text(stmt, 0))
                                let mtime = sqlite3_column_double(stmt, 1)
                                let size = sqlite3_column_int64(stmt, 2)
                                cachedMtimes[fPath] = mtime
                                cachedSizes[fPath] = size
                                let fmt = String(cString: sqlite3_column_text(stmt, 3))
                                let title = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
                                let artist = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? "Unknown Artist"
                                let album = sqlite3_column_text(stmt, 6).map { String(cString: $0) } ?? "Unknown Album"
                                let trackNum = sqlite3_column_text(stmt, 7).map { String(cString: $0) } ?? ""
                                let year = sqlite3_column_text(stmt, 8).map { String(cString: $0) } ?? ""
                                let genre = sqlite3_column_text(stmt, 9).map { String(cString: $0) } ?? ""
                                let duration = sqlite3_column_double(stmt, 10)
                                let bitrate = Int(sqlite3_column_int(stmt, 11))
                                let sampleRate = Int(sqlite3_column_int(stmt, 12))
                                let bitsPerSample = Int(sqlite3_column_int(stmt, 13))
                                let hasArt = sqlite3_column_int(stmt, 14) != 0
                                let rawRelPath = sqlite3_column_text(stmt, 15).map { String(cString: $0) } ?? URL(fileURLWithPath: fPath).lastPathComponent
                                let relPath = Self.repairRelativePathIfNeeded(rawRelPath, fullPath: fPath, baseDirPath: dir.path)
                                if relPath != rawRelPath {
                                    repairedRelPathRows.append((fullPath: fPath, relPath: relPath))
                                }
                                let dateAddedSec = sqlite3_column_double(stmt, 16)
                                let effectiveAdded = dateAddedSec > 0 ? dateAddedSec : mtime
                                let dateAdded = Date(timeIntervalSince1970: effectiveAdded > 0 ? effectiveAdded : CFAbsoluteTimeGetCurrent() + 978307200.0)

                                let isSenseMe = sqlite3_column_int(stmt, 17) != 0
                                let sBpm = sqlite3_column_double(stmt, 18)
                                let sValence = sqlite3_column_double(stmt, 19)
                                let sArousal = sqlite3_column_double(stmt, 20)
                                let channelsStr = sqlite3_column_text(stmt, 21).map { String(cString: $0) } ?? ""
                                let sChannels = channelsStr.isEmpty ? [] : channelsStr.components(separatedBy: ",")
                                let sHighlight = sqlite3_column_double(stmt, 22)
                                let rawAlbumArtist = sqlite3_column_text(stmt, 23).map { String(cString: $0) } ?? ""
                                let aaChecked = sqlite3_column_int(stmt, 24) != 0
                                cachedAlbumArtistChecked[fPath] = aaChecked || !rawAlbumArtist.isEmpty

                                let cleanTitle = WalkmanEngine.sanitizeWalkmanText(title)
                                let cleanArtist = WalkmanEngine.sanitizeWalkmanText(artist, stripExplicitMarkers: false)
                                let cleanAlbumArtist = WalkmanEngine.sanitizeWalkmanText(rawAlbumArtist, stripExplicitMarkers: false)
                                let cleanAlbum = WalkmanEngine.sanitizeWalkmanText(album)
                                let fallbackTitle = WalkmanEngine.sanitizeWalkmanText(URL(fileURLWithPath: fPath).deletingPathExtension().lastPathComponent)

                                let tr = Track(
                                    filename: URL(fileURLWithPath: fPath).lastPathComponent,
                                    relativePath: relPath,
                                    fullPath: fPath,
                                    format: fmt,
                                    title: cleanTitle.isEmpty ? (fallbackTitle.isEmpty ? "Unknown Track" : fallbackTitle) : cleanTitle,
                                    artist: cleanArtist.isEmpty ? "Unknown Artist" : cleanArtist,
                                    albumArtist: cleanAlbumArtist,
                                    album: cleanAlbum.isEmpty ? "Unknown Album" : cleanAlbum,
                                    trackNum: trackNum.trimmingCharacters(in: CharacterSet(charactersIn: " '\"")),
                                    year: year,
                                    genre: genre,
                                    durationSeconds: duration,
                                    bitrateKbps: bitrate,
                                    sampleRate: sampleRate,
                                    bitsPerSample: bitsPerSample,
                                    hasArtwork: hasArt,
                                    sizeBytes: size,
                                    dateAdded: dateAdded,
                                    isSenseMeAnalyzed: isSenseMe,
                                    senseMeBpm: sBpm > 0 ? sBpm : nil,
                                    senseMeValence: isSenseMe ? sValence : nil,
                                    senseMeArousal: isSenseMe ? sArousal : nil,
                                    senseMeChannels: sChannels,
                                    senseMeHighlightSec: sHighlight > 0 ? sHighlight : nil
                                )
                                cachedTracks[fPath] = tr
                            }
                            sqlite3_finalize(stmt)
                        }
                    }
                    if !repairedRelPathRows.isEmpty {
                        self.persistRepairedRelativePaths(repairedRelPathRows, using: db)
                    }
                    sqlite3_close(db)
                }

                // 2. Quickly reconcile with directory entries
                var finalTracks: [Track] = []
                var pendingEnrichment: [(path: String, size: Int64, mtime: Double, relPath: String, ext: String)] = []
                var repairedRows: [(fullPath: String, year: String, genre: String, albumArtist: String)] = []

                for scanDir in validDirs {
                    if let enumerator = fileManager.enumerator(
                        at: scanDir,
                        includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                        options: [.skipsPackageDescendants]
                    ) {
                        for case let fileURL as URL in enumerator {
                            let filename = fileURL.lastPathComponent
                            if filename.hasPrefix("._") || filename.hasPrefix(".") { continue }

                            let ext = fileURL.pathExtension.lowercased()
                            guard self.supportedExts.contains(ext) else { continue }

                            let fullPath = fileURL.path
                            let rValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                            let curMtime = rValues?.contentModificationDate?.timeIntervalSince1970 ?? 0
                            let curSize = Int64(rValues?.fileSize ?? 0)
                            let cachedMtime = cachedMtimes[fullPath] ?? 0
                            let cachedSize = cachedSizes[fullPath] ?? 0

                            if let cached = cachedTracks[fullPath], cached.durationSeconds > 0,
                               abs(cachedMtime - curMtime) < 1.0, cachedSize == curSize {
                                // Fast-enrich cached track if missing year/genre or legacy row without album_artist check
                                let needsAlbumArtistCheck = cached.albumArtist.isEmpty && !(cachedAlbumArtistChecked[fullPath] ?? false)
                                if cached.year.isEmpty || cached.genre.isEmpty || needsAlbumArtistCheck {
                                    if let meta = AudioTagger.shared.readMetadata(fileURL: fileURL) {
                                        var updatedTrack = cached
                                        var didChange = false
                                        if updatedTrack.year.isEmpty && !meta.year.isEmpty {
                                            updatedTrack.year = meta.year
                                            didChange = true
                                        }
                                        if updatedTrack.genre.isEmpty && !meta.genre.isEmpty {
                                            updatedTrack.genre = meta.genre
                                            didChange = true
                                        }
                                        let cleanAA = WalkmanEngine.sanitizeWalkmanText(meta.albumArtist, stripExplicitMarkers: false)
                                        if updatedTrack.albumArtist.isEmpty && !cleanAA.isEmpty {
                                            updatedTrack.albumArtist = cleanAA
                                            didChange = true
                                        }
                                        if didChange || needsAlbumArtistCheck {
                                            finalTracks.append(updatedTrack)
                                            artistsSet.insert(updatedTrack.artist)
                                            albumsSet.insert("\(updatedTrack.artist) - \(updatedTrack.album)")
                                            repairedRows.append((fullPath, updatedTrack.year, updatedTrack.genre, updatedTrack.albumArtist))
                                            continue
                                        }
                                    }
                                }
                                finalTracks.append(cached)
                                artistsSet.insert(cached.artist)
                                albumsSet.insert("\(cached.artist) - \(cached.album)")
                            } else {
                                let relPath = Self.extractRelativePath(fullPath: fullPath, baseDirPath: scanDir.path)
                                pendingEnrichment.append((fullPath, curSize, curMtime, relPath, ext))
                            }
                        }
                    }
                }

                // Batch-update any repaired rows with restored year/genre/album_artist
                if !repairedRows.isEmpty {
                    if let db = self.getDB() {
                        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
                        let updateSql = "UPDATE tracks_cache SET year = ?, genre = ?, album_artist = ?, album_artist_checked = 1 WHERE full_path = ?;"
                        var uStmt: OpaquePointer?
                        if sqlite3_prepare_v2(db, updateSql, -1, &uStmt, nil) == SQLITE_OK {
                            for row in repairedRows {
                                sqlite3_bind_text(uStmt, 1, (row.year as NSString).utf8String, -1, SQLITE_TRANSIENT)
                                sqlite3_bind_text(uStmt, 2, (row.genre as NSString).utf8String, -1, SQLITE_TRANSIENT)
                                sqlite3_bind_text(uStmt, 3, (row.albumArtist as NSString).utf8String, -1, SQLITE_TRANSIENT)
                                sqlite3_bind_text(uStmt, 4, (row.fullPath as NSString).utf8String, -1, SQLITE_TRANSIENT)
                                sqlite3_step(uStmt)
                                sqlite3_reset(uStmt)
                            }
                            sqlite3_finalize(uStmt)
                        }
                        sqlite3_exec(db, "COMMIT;", nil, nil, nil)
                        sqlite3_close(db)
                    }
                }

                // 3. Fast-enrich any uncached files
                if !pendingEnrichment.isEmpty {
                    var newRows: [Track] = []
                    let db = self.getDB()
                    if let db = db {
                        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
                    }

                    let insertSql = """
                    INSERT OR REPLACE INTO tracks_cache
                    (full_path, mtime, size, format, title, artist, album, track_num, year, genre, duration_seconds, bitrate_kbps, sample_rate, bits_per_sample, has_artwork, relative_path, date_added,
                     is_senseme, senseme_bpm, senseme_valence, senseme_arousal, senseme_channels, senseme_highlight_sec, album_artist, album_artist_checked)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1);
                    """
                    var insStmt: OpaquePointer?
                    if let db = db {
                        sqlite3_prepare_v2(db, insertSql, -1, &insStmt, nil)
                    }

                    for item in pendingEnrichment {
                        var parsed = self.parseAudioFile(path: item.path, size: item.size, ext: item.ext, relPath: item.relPath)
                        
                        // Preserve original dateAdded if track already exists in cache (tag/artwork/lyrics updates must never reset Date Added)
                        if let existing = cachedTracks[item.path], existing.dateAdded.timeIntervalSince1970 > 86400 {
                            parsed.dateAdded = existing.dateAdded
                        }
                        
                        newRows.append(parsed)
                        artistsSet.insert(parsed.artist)
                        albumsSet.insert("\(parsed.artist) - \(parsed.album)")

                        if let insStmt = insStmt {
                            let pStr = (parsed.fullPath as NSString).utf8String
                            let fmtStr = (parsed.format as NSString).utf8String
                            let tStr = (parsed.title as NSString).utf8String
                            let aStr = (parsed.artist as NSString).utf8String
                            let alStr = (parsed.album as NSString).utf8String
                            let trkStr = (parsed.trackNum as NSString).utf8String
                            let yStr = (parsed.year as NSString).utf8String
                            let gStr = (parsed.genre as NSString).utf8String
                            let rStr = (parsed.relativePath as NSString).utf8String
                            let cStr = (parsed.senseMeChannels.joined(separator: ",") as NSString).utf8String

                            sqlite3_bind_text(insStmt, 1, pStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_double(insStmt, 2, item.mtime)
                            sqlite3_bind_int64(insStmt, 3, parsed.sizeBytes)
                            sqlite3_bind_text(insStmt, 4, fmtStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 5, tStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 6, aStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 7, alStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 8, trkStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 9, yStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_text(insStmt, 10, gStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_double(insStmt, 11, parsed.durationSeconds)
                            sqlite3_bind_int(insStmt, 12, Int32(parsed.bitrateKbps))
                            sqlite3_bind_int(insStmt, 13, Int32(parsed.sampleRate))
                            sqlite3_bind_int(insStmt, 14, Int32(parsed.bitsPerSample))
                            sqlite3_bind_int(insStmt, 15, parsed.hasArtwork ? 1 : 0)
                            sqlite3_bind_text(insStmt, 16, rStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_double(insStmt, 17, parsed.dateAdded.timeIntervalSince1970)
                            sqlite3_bind_int(insStmt, 18, parsed.isSenseMeAnalyzed ? 1 : 0)
                            sqlite3_bind_double(insStmt, 19, parsed.senseMeBpm ?? 0)
                            sqlite3_bind_double(insStmt, 20, parsed.senseMeValence ?? 0)
                            sqlite3_bind_double(insStmt, 21, parsed.senseMeArousal ?? 0)
                            sqlite3_bind_text(insStmt, 22, cStr, -1, SQLITE_TRANSIENT)
                            sqlite3_bind_double(insStmt, 23, parsed.senseMeHighlightSec ?? 0)
                            let aaStr = (parsed.albumArtist as NSString).utf8String
                            sqlite3_bind_text(insStmt, 24, aaStr, -1, SQLITE_TRANSIENT)

                            sqlite3_step(insStmt)
                            sqlite3_reset(insStmt)
                        }
                    }

                    if let db = db {
                        sqlite3_exec(db, "COMMIT;", nil, nil, nil)
                        sqlite3_finalize(insStmt)
                        sqlite3_close(db)
                    }

                    finalTracks.append(contentsOf: newRows)
                }

                // Schedule background backfill for any cached tracks missing SenseMe metadata
                self.scheduleSenseMeBackfill(tracks: finalTracks)

                continuation.resume(returning: (
                    tracks: finalTracks,
                    albums: albumsSet.sorted(),
                    artists: artistsSet.sorted()
                ))
            }
        }
    }

    private func parseAudioFile(path: String, size: Int64, ext: String, relPath: String) -> Track {
        var s = stat()
        var dateAdded = Date()
        if stat(path, &s) == 0 {
            let btime = Double(s.st_birthtimespec.tv_sec)
            let mtime = Double(s.st_mtimespec.tv_sec)
            
            // Choose the earliest valid date (min of birth and modify) so editing tags/metadata
            // or re-copying doesn't bump the date to today.
            let chosen: Double
            if btime > 86400 && mtime > 86400 {
                chosen = min(btime, mtime)
            } else if btime > 86400 {
                chosen = btime
            } else if mtime > 86400 {
                chosen = mtime
            } else {
                chosen = 0
            }
            if chosen > 0 {
                dateAdded = Date(timeIntervalSince1970: chosen)
            }
        }

        let parts = relPath.components(separatedBy: "/")
        var defArtist = "Unknown Artist"
        var defAlbum = "Unknown Album"

        if parts.count >= 3 {
            defArtist = parts[0]
            defAlbum = parts[1]
        } else if parts.count == 2 {
            defAlbum = parts[0]
        }

        let stem = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        var defTitle = stem
        var defTrackNum = ""

        if let regex = try? NSRegularExpression(pattern: #"^(\d+)[\.\s\-_]+(.*)$"#, options: []),
           let match = regex.firstMatch(in: stem, range: NSRange(location: 0, length: stem.utf16.count)) {
            if let r1 = Range(match.range(at: 1), in: stem) {
                defTrackNum = String(stem[r1]).trimmingCharacters(in: CharacterSet(charactersIn: "0"))
                if defTrackNum.isEmpty { defTrackNum = "1" }
            }
            if let r2 = Range(match.range(at: 2), in: stem) {
                defTitle = String(stem[r2]).trimmingCharacters(in: .whitespaces)
            }
        }

        let senseMe = SenseMeEngine.shared.inspect(fileURL: URL(fileURLWithPath: path))

        if let info = AudioTagger.shared.readMetadata(fileURL: URL(fileURLWithPath: path)) {
            let effTitle = WalkmanEngine.sanitizeWalkmanText(info.title.isEmpty ? defTitle : info.title)
            let effArtist = WalkmanEngine.sanitizeWalkmanText(info.artist.isEmpty ? defArtist : info.artist, stripExplicitMarkers: false)
            let effAlbumArtist = WalkmanEngine.sanitizeWalkmanText(info.albumArtist, stripExplicitMarkers: false)
            let effAlbum = WalkmanEngine.sanitizeWalkmanText(info.album.isEmpty ? defAlbum : info.album)
            return Track(
                filename: URL(fileURLWithPath: path).lastPathComponent,
                relativePath: relPath,
                fullPath: path,
                format: ext.uppercased(),
                title: effTitle.isEmpty ? "Unknown Track" : effTitle,
                artist: effArtist.isEmpty ? "Unknown Artist" : effArtist,
                albumArtist: effAlbumArtist,
                album: effAlbum.isEmpty ? "Unknown Album" : effAlbum,
                trackNum: info.trackNumber.isEmpty ? defTrackNum : info.trackNumber,
                year: info.year,
                genre: info.genre,
                durationSeconds: info.durationSeconds,
                bitrateKbps: info.bitrateKbps,
                sampleRate: info.sampleRate,
                bitsPerSample: info.bitsPerSample,
                hasArtwork: info.hasArtwork,
                sizeBytes: size,
                dateAdded: dateAdded,
                isSenseMeAnalyzed: senseMe.isAnalyzed,
                senseMeBpm: senseMe.bpm > 0 ? senseMe.bpm : nil,
                senseMeValence: senseMe.isAnalyzed ? senseMe.valence : nil,
                senseMeArousal: senseMe.isAnalyzed ? senseMe.arousal : nil,
                senseMeChannels: senseMe.channels,
                senseMeHighlightSec: senseMe.highlightSec > 0 ? senseMe.highlightSec : nil
            )
        }

        let cleanDefTitle = WalkmanEngine.sanitizeWalkmanText(defTitle)
        let cleanDefArtist = WalkmanEngine.sanitizeWalkmanText(defArtist, stripExplicitMarkers: false)
        let cleanDefAlbum = WalkmanEngine.sanitizeWalkmanText(defAlbum)

        return Track(
            filename: URL(fileURLWithPath: path).lastPathComponent,
            relativePath: relPath,
            fullPath: path,
            format: ext.uppercased(),
            title: cleanDefTitle.isEmpty ? "Unknown Track" : cleanDefTitle,
            artist: cleanDefArtist.isEmpty ? "Unknown Artist" : cleanDefArtist,
            album: cleanDefAlbum.isEmpty ? "Unknown Album" : cleanDefAlbum,
            trackNum: defTrackNum,
            year: "",
            genre: "",
            durationSeconds: 0,
            bitrateKbps: 0,
            sampleRate: 44100,
            bitsPerSample: 16,
            hasArtwork: true,
            sizeBytes: size,
            dateAdded: dateAdded,
            isSenseMeAnalyzed: senseMe.isAnalyzed,
            senseMeBpm: senseMe.bpm > 0 ? senseMe.bpm : nil,
            senseMeValence: senseMe.isAnalyzed ? senseMe.valence : nil,
            senseMeArousal: senseMe.isAnalyzed ? senseMe.arousal : nil,
            senseMeChannels: senseMe.channels,
            senseMeHighlightSec: senseMe.highlightSec > 0 ? senseMe.highlightSec : nil
        )
    }

    public func updateCachedSenseMe(fullPath: String, info: SenseMeInfo) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        let sql = """
        UPDATE tracks_cache
        SET is_senseme = ?,
            senseme_bpm = ?,
            senseme_valence = ?,
            senseme_arousal = ?,
            senseme_channels = ?,
            senseme_highlight_sec = ?
        WHERE full_path = ?;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            let channelsStr = (info.channels.joined(separator: ",") as NSString).utf8String
            let pStr = (fullPath as NSString).utf8String
            sqlite3_bind_int(stmt, 1, info.isAnalyzed ? 1 : 0)
            sqlite3_bind_double(stmt, 2, info.bpm)
            sqlite3_bind_double(stmt, 3, info.valence)
            sqlite3_bind_double(stmt, 4, info.arousal)
            sqlite3_bind_text(stmt, 5, channelsStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_double(stmt, 6, info.highlightSec)
            sqlite3_bind_text(stmt, 7, pStr, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    private static let backfillQueue = DispatchQueue(label: "com.walkmanstudio.senseme.backfill", qos: .utility)
    private static var isBackfilling = false

    public func scheduleSenseMeBackfill(tracks: [Track]) {
        Self.backfillQueue.async { [weak self] in
            guard let self = self else { return }
            if Self.isBackfilling { return }
            Self.isBackfilling = true
            defer { Self.isBackfilling = false }

            let unverified = tracks.filter { !$0.isSenseMeAnalyzed }
            guard !unverified.isEmpty else { return }

            var batch: [(path: String, info: SenseMeInfo)] = []

            for tr in unverified {
                let url = URL(fileURLWithPath: tr.fullPath)
                guard FileManager.default.fileExists(atPath: tr.fullPath) else { continue }
                let info = SenseMeEngine.shared.inspect(fileURL: url)
                if info.isAnalyzed {
                    batch.append((tr.fullPath, info))
                }

                if batch.count >= 50 {
                    self.batchUpdateSenseMe(batch)
                    batch.removeAll()
                }
            }
            if !batch.isEmpty {
                self.batchUpdateSenseMe(batch)
            }
        }
    }

    private func batchUpdateSenseMe(_ rows: [(path: String, info: SenseMeInfo)]) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
        let sql = """
        UPDATE tracks_cache
        SET is_senseme = 1,
            senseme_bpm = ?,
            senseme_valence = ?,
            senseme_arousal = ?,
            senseme_channels = ?,
            senseme_highlight_sec = ?
        WHERE full_path = ?;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            for row in rows {
                let channelsStr = (row.info.channels.joined(separator: ",") as NSString).utf8String
                let pStr = (row.path as NSString).utf8String
                sqlite3_bind_double(stmt, 1, row.info.bpm)
                sqlite3_bind_double(stmt, 2, row.info.valence)
                sqlite3_bind_double(stmt, 3, row.info.arousal)
                sqlite3_bind_text(stmt, 4, channelsStr, -1, SQLITE_TRANSIENT)
                sqlite3_bind_double(stmt, 5, row.info.highlightSec)
                sqlite3_bind_text(stmt, 6, pStr, -1, SQLITE_TRANSIENT)
                sqlite3_step(stmt)
                sqlite3_reset(stmt)
            }
            sqlite3_finalize(stmt)
        }
        sqlite3_exec(db, "COMMIT;", nil, nil, nil)

        DispatchQueue.main.async {
            NotificationCenter.default.post(name: NSNotification.Name("SenseMeCacheUpdated"), object: nil)
        }
    }

    public func updateTrackInCache(
        fullPath: String,
        title: String? = nil,
        artist: String? = nil,
        albumArtist: String? = nil,
        album: String? = nil,
        trackNum: String? = nil,
        year: String? = nil,
        genre: String? = nil,
        hasArtwork: Bool? = nil,
        mtime: Double? = nil
    ) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        
        let curMtime: Double
        if let m = mtime {
            curMtime = m
        } else {
            let rValues = try? URL(fileURLWithPath: fullPath).resourceValues(forKeys: [.contentModificationDateKey])
            curMtime = rValues?.contentModificationDate?.timeIntervalSince1970 ?? (CFAbsoluteTimeGetCurrent() + 978307200.0)
        }
        
        let sql = """
        UPDATE tracks_cache
        SET title = CASE WHEN ? != '' THEN ? ELSE title END,
            artist = CASE WHEN ? != '' THEN ? ELSE artist END,
            album_artist = CASE WHEN ? != '' THEN ? ELSE album_artist END,
            album = CASE WHEN ? != '' THEN ? ELSE album END,
            track_num = CASE WHEN ? != '' THEN ? ELSE track_num END,
            year = CASE WHEN ? != '' THEN ? ELSE year END,
            genre = CASE WHEN ? != '' THEN ? ELSE genre END,
            has_artwork = CASE WHEN ? >= 0 THEN ? ELSE has_artwork END,
            mtime = ?,
            album_artist_checked = CASE WHEN ? != 0 THEN 1 ELSE album_artist_checked END
        WHERE full_path = ?;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            let tStr = ((title ?? "") as NSString).utf8String
            let aStr = ((artist ?? "") as NSString).utf8String
            let aaStr = ((albumArtist ?? "") as NSString).utf8String
            let alStr = ((album ?? "") as NSString).utf8String
            let trkStr = ((trackNum ?? "") as NSString).utf8String
            let yStr = ((year ?? "") as NSString).utf8String
            let gStr = ((genre ?? "") as NSString).utf8String
            let pStr = (fullPath as NSString).utf8String
            let artVal: Int32 = hasArtwork == nil ? -1 : (hasArtwork! ? 1 : 0)
            let aaCheckedFlag: Int32 = albumArtist != nil ? 1 : 0
            
            sqlite3_bind_text(stmt, 1, tStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, tStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, aStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 4, aStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 5, aaStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 6, aaStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 7, alStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 8, alStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 9, trkStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 10, trkStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 11, yStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 12, yStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 13, gStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 14, gStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(stmt, 15, artVal)
            sqlite3_bind_int(stmt, 16, artVal)
            sqlite3_bind_double(stmt, 17, curMtime)
            sqlite3_bind_int(stmt, 18, aaCheckedFlag)
            sqlite3_bind_text(stmt, 19, pStr, -1, SQLITE_TRANSIENT)
            
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    public func updateCachedMetadata(fullPath: String, year: String?, genre: String?) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        let sql = """
        UPDATE tracks_cache 
        SET year = CASE WHEN ? != '' THEN ? ELSE year END,
            genre = CASE WHEN ? != '' THEN ? ELSE genre END
        WHERE full_path = ?;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            let yStr = ((year ?? "") as NSString).utf8String
            let gStr = ((genre ?? "") as NSString).utf8String
            let pStr = (fullPath as NSString).utf8String
            sqlite3_bind_text(stmt, 1, yStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, yStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 3, gStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 4, gStr, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 5, pStr, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    public func invalidate(fullPath: String) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        // Set mtime = 0 to trigger metadata refresh on next scan while preserving original date_added
        let sql = "UPDATE tracks_cache SET mtime = 0 WHERE full_path = ?;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, (fullPath as NSString).utf8String, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    public func removeFromCache(fullPath: String) {
        guard let db = getDB() else { return }
        defer { sqlite3_close(db) }
        let sql = "DELETE FROM tracks_cache WHERE full_path = ?;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, (fullPath as NSString).utf8String, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    public func loadCachedTracks(forMount mount: String) -> [Track] {
        guard let db = getDB() else { return [] }
        defer { sqlite3_close(db) }
        
        var tracks: [Track] = []
        var repairedRelPathRows: [(fullPath: String, relPath: String)] = []
        let query = """
        SELECT full_path, mtime, size, format, title, artist, album, track_num, year, genre,
               duration_seconds, bitrate_kbps, sample_rate, bits_per_sample, has_artwork, relative_path, date_added, album_artist
        FROM tracks_cache
        WHERE full_path LIKE ?;
        """
        var stmt: OpaquePointer?
        let prefix = mount.hasSuffix("/") ? "\(mount)%" : "\(mount)/%"
        if sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, (prefix as NSString).utf8String, -1, SQLITE_TRANSIENT)
            while sqlite3_step(stmt) == SQLITE_ROW {
                let fPath = String(cString: sqlite3_column_text(stmt, 0))
                let mtime = sqlite3_column_double(stmt, 1)
                let size = sqlite3_column_int64(stmt, 2)
                let fmt = String(cString: sqlite3_column_text(stmt, 3))
                let title = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
                let artist = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? "Unknown Artist"
                let album = sqlite3_column_text(stmt, 6).map { String(cString: $0) } ?? "Unknown Album"
                let trackNum = sqlite3_column_text(stmt, 7).map { String(cString: $0) } ?? ""
                let year = sqlite3_column_text(stmt, 8).map { String(cString: $0) } ?? ""
                let genre = sqlite3_column_text(stmt, 9).map { String(cString: $0) } ?? ""
                let duration = sqlite3_column_double(stmt, 10)
                let bitrate = Int(sqlite3_column_int(stmt, 11))
                let sampleRate = Int(sqlite3_column_int(stmt, 12))
                let bitsPerSample = Int(sqlite3_column_int(stmt, 13))
                let hasArt = sqlite3_column_int(stmt, 14) != 0
                let rawRelPath = sqlite3_column_text(stmt, 15).map { String(cString: $0) } ?? URL(fileURLWithPath: fPath).lastPathComponent
                let relPath = Self.repairRelativePathIfNeeded(rawRelPath, fullPath: fPath)
                if relPath != rawRelPath {
                    repairedRelPathRows.append((fullPath: fPath, relPath: relPath))
                }
                let dateAddedSec = sqlite3_column_double(stmt, 16)
                let rawAlbumArtist = sqlite3_column_text(stmt, 17).map { String(cString: $0) } ?? ""
                let effectiveAdded = dateAddedSec > 0 ? dateAddedSec : mtime
                let dateAdded = Date(timeIntervalSince1970: effectiveAdded > 0 ? effectiveAdded : CFAbsoluteTimeGetCurrent() + 978307200.0)

                let cleanTitle = WalkmanEngine.sanitizeWalkmanText(title)
                let cleanArtist = WalkmanEngine.sanitizeWalkmanText(artist, stripExplicitMarkers: false)
                let cleanAlbumArtist = WalkmanEngine.sanitizeWalkmanText(rawAlbumArtist, stripExplicitMarkers: false)
                let cleanAlbum = WalkmanEngine.sanitizeWalkmanText(album)
                let fallbackTitle = WalkmanEngine.sanitizeWalkmanText(URL(fileURLWithPath: fPath).deletingPathExtension().lastPathComponent)

                let tr = Track(
                    filename: URL(fileURLWithPath: fPath).lastPathComponent,
                    relativePath: relPath,
                    fullPath: fPath,
                    format: fmt,
                    title: cleanTitle.isEmpty ? (fallbackTitle.isEmpty ? "Unknown Track" : fallbackTitle) : cleanTitle,
                    artist: cleanArtist.isEmpty ? "Unknown Artist" : cleanArtist,
                    albumArtist: cleanAlbumArtist,
                    album: cleanAlbum.isEmpty ? "Unknown Album" : cleanAlbum,
                    trackNum: trackNum.trimmingCharacters(in: CharacterSet(charactersIn: " '\"")),
                    year: year,
                    genre: genre,
                    durationSeconds: duration,
                    bitrateKbps: bitrate,
                    sampleRate: sampleRate,
                    bitsPerSample: bitsPerSample,
                    hasArtwork: hasArt,
                    sizeBytes: size,
                    dateAdded: dateAdded
                )
                tracks.append(tr)
            }
            sqlite3_finalize(stmt)
        }
        if !repairedRelPathRows.isEmpty {
            persistRepairedRelativePaths(repairedRelPathRows, using: db)
        }
        return tracks
    }
}

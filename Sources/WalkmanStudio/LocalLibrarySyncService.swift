import Foundation
import SwiftUI

// =============================================================================
// LOCAL LIBRARY SYNC SERVICE
// Manages per-Walkman-drive sync profiles, safe manifest-tracked diffing,
// and hardware-compliant syncing between Local Music Library and Sony Walkman.
// =============================================================================

public struct WalkmanSyncProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var deviceDisplayName: String
    public var driveName: String
    public var syncAllAlbums: Bool
    public var selectedAlbumKeys: Set<String>
    public var autoSyncOnConnect: Bool
    public var deleteUncheckedFromWalkman: Bool
    /// Maps normalized Walkman relativePath -> Local Library fullPath for safe removal of unchecked synced tracks.
    public var syncedRelativePaths: [String: String]
    public var lastSyncedAt: Date?

    public init(
        id: String,
        deviceDisplayName: String,
        driveName: String,
        syncAllAlbums: Bool = false,
        selectedAlbumKeys: Set<String> = [],
        autoSyncOnConnect: Bool = false,
        deleteUncheckedFromWalkman: Bool = true,
        syncedRelativePaths: [String: String] = [:],
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.deviceDisplayName = deviceDisplayName
        self.driveName = driveName
        self.syncAllAlbums = syncAllAlbums
        self.selectedAlbumKeys = selectedAlbumKeys
        self.autoSyncOnConnect = autoSyncOnConnect
        self.deleteUncheckedFromWalkman = deleteUncheckedFromWalkman
        self.syncedRelativePaths = syncedRelativePaths
        self.lastSyncedAt = lastSyncedAt
    }

    public var isConfigured: Bool {
        syncAllAlbums || !selectedAlbumKeys.isEmpty
    }
}

public struct SyncDiffPlan: Sendable {
    public let profileId: String
    public let tracksToAdd: [Track]
    public let tracksToRemove: [Track]
    public let alreadySyncedCount: Int
    public let bytesToAdd: Int64
    public let bytesToFree: Int64

    public var hasChanges: Bool {
        !tracksToAdd.isEmpty || !tracksToRemove.isEmpty
    }

    public func projectedFreeBytes(currentFreeBytes: Int64) -> Int64 {
        currentFreeBytes + bytesToFree - bytesToAdd
    }

    public func fitsOnDrive(currentFreeBytes: Int64) -> Bool {
        // Keep a 32MB safety headroom for Walkman database rebuilds
        projectedFreeBytes(currentFreeBytes: currentFreeBytes) >= 32 * 1024 * 1024
    }
}

@MainActor
public final class LocalLibrarySyncService: ObservableObject {
    public static let shared = LocalLibrarySyncService()

    @Published public private(set) var profiles: [String: WalkmanSyncProfile] = [:]
    @Published public var isSyncing: Bool = false
    @Published public var syncProgress: Double = 0.0
    @Published public var syncStatusText: String = ""
    @Published public var lastSyncSummary: String? = nil
    @Published public var lastSyncError: String? = nil

    private let storeURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".walkman_sync_profiles.json")
    }()

    private init() {
        loadProfiles()
    }

    // -------------------------------------------------------------------------
    // Identifiers & Keys
    // -------------------------------------------------------------------------
    nonisolated public static func profileKey(deviceName: String?, drive: WalkmanDrive) -> String {
        let dev = (deviceName ?? "Walkman").trimmingCharacters(in: .whitespacesAndNewlines)
        let drv = URL(fileURLWithPath: drive.mountPoint).lastPathComponent
        return "\(dev)::\(drv)::\(drive.type.rawValue)"
    }

    nonisolated public static func albumKey(for album: AlbumItem) -> String {
        albumKey(albumName: album.name, artistName: album.artist)
    }

    nonisolated public static func albumKey(for track: Track) -> String {
        let alb = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        return albumKey(albumName: alb.isEmpty ? "Unknown Album" : alb, artistName: track.effectiveAlbumArtist)
    }

    nonisolated public static func albumKey(albumName: String, artistName: String) -> String {
        let normAlbum = albumName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normArtist = artistName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normArtist)::\(normAlbum)"
    }

    nonisolated private static func matchesSelectedAlbum(_ track: Track, selectedKeys: Set<String>) -> Bool {
        let fullKey = albumKey(for: track)
        if selectedKeys.contains(fullKey) { return true }
        // Legacy fallback for previously saved album-only keys (without "::")
        let legacyAlbumOnly = track.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return selectedKeys.contains(legacyAlbumOnly)
    }

    nonisolated private static func qualityScore(for track: Track) -> Int64 {
        let hiResBonus: Int64 = track.isHiRes ? 1_000_000_000 : 0
        let losslessBonus: Int64 = ["FLAC", "ALAC", "WAV", "AIFF", "DSF", "DFF"].contains(track.format.uppercased()) ? 100_000_000 : 0
        return hiResBonus + losslessBonus + Int64(track.bitsPerSample) * 100_000 + Int64(track.sampleRate) + Int64(track.bitrateKbps)
    }

    // -------------------------------------------------------------------------
    // Persistence
    // -------------------------------------------------------------------------
    private func loadProfiles() {
        guard FileManager.default.fileExists(atPath: storeURL.path),
              let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([String: WalkmanSyncProfile].self, from: data) else {
            return
        }
        self.profiles = decoded
    }

    private func saveProfiles() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(profiles) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    public func profile(for deviceName: String?, drive: WalkmanDrive) -> WalkmanSyncProfile {
        let key = Self.profileKey(deviceName: deviceName, drive: drive)
        if let existing = profiles[key] {
            return existing
        }
        return WalkmanSyncProfile(
            id: key,
            deviceDisplayName: deviceName ?? "Sony Walkman",
            driveName: drive.name
        )
    }

    public func existingProfile(for deviceName: String?, drive: WalkmanDrive) -> WalkmanSyncProfile? {
        let key = Self.profileKey(deviceName: deviceName, drive: drive)
        return profiles[key]
    }

    public func saveProfile(_ profile: WalkmanSyncProfile) {
        profiles[profile.id] = profile
        saveProfiles()
    }

    public func toggleAlbumSelection(_ album: AlbumItem, deviceName: String?, drive: WalkmanDrive) {
        var prof = profile(for: deviceName, drive: drive)
        let key = Self.albumKey(for: album)
        if prof.selectedAlbumKeys.contains(key) {
            prof.selectedAlbumKeys.remove(key)
        } else {
            prof.selectedAlbumKeys.insert(key)
        }
        prof.syncAllAlbums = false
        saveProfile(prof)
    }

    public func isAlbumSelected(_ album: AlbumItem, deviceName: String?, drive: WalkmanDrive) -> Bool {
        guard let prof = existingProfile(for: deviceName, drive: drive) else { return false }
        if prof.syncAllAlbums { return true }
        return prof.selectedAlbumKeys.contains(Self.albumKey(for: album))
    }

    // -------------------------------------------------------------------------
    // Safe Diff Computation
    // -------------------------------------------------------------------------
    nonisolated public static func computeDiff(
        profile: WalkmanSyncProfile,
        localTracks: [Track],
        walkmanTracks: [Track],
        targetDrive: WalkmanDrive?
    ) -> SyncDiffPlan {
        // 1. Determine desired local tracks based on syncAllAlbums or selectedAlbumKeys
        let rawDesiredLocalTracks: [Track]
        if profile.syncAllAlbums {
            rawDesiredLocalTracks = localTracks.filter { $0.existsOnDisk }
        } else {
            rawDesiredLocalTracks = localTracks.filter { tr in
                tr.existsOnDisk && Self.matchesSelectedAlbum(tr, selectedKeys: profile.selectedAlbumKeys)
            }
        }

        // Deduplicate local-vs-local duplicates (e.g., MP3 + FLAC copies across two local folders), keeping highest quality
        var bestLocalBySignature: [String: Track] = [:]
        var dedupOrder: [String] = []
        for tr in rawDesiredLocalTracks {
            let normT = DuplicateFinderService.normalizeTitle(tr.title)
            let normA = DuplicateFinderService.normalizeArtist(tr.primaryArtist)
            let normAlb = DuplicateFinderService.normalizeAlbum(tr.album)
            let sig = "\(normA)::\(normAlb)::\(normT)"
            if let existing = bestLocalBySignature[sig] {
                if qualityScore(for: tr) > qualityScore(for: existing) {
                    bestLocalBySignature[sig] = tr
                }
            } else {
                bestLocalBySignature[sig] = tr
                dedupOrder.append(sig)
            }
        }
        let desiredLocalTracks = dedupOrder.compactMap { bestLocalBySignature[$0] }

        // Build lookup of Walkman tracks by normalized relative path
        var walkmanByRelPath: [String: Track] = [:]
        for wTrack in walkmanTracks {
            let normRel = WalkmanEngine.canonicalPlaylistRelativePath(wTrack.relativePath).lowercased()
            if !normRel.isEmpty {
                walkmanByRelPath[normRel] = wTrack
            }
        }

        // Map local fullPath -> existing Walkman relativePath from manifest
        var manifestRelByLocalPath: [String: String] = [:]
        for (rel, loc) in profile.syncedRelativePaths {
            manifestRelByLocalPath[loc] = rel.lowercased()
        }

        var tracksToAdd: [Track] = []
        var keptWalkmanRelPaths = Set<String>()
        var alreadySyncedCount = 0

        for localTrack in desiredLocalTracks {
            // Fast path: check manifest first
            if let manifestRel = manifestRelByLocalPath[localTrack.fullPath],
               walkmanByRelPath[manifestRel] != nil {
                keptWalkmanRelPaths.insert(manifestRel)
                alreadySyncedCount += 1
                continue
            }

            // Secondary path: check WalkmanDuplicateGuard against mounted Walkman tracks
            let dupCheck = WalkmanDuplicateGuard.shared.checkTrack(
                title: localTrack.title,
                artist: localTrack.artist,
                album: localTrack.album,
                durationSeconds: localTrack.durationSeconds,
                sourceURL: URL(fileURLWithPath: localTrack.fullPath),
                targetDrive: targetDrive,
                targetMode: .music,
                existingTracks: walkmanTracks
            )

            if dupCheck.isDuplicate {
                alreadySyncedCount += 1
                if let matched = dupCheck.matchingTrack {
                    let normRel = WalkmanEngine.canonicalPlaylistRelativePath(matched.relativePath).lowercased()
                    if !normRel.isEmpty {
                        keptWalkmanRelPaths.insert(normRel)
                    }
                }
            } else {
                tracksToAdd.append(localTrack)
            }
        }

        // 2. Safe Removal: ONLY remove Walkman tracks that are recorded in profile.syncedRelativePaths
        //    and are no longer part of the desired local selection. Never touch manually added tracks!
        var tracksToRemove: [Track] = []
        if profile.deleteUncheckedFromWalkman {
            for (manifestRel, _) in profile.syncedRelativePaths {
                let normRel = WalkmanEngine.canonicalPlaylistRelativePath(manifestRel).lowercased()
                if !keptWalkmanRelPaths.contains(normRel), let wTrack = walkmanByRelPath[normRel] {
                    tracksToRemove.append(wTrack)
                }
            }
        }

        let bytesToAdd = tracksToAdd.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let bytesToFree = tracksToRemove.reduce(Int64(0)) { $0 + $1.sizeBytes }

        return SyncDiffPlan(
            profileId: profile.id,
            tracksToAdd: tracksToAdd,
            tracksToRemove: tracksToRemove,
            alreadySyncedCount: alreadySyncedCount,
            bytesToAdd: bytesToAdd,
            bytesToFree: bytesToFree
        )
    }

    // -------------------------------------------------------------------------
    // Sync Execution (Hardware-Compliant Transfer & Safe Manifest Cleanup)
    // -------------------------------------------------------------------------
    public func executeSync(
        profile initialProfile: WalkmanSyncProfile,
        plan: SyncDiffPlan,
        targetDrive: WalkmanDrive
    ) async -> (added: Int, removed: Int, error: String?) {
        guard !isSyncing else { return (0, 0, "A sync operation is already in progress.") }

        if !plan.fitsOnDrive(currentFreeBytes: targetDrive.freeBytes) {
            let needed = WalkmanEngine.formatBytes(plan.bytesToAdd)
            let available = WalkmanEngine.formatBytes(targetDrive.freeBytes + plan.bytesToFree)
            let err = "Not enough free space on \(targetDrive.name). Needed \(needed), available \(available)."
            self.lastSyncError = err
            return (0, 0, err)
        }

        self.isSyncing = true
        self.syncProgress = 0.0
        self.syncStatusText = "Starting sync to \(targetDrive.name)..."
        self.lastSyncError = nil
        self.lastSyncSummary = nil

        let totalOps = max(1, plan.tracksToRemove.count + plan.tracksToAdd.count)
        let targetMusicRoot = URL(fileURLWithPath: targetDrive.musicDir)
        var updatedManifest = initialProfile.syncedRelativePaths

        var removedCount = 0
        var addedCount = 0
        var completedOps = 0

        // Phase 1: Safely remove unchecked manifest-tracked files first to reclaim space
        for trackToRemove in plan.tracksToRemove {
            completedOps += 1
            self.syncStatusText = "Removing \(trackToRemove.title)..."
            self.syncProgress = Double(completedOps) / Double(totalOps)

            let fileURL = URL(fileURLWithPath: trackToRemove.fullPath)
            let normRel = WalkmanEngine.canonicalPlaylistRelativePath(trackToRemove.relativePath)

            let removeResult: Bool = await Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                do {
                    if fm.fileExists(atPath: fileURL.path) {
                        try fm.removeItem(at: fileURL)
                    }
                    // Clean companion .lrc and AppleDouble ._ files
                    let lrc = fileURL.deletingPathExtension().appendingPathExtension("lrc")
                    if fm.fileExists(atPath: lrc.path) { try? fm.removeItem(at: lrc) }
                    let dotfile = fileURL.deletingLastPathComponent().appendingPathComponent("._" + fileURL.lastPathComponent)
                    if fm.fileExists(atPath: dotfile.path) { try? fm.removeItem(at: dotfile) }

                    // Clean up empty album / artist directories
                    Self.removeEmptyParentDirectories(startingAt: fileURL.deletingLastPathComponent(), stoppingAt: targetMusicRoot)
                    LibraryScanner.shared.removeFromCache(fullPath: trackToRemove.fullPath)
                    return true
                } catch {
                    print("[LocalLibrarySync] Failed to remove \(trackToRemove.fullPath): \(error.localizedDescription)")
                    return false
                }
            }.value

            if removeResult {
                removedCount += 1
                // Remove matching key (case-insensitive) from manifest
                for k in Array(updatedManifest.keys) {
                    if WalkmanEngine.canonicalPlaylistRelativePath(k).lowercased() == normRel.lowercased() {
                        updatedManifest.removeValue(forKey: k)
                    }
                }
            }
        }

        // Phase 2: Copy newly selected Local Library tracks with Sony Walkman hardware compliance
        for trackToAdd in plan.tracksToAdd {
            completedOps += 1
            self.syncStatusText = "Syncing \(trackToAdd.title)..."
            self.syncProgress = Double(completedOps) / Double(totalOps)

            let copiedRelPath: String? = await Task.detached(priority: .userInitiated) {
                let src = URL(fileURLWithPath: trackToAdd.fullPath)
                let fm = FileManager.default
                guard fm.fileExists(atPath: src.path) else { return nil }

                let folderArtist = trackToAdd.effectiveAlbumArtist.isEmpty ? "Unknown Artist" : trackToAdd.effectiveAlbumArtist
                let rawAlbum = trackToAdd.album.trimmingCharacters(in: .whitespacesAndNewlines)
                let curAlbum = rawAlbum.isEmpty ? "Unknown Album" : rawAlbum
                let rawTitle = trackToAdd.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let curTitle = rawTitle.isEmpty ? src.deletingPathExtension().lastPathComponent : rawTitle
                let curTrackNum = trackToAdd.trackNum.trimmingCharacters(in: .whitespacesAndNewlines)

                let cleanArtist = WalkmanEngine.shared.sanitizeFilename(folderArtist)
                let cleanAlbum = WalkmanEngine.shared.sanitizeFilename(curAlbum)
                let cleanTitle = WalkmanEngine.shared.sanitizeFilename(curTitle)
                let trackNum = curTrackNum.isEmpty ? "01" : curTrackNum
                let ext = src.pathExtension.lowercased()

                let dest = WalkmanEngine.shared.targetTrackURL(
                    musicRoot: targetMusicRoot,
                    artist: cleanArtist,
                    album: cleanAlbum,
                    trackNum: trackNum,
                    title: cleanTitle,
                    ext: ext
                )

                let albumDir = dest.deletingLastPathComponent()
                do {
                    try fm.createDirectory(at: albumDir, withIntermediateDirectories: true)
                    if !fm.fileExists(atPath: dest.path) {
                        try fm.copyItem(at: src, to: dest)
                    }

                    // Ensure baseline JPEG artwork compliance for Walkman hardware
                    if let rawArt = AudioTagger.shared.extractCoverArt(fileURL: dest) {
                        let check = WalkmanEngine.shared.isBaselineRGBJPEG(data: rawArt)
                        if !check.valid, let baseline = WalkmanEngine.shared.encodeBaselineRGBJPEG(data: rawArt, maxDimension: 800) {
                            try? AudioTagger.shared.writeMetadata(
                                fileURL: dest,
                                title: nil,
                                artist: nil,
                                album: nil,
                                trackNumber: nil,
                                year: nil,
                                genre: nil,
                                coverArtData: baseline
                            )
                            try? WalkmanEngine.shared.writeAlbumFolderArtwork(albumDirectoryURL: albumDir, artworkData: baseline)
                        } else {
                            let coverFile = albumDir.appendingPathComponent("cover.jpg")
                            if !fm.fileExists(atPath: coverFile.path) {
                                try? WalkmanEngine.shared.writeAlbumFolderArtwork(albumDirectoryURL: albumDir, artworkData: rawArt)
                            }
                        }
                    }

                    // Copy companion .lrc lyrics if available
                    let srcLrc = src.deletingPathExtension().appendingPathExtension("lrc")
                    let destLrc = dest.deletingPathExtension().appendingPathExtension("lrc")
                    if fm.fileExists(atPath: srcLrc.path), !fm.fileExists(atPath: destLrc.path) {
                        try? fm.copyItem(at: srcLrc, to: destLrc)
                    } else if let embeddedLyrics = AudioTagger.shared.extractLyrics(fileURL: src), !embeddedLyrics.isEmpty {
                        try? WalkmanEngine.shared.writeCompanionLyrics(
                            destinationAudioURL: dest,
                            lyrics: embeddedLyrics,
                            durationSeconds: trackToAdd.durationSeconds
                        )
                    }

                    // Remove macOS AppleDouble dotfiles & xattrs
                    let cPath = (dest.path as NSString).fileSystemRepresentation
                    removexattr(cPath, "com.apple.TextEncoding", 0)
                    let dotfile = albumDir.appendingPathComponent("._" + dest.lastPathComponent)
                    try? fm.removeItem(at: dotfile)

                    return LibraryScanner.extractRelativePath(fullPath: dest.path, baseDirPath: targetMusicRoot.path)
                } catch {
                    print("[LocalLibrarySync] Failed to copy \(src.lastPathComponent): \(error.localizedDescription)")
                    return nil
                }
            }.value

            if let rel = copiedRelPath, !rel.isEmpty {
                addedCount += 1
                updatedManifest[rel] = trackToAdd.fullPath
            }
        }

        sync()

        var savedProfile = initialProfile
        savedProfile.syncedRelativePaths = updatedManifest
        savedProfile.lastSyncedAt = Date()
        saveProfile(savedProfile)

        self.isSyncing = false
        self.syncProgress = 1.0
        self.syncStatusText = "Sync complete"
        self.lastSyncSummary = "Synced +\(addedCount) added, -\(removedCount) removed"
        return (addedCount, removedCount, nil)
    }

    nonisolated private static func removeEmptyParentDirectories(startingAt dir: URL, stoppingAt root: URL) {
        let fm = FileManager.default
        let rootStd = root.standardizedFileURL.path
        var current = dir.standardizedFileURL

        for _ in 0..<3 {
            let curPath = current.path
            if curPath == rootStd || !curPath.hasPrefix(rootStd) { break }
            guard let items = try? fm.contentsOfDirectory(atPath: curPath) else { break }
            let meaningful = items.filter { !$0.hasPrefix(".") && $0.lowercased() != "cover.jpg" && $0.lowercased() != "folder.jpg" }
            if meaningful.isEmpty {
                try? fm.removeItem(at: current)
                current = current.deletingLastPathComponent()
            } else {
                break
            }
        }
    }
}

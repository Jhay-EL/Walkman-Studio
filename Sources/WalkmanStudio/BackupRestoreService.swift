import Foundation
import CommonCrypto
import CryptoKit
import AppKit
import Darwin
import Combine

// MARK: - Enums & Models

public enum BackupDestinationType: String, Codable, CaseIterable, Identifiable, Sendable {
    case local = "Local Mac Storage"
    case externalDrive = "External Drive"
    case custom = "Custom Folder"

    // Legacy cases retained for backward compatibility with existing manifest decoders
    case googleDrive = "Google Drive"
    case oneDrive = "OneDrive"
    case iCloud = "iCloud Drive"

    public var id: String { rawValue }

    public var defaultIcon: String {
        switch self {
        case .local: return "internaldrive.fill"
        case .externalDrive: return "externaldrive.fill"
        case .custom: return "folder.fill"
        case .googleDrive: return "externaldrive.badge.icloud"
        case .oneDrive: return "cloud.fill"
        case .iCloud: return "icloud.fill"
        }
    }
}

public struct BackupDestination: Identifiable, Hashable, Sendable {
    public let id: String
    public let type: BackupDestinationType
    public let name: String
    public let path: String
    public let url: URL
    public let isAvailable: Bool
    public let freeBytes: Int64?
    public let descriptionText: String
    public let icon: String

    public init(
        id: String,
        type: BackupDestinationType,
        name: String,
        path: String,
        url: URL,
        isAvailable: Bool,
        freeBytes: Int64? = nil,
        descriptionText: String,
        icon: String? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.path = path
        self.url = url
        self.isAvailable = isAvailable
        self.freeBytes = freeBytes
        self.descriptionText = descriptionText
        self.icon = icon ?? type.defaultIcon
    }
}

public enum BackupScopeType: String, Codable, CaseIterable, Identifiable, Sendable {
    case full = "full"
    case playlists = "playlists"
    case learning = "learning"
    case albums = "albums"
    case tracks = "tracks"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .full: return "Full Device Library"
        case .playlists: return "Playlists Only (.M3U8)"
        case .learning: return "Language Study (/LEARNING)"
        case .albums: return "Selected Albums"
        case .tracks: return "Selected Tracks"
        }
    }

    public var subtitle: String {
        switch self {
        case .full: return "Back up all music, language study, companion lyrics, and playlists."
        case .playlists: return "Back up all .M3U8 playlists and all songs referenced in them."
        case .learning: return "Back up the entire /LEARNING folder (audiobooks, podcasts, lessons)."
        case .albums: return "Manually select specific albums to back up."
        case .tracks: return "Manually select individual tracks to back up."
        }
    }

    public var icon: String {
        switch self {
        case .full: return "opticaldisc.fill"
        case .playlists: return "list.bullet.rectangle.portrait.fill"
        case .learning: return "character.book.closed.fill"
        case .albums: return "square.stack.fill"
        case .tracks: return "music.note"
        }
    }
}

public struct BackupScopeConfig: Sendable {
    public var type: BackupScopeType
    public var selectedAlbumKeys: Set<String>
    public var selectedTrackPaths: Set<String>

    public init(
        type: BackupScopeType,
        selectedAlbumKeys: Set<String> = [],
        selectedTrackPaths: Set<String> = []
    ) {
        self.type = type
        self.selectedAlbumKeys = selectedAlbumKeys
        self.selectedTrackPaths = selectedTrackPaths
    }
}

public struct BackupManifest: Codable, Identifiable, Sendable, Hashable, Equatable {
    public var id: UUID
    public var version: String
    public var createdAt: Date
    public var deviceName: String
    public var deviceModel: String
    public var sourceDriveMount: String
    public var sourceDriveName: String
    public var sourceDriveType: String
    public var scopeType: BackupScopeType
    public var scopeSummary: String
    public var isEncrypted: Bool
    public var totalFiles: Int
    public var totalBytes: Int64
    public var files: [BackupFileEntry]

    public init(
        id: UUID = UUID(),
        version: String = "1.0",
        createdAt: Date = Date(),
        deviceName: String,
        deviceModel: String,
        sourceDriveMount: String,
        sourceDriveName: String,
        sourceDriveType: String,
        scopeType: BackupScopeType,
        scopeSummary: String,
        isEncrypted: Bool,
        totalFiles: Int,
        totalBytes: Int64,
        files: [BackupFileEntry]
    ) {
        self.id = id
        self.version = version
        self.createdAt = createdAt
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.sourceDriveMount = sourceDriveMount
        self.sourceDriveName = sourceDriveName
        self.sourceDriveType = sourceDriveType
        self.scopeType = scopeType
        self.scopeSummary = scopeSummary
        self.isEncrypted = isEncrypted
        self.totalFiles = totalFiles
        self.totalBytes = totalBytes
        self.files = files
    }
}

public struct BackupFileEntry: Codable, Identifiable, Sendable, Hashable, Equatable {
    public var id: String { relativePath }
    public var relativePath: String
    public var sizeBytes: Int64

    public init(relativePath: String, sizeBytes: Int64) {
        self.relativePath = relativePath
        self.sizeBytes = sizeBytes
    }
}

public struct DiscoveredBackup: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let filename: String
    public let destinationType: BackupDestinationType
    public let isEncrypted: Bool
    public let dateModified: Date
    public let sizeBytes: Int64
    public var manifest: BackupManifest?

    public static func == (lhs: DiscoveredBackup, rhs: DiscoveredBackup) -> Bool {
        lhs.url == rhs.url
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(url)
    }

    public init(
        url: URL,
        filename: String,
        destinationType: BackupDestinationType,
        isEncrypted: Bool,
        dateModified: Date,
        sizeBytes: Int64,
        manifest: BackupManifest? = nil
    ) {
        self.url = url
        self.filename = filename
        self.destinationType = destinationType
        self.isEncrypted = isEncrypted
        self.dateModified = dateModified
        self.sizeBytes = sizeBytes
        self.manifest = manifest
    }
}

public enum BackupPhase: String, Sendable {
    case idle = "Ready"
    case analyzing = "Analyzing backup scope..."
    case preparing = "Preparing backup container..."
    case copying = "Backing up files..."
    case encrypting = "Encrypting with AES-256-GCM..."
    case restoring = "Restoring files to Walkman..."
    case decrypting = "Decrypting with AES-256-GCM..."
    case finalizing = "Finalizing & purging ghost files..."
    case completed = "Completed"
    case failed = "Failed"
}

public struct BackupProgress: Sendable {
    public var phase: BackupPhase
    public var currentItemName: String
    public var itemsProcessed: Int
    public var totalItems: Int
    public var bytesProcessed: Int64
    public var totalBytes: Int64

    public var fractionCompleted: Double {
        if totalBytes > 0 {
            return min(1.0, max(0.0, Double(bytesProcessed) / Double(totalBytes)))
        }
        if totalItems > 0 {
            return min(1.0, max(0.0, Double(itemsProcessed) / Double(totalItems)))
        }
        return 0.0
    }

    public init(
        phase: BackupPhase = .idle,
        currentItemName: String = "",
        itemsProcessed: Int = 0,
        totalItems: Int = 0,
        bytesProcessed: Int64 = 0,
        totalBytes: Int64 = 0
    ) {
        self.phase = phase
        self.currentItemName = currentItemName
        self.itemsProcessed = itemsProcessed
        self.totalItems = totalItems
        self.bytesProcessed = bytesProcessed
        self.totalBytes = totalBytes
    }
}

public struct RestoreResult: Sendable {
    public let totalFilesRestored: Int
    public let totalBytesRestored: Int64
    public let destinationMount: String
}

// MARK: - Persistent Job Manager (survives tab switches)

@MainActor
public final class BackupRestoreJobManager: ObservableObject {
    public static let shared = BackupRestoreJobManager()

    // In-Flight Backup State
    @Published public var isBackingUp: Bool = false
    @Published public var backupProgress: BackupProgress? = nil
    @Published public var backupSuccessURL: URL? = nil
    @Published public var backupErrorMessage: String? = nil

    // In-Flight Restore State
    @Published public var isRestoring: Bool = false
    @Published public var restoreProgress: BackupProgress? = nil
    @Published public var restoreSuccessResult: RestoreResult? = nil
    @Published public var restoreErrorMessage: String? = nil

    // Manually browsed backups retained across rescans
    @Published public var manualBackups: [DiscoveredBackup] = []

    private var activeTask: Task<Void, Never>? = nil

    private init() {}

    public var isBusy: Bool { isBackingUp || isRestoring }

    public func startBackup(
        sourceDrive: WalkmanDrive,
        destination: BackupDestination,
        scope: BackupScopeConfig,
        allTracks: [Track],
        deviceInfo: WalkmanDeviceInfo?,
        isEncrypted: Bool,
        passphrase: String?,
        onSuccess: @escaping (URL) -> Void
    ) {
        guard !isBusy else { return }
        backupErrorMessage = nil
        backupSuccessURL = nil
        backupProgress = BackupProgress(phase: .analyzing, currentItemName: "Preparing backup...")
        isBackingUp = true

        activeTask = Task.detached(priority: .userInitiated) {
            do {
                let savedURL = try await BackupRestoreService.shared.performBackup(
                    sourceDrive: sourceDrive,
                    destination: destination,
                    scope: scope,
                    allTracks: allTracks,
                    deviceInfo: deviceInfo,
                    isEncrypted: isEncrypted,
                    passphrase: passphrase
                ) { prog in
                    Task { @MainActor in
                        BackupRestoreJobManager.shared.backupProgress = prog
                    }
                }

                await MainActor.run {
                    self.isBackingUp = false
                    self.backupProgress = nil
                    self.backupSuccessURL = savedURL
                    self.activeTask = nil
                    onSuccess(savedURL)
                }
            } catch {
                await MainActor.run {
                    self.isBackingUp = false
                    self.backupProgress = nil
                    self.activeTask = nil
                    let nsErr = error as NSError
                    if nsErr.code != -999 && !nsErr.localizedDescription.lowercased().contains("cancelled") {
                        self.backupErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    public func startRestore(
        backupURL: URL,
        targetDrive: WalkmanDrive,
        passphrase: String?,
        onSuccess: @escaping (RestoreResult) -> Void
    ) {
        guard !isBusy else { return }
        restoreErrorMessage = nil
        restoreSuccessResult = nil
        restoreProgress = BackupProgress(phase: .preparing, currentItemName: "Preparing restore...")
        isRestoring = true

        activeTask = Task.detached(priority: .userInitiated) {
            do {
                let result = try await BackupRestoreService.shared.performRestore(
                    backupURL: backupURL,
                    targetDrive: targetDrive,
                    passphrase: passphrase
                ) { prog in
                    Task { @MainActor in
                        BackupRestoreJobManager.shared.restoreProgress = prog
                    }
                }

                await MainActor.run {
                    self.isRestoring = false
                    self.restoreProgress = nil
                    self.restoreSuccessResult = result
                    self.activeTask = nil
                    onSuccess(result)
                }
            } catch {
                await MainActor.run {
                    self.isRestoring = false
                    self.restoreProgress = nil
                    self.activeTask = nil
                    let nsErr = error as NSError
                    if nsErr.code != -999 && !nsErr.localizedDescription.lowercased().contains("cancelled") {
                        self.restoreErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    public func cancelCurrentOperation() {
        BackupRestoreService.shared.cancel()
    }
}

// MARK: - BackupRestoreService

public final class BackupRestoreService: @unchecked Sendable {
    public static let shared = BackupRestoreService()

    private let magicEncryptedHeader = "WKMENC01"
    private let cancelLock = NSLock()
    private var _isCancelled = false

    private init() {}

    private var isOperationCancelled: Bool {
        cancelLock.lock()
        defer { cancelLock.unlock() }
        return _isCancelled
    }

    private func resetCancellation() {
        cancelLock.lock()
        _isCancelled = false
        cancelLock.unlock()
    }

    public func cancel() {
        cancelLock.lock()
        _isCancelled = true
        cancelLock.unlock()
    }

    // MARK: - Safe I/O & Path Helpers

    private func writeAll(_ data: Data, to handle: FileHandle) throws {
        try handle.write(contentsOf: data)
    }

    private func readExact(_ count: Int, from handle: FileHandle) throws -> Data {
        guard count >= 0 else {
            throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Corrupted backup archive (negative length)."])
        }
        if count == 0 { return Data() }

        var buffer = Data()
        buffer.reserveCapacity(min(count, 4_194_304))
        var remaining = count
        while remaining > 0 {
            guard let chunk = try handle.read(upToCount: remaining), !chunk.isEmpty else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Unexpected end of backup archive. The file may be truncated or corrupted."])
            }
            buffer.append(chunk)
            remaining -= chunk.count
        }
        return buffer
    }

    private func relativePath(of fileURL: URL, under rootURL: URL) -> String? {
        let stdRoot = rootURL.standardizedFileURL.path
        let stdFile = fileURL.standardizedFileURL.path
        let prefix = stdRoot.hasSuffix("/") ? stdRoot : stdRoot + "/"
        if stdFile.hasPrefix(prefix) {
            return String(stdFile.dropFirst(prefix.count))
        }
        let resRoot = rootURL.resolvingSymlinksInPath().standardizedFileURL.path
        let resFile = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        let resPrefix = resRoot.hasSuffix("/") ? resRoot : resRoot + "/"
        if resFile.hasPrefix(resPrefix) {
            return String(resFile.dropFirst(resPrefix.count))
        }
        return nil
    }

    private func safeTargetURL(relativePath: String, under targetMountURL: URL) throws -> URL {
        let trimmed = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty, !relativePath.hasPrefix("/") else {
            throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid file path in backup manifest: \(relativePath)"])
        }
        let stdMount = targetMountURL.standardizedFileURL.path
        let mountPrefix = stdMount.hasSuffix("/") ? stdMount : stdMount + "/"
        let candidate = targetMountURL.appendingPathComponent(trimmed).standardizedFileURL
        guard candidate.path.hasPrefix(mountPrefix) else {
            throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Blocked unsafe path outside target Walkman drive: \(relativePath)"])
        }
        return candidate
    }

    // MARK: - Destination Detection (Local & External Only)

    public func detectAvailableDestinations(
        walkmanMountPoints: Set<String>,
        customPath: String? = nil
    ) -> [BackupDestination] {
        var destinations: [BackupDestination] = []
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        // 1. Local Mac Storage (Default: ~/Music/Walkman Studio Backups)
        let localDir = home.appendingPathComponent("Music/Walkman Studio Backups")
        destinations.append(BackupDestination(
            id: "local_mac",
            type: .local,
            name: "Local Mac Storage",
            path: localDir.path,
            url: localDir,
            isAvailable: true,
            freeBytes: getFreeSpace(for: localDir),
            descriptionText: "~/Music/Walkman Studio Backups"
        ))

        // 2. External Drives & USB Storage
        let externalVolumes = detectExternalVolumes(excludingWalkman: walkmanMountPoints)
        for extVol in externalVolumes {
            let backupFolder = extVol.url.appendingPathComponent("Walkman Studio Backups")
            destinations.append(BackupDestination(
                id: "ext_\(extVol.url.path)",
                type: .externalDrive,
                name: "External: \(extVol.name)",
                path: backupFolder.path,
                url: backupFolder,
                isAvailable: true,
                freeBytes: extVol.freeBytes,
                descriptionText: "Direct to external storage: \(extVol.url.path)"
            ))
        }

        // 3. Custom Local Folder (if configured)
        if let cp = customPath, !cp.isEmpty {
            let customURL = URL(fileURLWithPath: cp)
            if fm.fileExists(atPath: customURL.path) {
                destinations.append(BackupDestination(
                    id: "custom_dir",
                    type: .custom,
                    name: "Custom: \(customURL.lastPathComponent)",
                    path: customURL.path,
                    url: customURL,
                    isAvailable: true,
                    freeBytes: getFreeSpace(for: customURL),
                    descriptionText: customURL.path
                ))
            }
        }

        return destinations
    }

    private func detectExternalVolumes(excludingWalkman: Set<String>) -> [(url: URL, name: String, freeBytes: Int64)] {
        var results: [(url: URL, name: String, freeBytes: Int64)] = []
        let volumesURL = URL(fileURLWithPath: "/Volumes")
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: volumesURL,
            includingPropertiesForKeys: [.volumeIsReadOnlyKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var rootStat = stat()
        stat("/", &rootStat)

        let systemVolumes: Set<String> = ["MACINTOSH HD", "RECOVERY", "PREBOOT", "VM", "UPDATE"]

        for volURL in contents {
            let name = volURL.lastPathComponent
            let upper = name.uppercased()
            if systemVolumes.contains(upper) || upper.hasSuffix(".DMG") {
                continue
            }
            if excludingWalkman.contains(volURL.path) {
                continue
            }

            var volStat = stat()
            if stat(volURL.path, &volStat) != 0 || volStat.st_dev == rootStat.st_dev {
                continue
            }

            let res = try? volURL.resourceValues(forKeys: [.volumeIsLocalKey, .volumeIsReadOnlyKey])
            if res?.volumeIsReadOnly == true { continue }
            if let isLocal = res?.volumeIsLocal, !isLocal { continue }

            var statv = statvfs()
            guard statvfs(volURL.path, &statv) == 0 else { continue }
            let blockSize = Int64(statv.f_frsize)
            let freeBytes = blockSize * Int64(statv.f_bavail)

            results.append((volURL, name, freeBytes))
        }
        return results
    }

    public func getFreeSpace(for url: URL) -> Int64? {
        var statv = statvfs()
        var checkPath = url.path
        if !FileManager.default.fileExists(atPath: checkPath) {
            checkPath = url.deletingLastPathComponent().path
        }
        guard statvfs(checkPath, &statv) == 0 else { return nil }
        let blockSize = Int64(statv.f_frsize)
        return blockSize * Int64(statv.f_bavail)
    }

    // MARK: - Key Derivation & Cryptography

    private func deriveKey(passphrase: String, salt: Data, rounds: UInt32 = 100000) -> SymmetricKey? {
        let keyLength = 32
        var derivedKeyData = Data(count: keyLength)
        let status = derivedKeyData.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passphrase,
                    passphrase.utf8.count,
                    saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    rounds,
                    derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    keyLength
                )
            }
        }
        guard status == kCCSuccess else { return nil }
        return SymmetricKey(data: derivedKeyData)
    }

    // MARK: - File Resolution for Backup Scope

    public func resolveFilesToBackup(
        drive: WalkmanDrive,
        scope: BackupScopeConfig,
        allTracks: [Track]
    ) -> [(sourceURL: URL, relativePath: String, sizeBytes: Int64)] {
        var items: [(sourceURL: URL, relativePath: String, sizeBytes: Int64)] = []
        var seenRelativePaths = Set<String>()
        let fm = FileManager.default

        let mountURL = URL(fileURLWithPath: drive.mountPoint)
        let musicURL = URL(fileURLWithPath: drive.musicDir)
        let learningURL = URL(fileURLWithPath: drive.learningDir)

        // Fast in-memory lookup for pre-scanned track sizes to avoid slow USB 2.0 stats
        var trackSizeLookup: [String: Int64] = [:]
        trackSizeLookup.reserveCapacity(allTracks.count)
        for tr in allTracks {
            trackSizeLookup[tr.fullPath] = tr.sizeBytes
        }

        func addFileIfValid(url: URL, relativePath: String? = nil, fallbackSize: Int64? = nil) {
            let lower = url.lastPathComponent.lowercased()
            if lower == ".ds_store" || lower.hasPrefix("._") || lower.hasPrefix(".spotlight") || lower.hasPrefix(".trashes") {
                return
            }
            if lower == "devicon.fil" || lower == "default-capability.xml" || lower.contains("system volume information") {
                return
            }

            // Strictly skip directories and non-regular files
            let rv = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey])
            if rv?.isDirectory == true || rv?.isRegularFile == false {
                return
            }
            if rv?.isRegularFile == nil {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
                    return
                }
            }

            guard let resolvedRel = relativePath ?? self.relativePath(of: url, under: mountURL) else {
                return
            }
            let cleanRel = resolvedRel.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !cleanRel.isEmpty, !seenRelativePaths.contains(cleanRel) else { return }

            let size: Int64
            if let fb = fallbackSize, fb >= 0 {
                size = fb
            } else if let cached = trackSizeLookup[url.path], cached >= 0 {
                size = cached
            } else if let fSize = rv?.fileSize, fSize >= 0 {
                size = Int64(fSize)
            } else if let attrs = try? fm.attributesOfItem(atPath: url.path), let fSize = attrs[.size] as? Int64, fSize >= 0 {
                size = fSize
            } else {
                return
            }

            seenRelativePaths.insert(cleanRel)
            items.append((url, cleanRel, size))
        }

        func addCompanionArtAndLyrics(for trackURL: URL, includeFolderArt: Bool) {
            let lrcURL = trackURL.deletingPathExtension().appendingPathExtension("lrc")
            if fm.fileExists(atPath: lrcURL.path) {
                addFileIfValid(url: lrcURL)
            }
            if includeFolderArt {
                let dir = trackURL.deletingLastPathComponent()
                for artName in ["cover.jpg", "folder.jpg"] {
                    let artURL = dir.appendingPathComponent(artName)
                    if fm.fileExists(atPath: artURL.path) {
                        addFileIfValid(url: artURL)
                    }
                }
            }
        }

        switch scope.type {
        case .full:
            // Walk both /MUSIC and /LEARNING (regular files only)
            let rootDirs = [musicURL, learningURL]
            for root in rootDirs {
                guard fm.fileExists(atPath: root.path),
                      let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles]) else {
                    continue
                }
                while let fileURL = enumerator.nextObject() as? URL {
                    let rv = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                    guard rv?.isRegularFile == true else { continue }
                    addFileIfValid(url: fileURL)
                }
            }

        case .playlists:
            // Recursively find all .m3u8/.m3u playlists, their referenced songs, lyrics, and folder artwork
            var playlistURLs: [URL] = []
            var seenPlaylistPaths = Set<String>()
            var searchDirs = [musicURL, learningURL]
            let rootPlaylistsDir = mountURL.appendingPathComponent("PLAYLISTS")
            if fm.fileExists(atPath: rootPlaylistsDir.path) {
                searchDirs.append(rootPlaylistsDir)
            }

            for dir in searchDirs {
                guard fm.fileExists(atPath: dir.path),
                      let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
                    continue
                }
                while let f = enumerator.nextObject() as? URL {
                    let rv = try? f.resourceValues(forKeys: [.isRegularFileKey])
                    guard rv?.isRegularFile == true else { continue }
                    let ext = f.pathExtension.lowercased()
                    if (ext == "m3u8" || ext == "m3u"), seenPlaylistPaths.insert(f.standardizedFileURL.path).inserted {
                        playlistURLs.append(f)
                    }
                }
            }

            for pURL in playlistURLs {
                addFileIfValid(url: pURL)

                let referenced = WalkmanEngine.shared.readPlaylist(at: pURL)
                let parentDir = pURL.deletingLastPathComponent()

                for relTrack in referenced {
                    // Try musicURL first, then parentDir, then mountURL
                    var trackURL = musicURL.appendingPathComponent(relTrack)
                    if !fm.fileExists(atPath: trackURL.path) {
                        trackURL = parentDir.appendingPathComponent(relTrack)
                    }
                    if !fm.fileExists(atPath: trackURL.path) {
                        trackURL = mountURL.appendingPathComponent(relTrack)
                    }

                    if fm.fileExists(atPath: trackURL.path) {
                        addFileIfValid(url: trackURL)
                        addCompanionArtAndLyrics(for: trackURL, includeFolderArt: true)
                    }
                }
            }

        case .learning:
            // Walk exclusively /LEARNING (regular files only)
            if fm.fileExists(atPath: learningURL.path),
               let enumerator = fm.enumerator(at: learningURL, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles]) {
                while let fileURL = enumerator.nextObject() as? URL {
                    let rv = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                    guard rv?.isRegularFile == true else { continue }
                    addFileIfValid(url: fileURL)
                }
            }

        case .albums:
            // Group tracks using the exact same AlbumItem builder used by BackupAlbumPickerSheet
            let builtAlbums = AlbumsView.buildAlbums(from: allTracks)
            var matchingTracks: [Track] = []
            var seenTrackPaths = Set<String>()

            for alb in builtAlbums where scope.selectedAlbumKeys.contains(alb.id) || scope.selectedAlbumKeys.contains(alb.name.lowercased()) {
                for tr in alb.tracks where seenTrackPaths.insert(tr.fullPath).inserted {
                    matchingTracks.append(tr)
                }
            }

            for tr in matchingTracks {
                let trackURL = URL(fileURLWithPath: tr.fullPath)
                if fm.fileExists(atPath: trackURL.path) {
                    addFileIfValid(url: trackURL, fallbackSize: tr.sizeBytes)
                    addCompanionArtAndLyrics(for: trackURL, includeFolderArt: true)
                }
            }

        case .tracks:
            for fullPath in scope.selectedTrackPaths {
                let trackURL = URL(fileURLWithPath: fullPath)
                if fm.fileExists(atPath: trackURL.path) {
                    addFileIfValid(url: trackURL)
                    addCompanionArtAndLyrics(for: trackURL, includeFolderArt: false)
                }
            }
        }

        return items.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }

    // MARK: - Perform Backup

    public func performBackup(
        sourceDrive: WalkmanDrive,
        destination: BackupDestination,
        scope: BackupScopeConfig,
        allTracks: [Track],
        deviceInfo: WalkmanDeviceInfo?,
        isEncrypted: Bool,
        passphrase: String?,
        onProgress: @escaping (BackupProgress) -> Void
    ) async throws -> URL {
        resetCancellation()
        let fm = FileManager.default

        // 1. Ensure destination directory exists
        try fm.createDirectory(at: destination.url, withIntermediateDirectories: true)

        // 2. Resolve files to back up
        onProgress(BackupProgress(phase: .analyzing, currentItemName: "Scanning scope...", itemsProcessed: 0, totalItems: 0, bytesProcessed: 0, totalBytes: 0))

        let files = resolveFilesToBackup(drive: sourceDrive, scope: scope, allTracks: allTracks)
        guard !files.isEmpty else {
            throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "No matching music or playlist files found for the selected scope."])
        }

        let totalBytes = files.reduce(0) { $0 + $1.sizeBytes }
        let totalCount = files.count

        // 2b. Verify destination has sufficient free space before starting
        let estimatedOverhead: Int64 = isEncrypted ? (Int64(totalCount) * 64 + 131_072) : 131_072
        let requiredBytes = totalBytes + estimatedOverhead
        if let destFreeBytes = getFreeSpace(for: destination.url), destFreeBytes < requiredBytes {
            let reqMB = Double(requiredBytes) / 1_048_576.0
            let freeMB = Double(destFreeBytes) / 1_048_576.0
            throw NSError(domain: "BackupRestore", code: 507, userInfo: [NSLocalizedDescriptionKey: "Insufficient free space on \(destination.name). Requires \(String(format: "%.1f MB", reqMB)), available \(String(format: "%.1f MB", freeMB))."])
        }

        // 3. Format timestamp and base name
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let timestamp = formatter.string(from: Date())
        let devModelClean = (deviceInfo?.specificModel ?? sourceDrive.name).replacingOccurrences(of: " ", with: "_")
        let basePackageName = "WalkmanBackup_\(devModelClean)_\(timestamp)"

        let fileEntries = files.map { BackupFileEntry(relativePath: $0.relativePath, sizeBytes: $0.sizeBytes) }
        let scopeSummary: String
        switch scope.type {
        case .full: scopeSummary = "Full Library (\(totalCount) files)"
        case .playlists: scopeSummary = "Playlists Scope (\(totalCount) files)"
        case .learning: scopeSummary = "Language Study (\(totalCount) files)"
        case .albums: scopeSummary = "\(scope.selectedAlbumKeys.count) Albums (\(totalCount) files)"
        case .tracks: scopeSummary = "\(scope.selectedTrackPaths.count) Tracks (\(totalCount) files)"
        }

        let manifest = BackupManifest(
            deviceName: deviceInfo?.displayName ?? sourceDrive.name,
            deviceModel: deviceInfo?.specificModel ?? "Walkman",
            sourceDriveMount: sourceDrive.mountPoint,
            sourceDriveName: sourceDrive.name,
            sourceDriveType: sourceDrive.type.rawValue,
            scopeType: scope.type,
            scopeSummary: scopeSummary,
            isEncrypted: isEncrypted,
            totalFiles: totalCount,
            totalBytes: totalBytes,
            files: fileEntries
        )

        if isEncrypted {
            // MARK: Encrypted Stream Archive (.walkmanbackup.enc)
            guard let pass = passphrase, !pass.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw NSError(domain: "BackupRestore", code: 401, userInfo: [NSLocalizedDescriptionKey: "Passphrase is required for encrypted backups."])
            }

            let targetURL = destination.url.appendingPathComponent("\(basePackageName).walkmanbackup.enc")
            let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            guard let key = deriveKey(passphrase: pass, salt: salt) else {
                throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Cryptographic key derivation failed."])
            }

            guard fm.createFile(atPath: targetURL.path, contents: nil),
                  let handle = try? FileHandle(forWritingTo: targetURL) else {
                throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not open target backup container for writing."])
            }

            do {
                // Write Magic WKMENC01
                try writeAll(magicEncryptedHeader.data(using: .utf8)!, to: handle)
                // Write Salt (16 bytes)
                try writeAll(salt, to: handle)

                // Write Public Preview Summary (JSON)
                let summaryDict: [String: Any] = [
                    "deviceName": manifest.deviceName,
                    "deviceModel": manifest.deviceModel,
                    "scopeType": manifest.scopeType.rawValue,
                    "scopeSummary": manifest.scopeSummary,
                    "createdAt": ISO8601DateFormatter().string(from: manifest.createdAt),
                    "totalFiles": manifest.totalFiles,
                    "totalBytes": manifest.totalBytes
                ]
                let summaryData = (try? JSONSerialization.data(withJSONObject: summaryDict, options: [])) ?? Data()
                var sumLen = UInt32(summaryData.count).bigEndian
                try writeAll(Data(bytes: &sumLen, count: 4), to: handle)
                try writeAll(summaryData, to: handle)

                // Write Encrypted Manifest
                let manifestData = try JSONEncoder().encode(manifest)
                guard let sealedManifest = try AES.GCM.seal(manifestData, using: key).combined else {
                    throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to seal encrypted backup manifest."])
                }
                var manLen = UInt32(sealedManifest.count).bigEndian
                try writeAll(Data(bytes: &manLen, count: 4), to: handle)
                try writeAll(sealedManifest, to: handle)

                // Write Total Files count
                var countBig = UInt32(totalCount).bigEndian
                try writeAll(Data(bytes: &countBig, count: 4), to: handle)

                // Stream and encrypt each file with throttled progress reporting
                var bytesDone: Int64 = 0
                var lastProgressTime: CFAbsoluteTime = 0

                for (idx, item) in files.enumerated() {
                    if isOperationCancelled {
                        throw NSError(domain: "BackupRestore", code: -999, userInfo: [NSLocalizedDescriptionKey: "Backup cancelled by user."])
                    }

                    let now = CFAbsoluteTimeGetCurrent()
                    if now - lastProgressTime >= 0.08 || idx == 0 || idx == totalCount - 1 {
                        lastProgressTime = now
                        onProgress(BackupProgress(
                            phase: .encrypting,
                            currentItemName: item.sourceURL.lastPathComponent,
                            itemsProcessed: idx,
                            totalItems: totalCount,
                            bytesProcessed: bytesDone,
                            totalBytes: totalBytes
                        ))
                    }

                    try autoreleasepool {
                        // Sequential direct stream read using throwing FileHandle API
                        let fileData: Data
                        if let readHandle = try? FileHandle(forReadingFrom: item.sourceURL) {
                            defer { try? readHandle.close() }
                            fileData = try readHandle.readToEnd() ?? Data()
                        } else {
                            fileData = try Data(contentsOf: item.sourceURL)
                        }

                        guard let sealedFile = try AES.GCM.seal(fileData, using: key).combined else {
                            throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to encrypt \(item.sourceURL.lastPathComponent)."])
                        }
                        var dLen = UInt64(sealedFile.count).bigEndian
                        try writeAll(Data(bytes: &dLen, count: 8), to: handle)
                        try writeAll(sealedFile, to: handle)
                    }

                    bytesDone += item.sizeBytes
                }

                try handle.synchronize()
                try handle.close()
            } catch {
                try? handle.close()
                try? fm.removeItem(at: targetURL)
                throw error
            }

            onProgress(BackupProgress(
                phase: .completed,
                currentItemName: "Complete",
                itemsProcessed: totalCount,
                totalItems: totalCount,
                bytesProcessed: totalBytes,
                totalBytes: totalBytes
            ))

            return targetURL

        } else {
            // MARK: Unencrypted Bundle Directory (.walkmanbackup)
            let bundleURL = destination.url.appendingPathComponent("\(basePackageName).walkmanbackup")
            try fm.createDirectory(at: bundleURL, withIntermediateDirectories: true)

            do {
                // Write manifest.json
                let manifestURL = bundleURL.appendingPathComponent("manifest.json")
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let manifestData = try encoder.encode(manifest)
                try manifestData.write(to: manifestURL)

                // Copy each file into mirrored relative structure with kernel-level copyfile and directory caching
                var bytesDone: Int64 = 0
                var createdDirs = Set<String>()
                var lastProgressTime: CFAbsoluteTime = 0

                for (idx, item) in files.enumerated() {
                    if isOperationCancelled {
                        throw NSError(domain: "BackupRestore", code: -999, userInfo: [NSLocalizedDescriptionKey: "Backup cancelled by user."])
                    }

                    let now = CFAbsoluteTimeGetCurrent()
                    if now - lastProgressTime >= 0.08 || idx == 0 || idx == totalCount - 1 {
                        lastProgressTime = now
                        onProgress(BackupProgress(
                            phase: .copying,
                            currentItemName: item.sourceURL.lastPathComponent,
                            itemsProcessed: idx,
                            totalItems: totalCount,
                            bytesProcessed: bytesDone,
                            totalBytes: totalBytes
                        ))
                    }

                    let targetFileURL = try safeTargetURL(relativePath: item.relativePath, under: bundleURL)
                    let parentDir = targetFileURL.deletingLastPathComponent()
                    let parentDirPath = parentDir.path

                    // Ensure parent directory exists (cached to avoid redundant disk stats)
                    if !createdDirs.contains(parentDirPath) {
                        if !fm.fileExists(atPath: parentDirPath) {
                            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
                        }
                        createdDirs.insert(parentDirPath)
                    }

                    // Fast kernel-level copy via copyfile(3)
                    let srcPath = item.sourceURL.path
                    let dstPath = targetFileURL.path
                    let status = copyfile(srcPath, dstPath, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_UNLINK))
                    if status != 0 {
                        if fm.fileExists(atPath: dstPath) {
                            try? fm.removeItem(at: targetFileURL)
                        }
                        try fm.copyItem(at: item.sourceURL, to: targetFileURL)
                    }

                    bytesDone += item.sizeBytes
                }
            } catch {
                try? fm.removeItem(at: bundleURL)
                throw error
            }

            onProgress(BackupProgress(
                phase: .completed,
                currentItemName: "Complete",
                itemsProcessed: totalCount,
                totalItems: totalCount,
                bytesProcessed: totalBytes,
                totalBytes: totalBytes
            ))

            return bundleURL
        }
    }

    // MARK: - Inspect & Discover Existing Backups

    public func inspectBackup(at fileURL: URL, destinationType: BackupDestinationType) -> DiscoveredBackup? {
        let fm = FileManager.default
        let name = fileURL.lastPathComponent
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: fileURL.path, isDirectory: &isDir) else { return nil }

        let attrs = try? fm.attributesOfItem(atPath: fileURL.path)
        let modDate = attrs?[.modificationDate] as? Date ?? Date()

        if isDir.boolValue && name.hasSuffix(".walkmanbackup") {
            let manifestURL = fileURL.appendingPathComponent("manifest.json")
            guard fm.fileExists(atPath: manifestURL.path),
                  let data = try? Data(contentsOf: manifestURL),
                  let parsed = try? JSONDecoder().decode(BackupManifest.self, from: data) else {
                return nil
            }
            return DiscoveredBackup(
                url: fileURL,
                filename: name,
                destinationType: destinationType,
                isEncrypted: false,
                dateModified: parsed.createdAt,
                sizeBytes: parsed.totalBytes,
                manifest: parsed
            )
        } else if !isDir.boolValue && name.hasSuffix(".walkmanbackup.enc") {
            let size = attrs?[.size] as? Int64 ?? 0
            var manifestPreview: BackupManifest? = nil
            var hasValidMagic = false

            if let handle = try? FileHandle(forReadingFrom: fileURL) {
                defer { try? handle.close() }
                if let magicData = try? readExact(8, from: handle),
                   let magic = String(data: magicData, encoding: .utf8),
                   magic == magicEncryptedHeader {
                    hasValidMagic = true
                    _ = try? readExact(16, from: handle) // salt
                    if let sumLenData = try? readExact(4, from: handle) {
                        let sumLen = Int(sumLenData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
                        if sumLen > 0 && sumLen < 1_048_576,
                           let sumData = try? readExact(sumLen, from: handle),
                           let json = try? JSONSerialization.jsonObject(with: sumData) as? [String: Any] {
                            let devName = json["deviceName"] as? String ?? "Sony Walkman"
                            let devModel = json["deviceModel"] as? String ?? "Walkman"
                            let summary = json["scopeSummary"] as? String ?? "Encrypted Backup"
                            let count = json["totalFiles"] as? Int ?? 0
                            let bBytes = (json["totalBytes"] as? NSNumber)?.int64Value ?? size
                            let createdDate: Date
                            if let iso = json["createdAt"] as? String,
                               let parsedDate = ISO8601DateFormatter().date(from: iso) {
                                createdDate = parsedDate
                            } else {
                                createdDate = modDate
                            }
                            let scopeType = (json["scopeType"] as? String).flatMap(BackupScopeType.init(rawValue:)) ?? .full

                            manifestPreview = BackupManifest(
                                createdAt: createdDate,
                                deviceName: devName,
                                deviceModel: devModel,
                                sourceDriveMount: "",
                                sourceDriveName: devName,
                                sourceDriveType: "internal",
                                scopeType: scopeType,
                                scopeSummary: summary,
                                isEncrypted: true,
                                totalFiles: count,
                                totalBytes: bBytes,
                                files: []
                            )
                        }
                    }
                }
            }

            guard hasValidMagic else { return nil }

            return DiscoveredBackup(
                url: fileURL,
                filename: name,
                destinationType: destinationType,
                isEncrypted: true,
                dateModified: manifestPreview?.createdAt ?? modDate,
                sizeBytes: size,
                manifest: manifestPreview
            )
        }

        return nil
    }

    public func discoverBackups(in destinations: [BackupDestination]) -> [DiscoveredBackup] {
        var results: [DiscoveredBackup] = []
        var seenPaths = Set<String>()
        let fm = FileManager.default

        for dest in destinations where dest.isAvailable {
            guard let contents = try? fm.contentsOfDirectory(at: dest.url, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else {
                continue
            }

            for fileURL in contents {
                let stdPath = fileURL.standardizedFileURL.path
                guard !seenPaths.contains(stdPath) else { continue }
                if let backup = inspectBackup(at: fileURL, destinationType: dest.type) {
                    seenPaths.insert(stdPath)
                    results.append(backup)
                }
            }
        }

        return results.sorted { $0.dateModified > $1.dateModified }
    }

    // MARK: - Restore Backup

    public func performRestore(
        backupURL: URL,
        targetDrive: WalkmanDrive,
        passphrase: String?,
        onProgress: @escaping (BackupProgress) -> Void
    ) async throws -> RestoreResult {
        resetCancellation()
        let fm = FileManager.default
        let isEncrypted = backupURL.pathExtension.lowercased() == "enc" || backupURL.lastPathComponent.hasSuffix(".enc")
        let targetMountURL = URL(fileURLWithPath: targetDrive.mountPoint)

        if isEncrypted {
            // MARK: Restore from Encrypted Container
            guard let pass = passphrase, !pass.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw NSError(domain: "BackupRestore", code: 401, userInfo: [NSLocalizedDescriptionKey: "Passphrase is required to decrypt this backup."])
            }

            guard let handle = try? FileHandle(forReadingFrom: backupURL) else {
                throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not open backup file for reading."])
            }
            defer { try? handle.close() }

            // 1. Verify Magic
            let magicData = try readExact(8, from: handle)
            guard let magic = String(data: magicData, encoding: .utf8), magic == magicEncryptedHeader else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid backup format or unencrypted file."])
            }

            // 2. Read Salt and derive key
            let salt = try readExact(16, from: handle)
            guard let key = deriveKey(passphrase: pass, salt: salt) else {
                throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Key derivation failed."])
            }

            // 3. Skip Public Summary
            let sumLenData = try readExact(4, from: handle)
            let sumLen = Int(sumLenData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
            guard sumLen >= 0 && sumLen <= 1_048_576 else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Corrupted backup summary header."])
            }
            _ = try readExact(sumLen, from: handle)

            // 4. Decrypt Manifest
            let manLenData = try readExact(4, from: handle)
            let manLen = Int(manLenData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
            guard manLen > 0 && manLen <= 104_857_600 else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Corrupted backup manifest length."])
            }
            let manBoxData = try readExact(manLen, from: handle)

            let decryptedManifestData: Data
            do {
                let box = try AES.GCM.SealedBox(combined: manBoxData)
                decryptedManifestData = try AES.GCM.open(box, using: key)
            } catch {
                throw NSError(domain: "BackupRestore", code: 403, userInfo: [NSLocalizedDescriptionKey: "Incorrect decryption password or corrupted backup file."])
            }

            let manifest = try JSONDecoder().decode(BackupManifest.self, from: decryptedManifestData)

            // 5. Validate all target paths & Check Target Capacity (using live free space)
            var netBytesRequired: Int64 = 0
            for entry in manifest.files {
                let targetURL = try safeTargetURL(relativePath: entry.relativePath, under: targetMountURL)
                if fm.fileExists(atPath: targetURL.path) {
                    let existingSize = (try? fm.attributesOfItem(atPath: targetURL.path)[.size] as? Int64) ?? 0
                    if entry.sizeBytes > existingSize {
                        netBytesRequired += (entry.sizeBytes - existingSize)
                    }
                } else {
                    netBytesRequired += entry.sizeBytes
                }
            }

            let liveFreeBytes = getFreeSpace(for: targetMountURL) ?? targetDrive.freeBytes
            if liveFreeBytes < netBytesRequired {
                let reqMB = Double(netBytesRequired) / 1_048_576.0
                let freeMB = Double(liveFreeBytes) / 1_048_576.0
                throw NSError(domain: "BackupRestore", code: 507, userInfo: [NSLocalizedDescriptionKey: "Insufficient free space on \(targetDrive.name). Requires \(String(format: "%.1f MB", reqMB)) additional space, available \(String(format: "%.1f MB", freeMB))."])
            }

            // 6. Read File Count & validate against manifest
            let countData = try readExact(4, from: handle)
            let fileCount = Int(countData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
            guard fileCount == manifest.files.count else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Backup archive file count mismatch (header: \(fileCount), manifest: \(manifest.files.count))."])
            }

            var bytesRestored: Int64 = 0
            var createdDirs = Set<String>()
            var lastProgressTime: CFAbsoluteTime = 0

            for (idx, entry) in manifest.files.enumerated() {
                if isOperationCancelled {
                    _ = await WalkmanEngine.shared.cleanGhostFiles(mountPoint: targetDrive.mountPoint)
                    sync()
                    throw NSError(domain: "BackupRestore", code: -999, userInfo: [NSLocalizedDescriptionKey: "Restore cancelled by user."])
                }

                let now = CFAbsoluteTimeGetCurrent()
                if now - lastProgressTime >= 0.08 || idx == 0 || idx == fileCount - 1 {
                    lastProgressTime = now
                    onProgress(BackupProgress(
                        phase: .decrypting,
                        currentItemName: (entry.relativePath as NSString).lastPathComponent,
                        itemsProcessed: idx,
                        totalItems: fileCount,
                        bytesProcessed: bytesRestored,
                        totalBytes: manifest.totalBytes
                    ))
                }

                try autoreleasepool {
                    let lenData = try readExact(8, from: handle)
                    let dLenU64 = lenData.withUnsafeBytes { $0.load(as: UInt64.self).bigEndian }
                    guard dLenU64 <= 4_294_967_296 else {
                        throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid encrypted chunk size for \(entry.relativePath)."])
                    }
                    let sealedData = try readExact(Int(dLenU64), from: handle)

                    let fileBytes: Data
                    do {
                        let fileBox = try AES.GCM.SealedBox(combined: sealedData)
                        fileBytes = try AES.GCM.open(fileBox, using: key)
                    } catch {
                        throw NSError(domain: "BackupRestore", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to decrypt \(entry.relativePath). File may be corrupted."])
                    }

                    // Write file to Walkman target (direct write avoids slow .atomic rename on FAT32/exFAT)
                    let targetURL = try safeTargetURL(relativePath: entry.relativePath, under: targetMountURL)
                    let parentDir = targetURL.deletingLastPathComponent()
                    let parentDirPath = parentDir.path

                    if !createdDirs.contains(parentDirPath) {
                        if !fm.fileExists(atPath: parentDirPath) {
                            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
                        }
                        createdDirs.insert(parentDirPath)
                    }

                    if fm.fileExists(atPath: targetURL.path) {
                        try? fm.removeItem(at: targetURL)
                    }
                    try fileBytes.write(to: targetURL)
                }

                bytesRestored += entry.sizeBytes
            }

            // 7. Hardware ghost clean & sync
            onProgress(BackupProgress(phase: .finalizing, currentItemName: "Cleaning ghost files...", itemsProcessed: fileCount, totalItems: fileCount, bytesProcessed: bytesRestored, totalBytes: manifest.totalBytes))
            _ = await WalkmanEngine.shared.cleanGhostFiles(mountPoint: targetDrive.mountPoint)
            sync()

            onProgress(BackupProgress(phase: .completed, currentItemName: "Complete", itemsProcessed: fileCount, totalItems: fileCount, bytesProcessed: bytesRestored, totalBytes: manifest.totalBytes))

            return RestoreResult(totalFilesRestored: fileCount, totalBytesRestored: bytesRestored, destinationMount: targetDrive.mountPoint)

        } else {
            // MARK: Restore from Unencrypted Bundle Directory
            let manifestURL = backupURL.appendingPathComponent("manifest.json")
            guard fm.fileExists(atPath: manifestURL.path),
                  let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? JSONDecoder().decode(BackupManifest.self, from: data) else {
                throw NSError(domain: "BackupRestore", code: 400, userInfo: [NSLocalizedDescriptionKey: "manifest.json missing or invalid in backup bundle."])
            }

            // Validate paths & Check Target Capacity (using live free space)
            var netBytesRequired: Int64 = 0
            for entry in manifest.files {
                _ = try safeTargetURL(relativePath: entry.relativePath, under: backupURL)
                let targetURL = try safeTargetURL(relativePath: entry.relativePath, under: targetMountURL)
                if fm.fileExists(atPath: targetURL.path) {
                    let existingSize = (try? fm.attributesOfItem(atPath: targetURL.path)[.size] as? Int64) ?? 0
                    if entry.sizeBytes > existingSize {
                        netBytesRequired += (entry.sizeBytes - existingSize)
                    }
                } else {
                    netBytesRequired += entry.sizeBytes
                }
            }

            let liveFreeBytes = getFreeSpace(for: targetMountURL) ?? targetDrive.freeBytes
            if liveFreeBytes < netBytesRequired {
                let reqMB = Double(netBytesRequired) / 1_048_576.0
                let freeMB = Double(liveFreeBytes) / 1_048_576.0
                throw NSError(domain: "BackupRestore", code: 507, userInfo: [NSLocalizedDescriptionKey: "Insufficient free space on \(targetDrive.name). Requires \(String(format: "%.1f MB", reqMB)) additional space, available \(String(format: "%.1f MB", freeMB))."])
            }

            var bytesRestored: Int64 = 0
            let totalCount = manifest.files.count
            var createdDirs = Set<String>()
            var lastProgressTime: CFAbsoluteTime = 0

            for (idx, entry) in manifest.files.enumerated() {
                if isOperationCancelled {
                    _ = await WalkmanEngine.shared.cleanGhostFiles(mountPoint: targetDrive.mountPoint)
                    sync()
                    throw NSError(domain: "BackupRestore", code: -999, userInfo: [NSLocalizedDescriptionKey: "Restore cancelled by user."])
                }

                let now = CFAbsoluteTimeGetCurrent()
                if now - lastProgressTime >= 0.08 || idx == 0 || idx == totalCount - 1 {
                    lastProgressTime = now
                    onProgress(BackupProgress(
                        phase: .restoring,
                        currentItemName: (entry.relativePath as NSString).lastPathComponent,
                        itemsProcessed: idx,
                        totalItems: totalCount,
                        bytesProcessed: bytesRestored,
                        totalBytes: manifest.totalBytes
                    ))
                }

                let sourceFileURL = try safeTargetURL(relativePath: entry.relativePath, under: backupURL)
                let targetFileURL = try safeTargetURL(relativePath: entry.relativePath, under: targetMountURL)

                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: sourceFileURL.path, isDirectory: &isDir), !isDir.boolValue else {
                    throw NSError(domain: "BackupRestore", code: 404, userInfo: [NSLocalizedDescriptionKey: "Backup bundle is incomplete: missing file \(entry.relativePath)."])
                }

                let parentDir = targetFileURL.deletingLastPathComponent()
                let parentDirPath = parentDir.path

                if !createdDirs.contains(parentDirPath) {
                    if !fm.fileExists(atPath: parentDirPath) {
                        try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
                    }
                    createdDirs.insert(parentDirPath)
                }

                // COPYFILE_DATA avoids copying macOS xattrs onto FAT32/exFAT Walkman storage
                let srcPath = sourceFileURL.path
                let dstPath = targetFileURL.path
                let status = copyfile(srcPath, dstPath, nil, copyfile_flags_t(COPYFILE_DATA | COPYFILE_UNLINK))
                if status != 0 {
                    if fm.fileExists(atPath: dstPath) {
                        try? fm.removeItem(at: targetFileURL)
                    }
                    try fm.copyItem(at: sourceFileURL, to: targetFileURL)
                }

                bytesRestored += entry.sizeBytes
            }

            // 7. Hardware ghost clean & sync
            onProgress(BackupProgress(phase: .finalizing, currentItemName: "Cleaning ghost files...", itemsProcessed: totalCount, totalItems: totalCount, bytesProcessed: bytesRestored, totalBytes: manifest.totalBytes))
            _ = await WalkmanEngine.shared.cleanGhostFiles(mountPoint: targetDrive.mountPoint)
            sync()

            onProgress(BackupProgress(phase: .completed, currentItemName: "Complete", itemsProcessed: totalCount, totalItems: totalCount, bytesProcessed: bytesRestored, totalBytes: manifest.totalBytes))

            return RestoreResult(totalFilesRestored: totalCount, totalBytesRestored: bytesRestored, destinationMount: targetDrive.mountPoint)
        }
    }
}

import Foundation

// =============================================================================
// NON-LOCAL WALKMAN IMPORT POLICY
// Controls whether external tracks (outside Local Library folders) transferred
// to a Sony Walkman are also mirrored into the user's Local Music Library.
// =============================================================================

public enum NonLocalWalkmanImportPolicy: String, CaseIterable, Identifiable, Sendable {
    case ask = "ask"
    case always = "always"
    case never = "never"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ask: return "Ask Every Time"
        case .always: return "Always Include"
        case .never: return "Never Include"
        }
    }

    public var subtitle: String {
        switch self {
        case .ask: return "Prompt when adding external music to a Walkman"
        case .always: return "Automatically copy external Walkman transfers into Local Library"
        case .never: return "Transfer to Walkman only without copying to Local Library"
        }
    }
}

public enum LocalLibraryImportHelper {
    public static let policyDefaultsKey = "walkman_non_local_import_policy"

    public static var currentPolicy: NonLocalWalkmanImportPolicy {
        get {
            let raw = UserDefaults.standard.string(forKey: policyDefaultsKey) ?? NonLocalWalkmanImportPolicy.ask.rawValue
            return NonLocalWalkmanImportPolicy(rawValue: raw) ?? .ask
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: policyDefaultsKey)
        }
    }

    /// Returns true if `url` resides inside any configured Local Music Library folder.
    public static func isURLInLocalLibrary(_ url: URL, folders: [LocalMusicFolder]) -> Bool {
        let stdPath = url.standardizedFileURL.path
        for folder in folders where !folder.isMissing {
            let folderPath = folder.url.standardizedFileURL.path
            let prefix = folderPath.hasSuffix("/") ? folderPath : folderPath + "/"
            if stdPath == folderPath || stdPath.hasPrefix(prefix) {
                return true
            }
        }
        return false
    }

    /// Returns all pending transfer items whose source files are outside the user's Local Music Library.
    public static func nonLocalPendingItems(in queue: [TransferItem], folders: [LocalMusicFolder]) -> [TransferItem] {
        guard !folders.isEmpty else { return [] }
        return queue.filter { item in
            item.status == .pending && !isURLInLocalLibrary(item.sourceURL, folders: folders)
        }
    }

    /// Mirrors an already Walkman-optimized audio file (plus companion .lrc and cover.jpg) into the primary Local Library folder.
    @discardableResult
    public static func mirrorOptimizedTrackToLocalLibrary(
        optimizedFileURL: URL,
        artist: String,
        album: String,
        targetLocalRoot: URL
    ) -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: optimizedFileURL.path) else { return nil }

        let cleanArtist = WalkmanEngine.shared.sanitizeFilename(artist.isEmpty ? "Unknown Artist" : artist)
        let cleanAlbum = WalkmanEngine.shared.sanitizeFilename(album.isEmpty ? "Unknown Album" : album)
        let albumDir = targetLocalRoot
            .appendingPathComponent(cleanArtist, isDirectory: true)
            .appendingPathComponent(cleanAlbum, isDirectory: true)

        do {
            try fm.createDirectory(at: albumDir, withIntermediateDirectories: true)
            let destURL = albumDir.appendingPathComponent(optimizedFileURL.lastPathComponent)
            if !fm.fileExists(atPath: destURL.path) {
                try fm.copyItem(at: optimizedFileURL, to: destURL)
            }

            // Mirror companion .lrc lyrics if present
            let srcLrc = optimizedFileURL.deletingPathExtension().appendingPathExtension("lrc")
            let destLrc = destURL.deletingPathExtension().appendingPathExtension("lrc")
            if fm.fileExists(atPath: srcLrc.path), !fm.fileExists(atPath: destLrc.path) {
                try? fm.copyItem(at: srcLrc, to: destLrc)
            }

            // Mirror album cover.jpg if present and missing in local album directory
            let srcCover = optimizedFileURL.deletingLastPathComponent().appendingPathComponent("cover.jpg")
            let destCover = albumDir.appendingPathComponent("cover.jpg")
            if fm.fileExists(atPath: srcCover.path), !fm.fileExists(atPath: destCover.path) {
                try? fm.copyItem(at: srcCover, to: destCover)
            }

            return destURL
        } catch {
            print("[LocalLibraryImportHelper] Mirror failed for \(optimizedFileURL.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
    }
}

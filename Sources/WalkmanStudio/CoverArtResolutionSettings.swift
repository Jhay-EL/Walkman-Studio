import Foundation
import CoreGraphics
import Combine

public enum CoverArtResolutionPreset: String, CaseIterable, Identifiable, Sendable {
    case adaptive = "adaptive"
    case standard600 = "600"
    case classic800 = "800"
    case high1200 = "1200"
    case ultra1500 = "1500"
    case original3000 = "3000"

    public var id: String { rawValue }

    public var menuTitle: String {
        switch self {
        case .adaptive: return "Adaptive (Based on Device Model)"
        case .standard600: return "Standard (600 × 600)"
        case .classic800: return "Walkman Classic (800 × 800)"
        case .high1200: return "High Resolution (1200 × 1200)"
        case .ultra1500: return "Ultra High (1500 × 1500)"
        case .original3000: return "Original (Up to 3000 × 3000)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .adaptive: return "Adaptive"
        case .standard600: return "Standard"
        case .classic800: return "Walkman Classic"
        case .high1200: return "High Resolution"
        case .ultra1500: return "Ultra High"
        case .original3000: return "Original"
        }
    }

    public var fixedDimension: Int? {
        switch self {
        case .adaptive: return nil
        case .standard600: return 600
        case .classic800: return 800
        case .high1200: return 1200
        case .ultra1500: return 1500
        case .original3000: return 3000
        }
    }
}

public final class CoverArtResolutionSettings: ObservableObject, @unchecked Sendable {
    public static let shared = CoverArtResolutionSettings()

    private static let presetDefaultsKey = "walkman_cover_art_resolution_preset"

    private let stateLock = NSLock()
    private var lockedPreset: CoverArtResolutionPreset
    private var lockedActiveDeviceInfo: WalkmanDeviceInfo?

    @Published public var preset: CoverArtResolutionPreset {
        didSet {
            stateLock.lock()
            lockedPreset = preset
            stateLock.unlock()
            UserDefaults.standard.set(preset.rawValue, forKey: Self.presetDefaultsKey)
        }
    }

    @Published public var activeDeviceInfo: WalkmanDeviceInfo? {
        didSet {
            stateLock.lock()
            lockedActiveDeviceInfo = activeDeviceInfo
            stateLock.unlock()
        }
    }

    private init() {
        let savedRaw = UserDefaults.standard.string(forKey: Self.presetDefaultsKey) ?? CoverArtResolutionPreset.adaptive.rawValue
        let initialPreset = CoverArtResolutionPreset(rawValue: savedRaw) ?? .adaptive
        self.lockedPreset = initialPreset
        self.lockedActiveDeviceInfo = nil
        self.preset = initialPreset
        self.activeDeviceInfo = nil
    }

    public var currentPreset: CoverArtResolutionPreset {
        stateLock.lock()
        defer { stateLock.unlock() }
        return lockedPreset
    }

    public var currentActiveDeviceInfo: WalkmanDeviceInfo? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return lockedActiveDeviceInfo
    }

    /// Resolves the target maximum pixel dimension for embedded & folder cover art.
    public func effectiveMaxDimension(
        for deviceInfo: WalkmanDeviceInfo? = nil,
        isLocalTarget: Bool = false
    ) -> CGFloat {
        let selectedPreset = currentPreset
        if let fixed = selectedPreset.fixedDimension {
            return CGFloat(fixed)
        }

        if isLocalTarget {
            return 1200
        }

        let resolvedInfo = deviceInfo ?? currentActiveDeviceInfo ?? WalkmanDeviceDetector.shared.currentLastKnownInternalDevice
        return Self.adaptiveDimension(for: resolvedInfo)
    }

    /// Adaptive hardware mapping for Sony Walkman DAPs and Local Mac Library.
    public static func adaptiveDimension(for deviceInfo: WalkmanDeviceInfo?) -> CGFloat {
        guard let info = deviceInfo else {
            // Local Mac Library / no Walkman connected
            return 1200
        }

        // Android Walkman DAPs (NW-A100/A300, NW-ZX500/ZX700, NW-WM1AM2/ZM2)
        if !info.isNonAndroid {
            return 1200
        }

        // Compact / Legacy Sony OS Walkmans (QVGA / compact displays)
        let haystack = [info.modelRaw, info.specificModel, info.seriesName, info.displayName]
            .joined(separator: " ")
            .uppercased()

        let compactTokens = [
            "A10 SERIES", "A15", "A16", "A17",
            "A20 SERIES", "A25", "A26", "A27",
            "E390", "E393", "E394", "E395", "E380", "E580",
            "S310", "S313", "S314", "S315",
            "WS410", "WS413", "WS414", "WS620", "WS623", "WS625",
            "B180", "B183",
            "A800", "A820", "A840", "A860"
        ]
        if compactTokens.contains(where: { haystack.contains($0) }) {
            return 600
        }

        // Classic Sony OS Hi-Res DAPs (NW-A30/A40/A50, NW-ZX100/ZX300, NW-WM1A/WM1Z)
        return 800
    }

    /// Returns JPEG compression quality: 0.95 for high-res (>= 1200px), 0.92 for standard/classic.
    public func effectiveJPEGQuality(for dimension: CGFloat) -> CGFloat {
        dimension >= 1200 ? 0.95 : 0.92
    }

    /// Human-readable active resolution status for the macOS topbar menu.
    public var activeStatusSummary: String {
        let dim = Int(effectiveMaxDimension())
        let selectedPreset = currentPreset
        if selectedPreset == .adaptive {
            if let info = currentActiveDeviceInfo ?? WalkmanDeviceDetector.shared.currentLastKnownInternalDevice {
                return "Active: \(dim) × \(dim) (\(info.displayName))"
            }
            return "Active: \(dim) × \(dim) (Local Library)"
        }
        return "Active: \(dim) × \(dim) (\(selectedPreset.shortLabel))"
    }

    /// Short resolution label (e.g. "800×800" or "1200×1200") for UI hints and footers.
    public func activeDimensionLabel(isLocalTarget: Bool = false) -> String {
        let dim = Int(effectiveMaxDimension(isLocalTarget: isLocalTarget))
        return "\(dim)×\(dim)"
    }
}

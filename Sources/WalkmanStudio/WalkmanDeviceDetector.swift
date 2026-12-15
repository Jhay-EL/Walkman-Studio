import Foundation

public struct SupportedWalkmanModel: Identifiable, Sendable {
    public var id: String { modelCode }
    public let series: String
    public let modelCode: String
    public let description: String
    public let releaseYear: String
    public let storageOptions: String
    public let osType: String
    
    public init(series: String, modelCode: String, description: String, releaseYear: String, storageOptions: String, osType: String = "Sony OS (Linux DAP)") {
        self.series = series
        self.modelCode = modelCode
        self.description = description
        self.releaseYear = releaseYear
        self.storageOptions = storageOptions
        self.osType = osType
    }
}

public struct UnsupportedWalkmanModel: Identifiable, Sendable {
    public var id: String { modelCode }
    public let modelCode: String
    public let androidVersion: String
    public let reason: String
}

public final class WalkmanDeviceDetector: @unchecked Sendable {
    public static let shared = WalkmanDeviceDetector()
    
    // Persistent & Session Device Model Cache (prevents false model guessing when internal drive is ejected)
    private let cacheLock = NSLock()
    private var lastKnownInternalDevice: WalkmanDeviceInfo? = nil
    private var lastKnownDeviceByModelRaw: [String: WalkmanDeviceInfo] = [:]
    
    public var currentLastKnownInternalDevice: WalkmanDeviceInfo? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return lastKnownInternalDevice
    }
    
    // -------------------------------------------------------------------------
    // All Supported Non-Android Sony Walkman Hardware
    // -------------------------------------------------------------------------
    public static let supportedSeriesCategories: [(category: String, models: [SupportedWalkmanModel])] = [
        (
            category: "NW-A Series (Sony OS / Linux DAP)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-A50 Series",
                    modelCode: "NW-A55 / NW-A55HN / NW-A55L",
                    description: "High-Resolution Audio, S-Master HX, DSEE HX, Vinyl Processor, USB DAC, LDAC / aptX HD",
                    releaseYear: "2018",
                    storageOptions: "16GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A50 Series",
                    modelCode: "NW-A56 / NW-A56HN",
                    description: "High-Resolution Audio, S-Master HX, DSEE HX, Vinyl Processor, USB DAC",
                    releaseYear: "2018",
                    storageOptions: "32GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A50 Series",
                    modelCode: "NW-A57",
                    description: "High-Resolution Audio, S-Master HX, DSEE HX, Vinyl Processor, USB DAC",
                    releaseYear: "2018",
                    storageOptions: "64GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A40 Series",
                    modelCode: "NW-A45 / NW-A45HN / NW-A46 / NW-A47",
                    description: "High-Resolution Audio, S-Master HX, DSEE HX, USB DAC Mode, Ambient Sound",
                    releaseYear: "2017",
                    storageOptions: "16GB / 32GB / 64GB + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A30 Series",
                    modelCode: "NW-A35 / NW-A35HN / NW-A36 / NW-A37",
                    description: "High-Resolution Audio, S-Master HX, DSD playback via PCM, 3.1-inch Touchscreen",
                    releaseYear: "2016",
                    storageOptions: "16GB / 32GB / 64GB + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A20 Series",
                    modelCode: "NW-A25 / NW-A25HN / NW-A27HN",
                    description: "High-Resolution Audio, Digital Noise Cancelling, LDAC Bluetooth, Slim form factor",
                    releaseYear: "2015",
                    storageOptions: "16GB / 64GB + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-A10 Series",
                    modelCode: "NW-A15 / NW-A17",
                    description: "Ultra-compact High-Resolution Audio Player with S-Master HX & DSEE HX",
                    releaseYear: "2014",
                    storageOptions: "16GB / 64GB + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "Legacy A Series",
                    modelCode: "NW-A800 / NW-A820 / NW-A840 / NW-A860",
                    description: "Classic Non-Android Sony MP3/AAC/WAV Mass Storage Players",
                    releaseYear: "2007–2011",
                    storageOptions: "8GB–64GB Flash"
                )
            ]
        ),
        (
            category: "NW-A Series (Android Walkman DAP)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-A300 Series",
                    modelCode: "NW-A306 / NW-A307",
                    description: "High-Resolution Audio, S-Master HX, DSEE Ultimate, Android 12 / 13, 3.6-inch HD display, USB-C",
                    releaseYear: "2023",
                    storageOptions: "32GB / 64GB Internal + MicroSD",
                    osType: "Android Walkman OS (Android 12/13)"
                ),
                SupportedWalkmanModel(
                    series: "NW-A100 Series",
                    modelCode: "NW-A105 / NW-A106 / NW-A107 / NW-A100TPS",
                    description: "High-Resolution Audio, S-Master HX, DSEE Ultimate, Android 9, Vinyl Processor, USB-C",
                    releaseYear: "2019",
                    storageOptions: "16GB / 32GB / 64GB + MicroSD",
                    osType: "Android Walkman OS (Android 9)"
                )
            ]
        ),
        (
            category: "NW-ZX Series (Android Walkman Flagship)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-ZX700 Series",
                    modelCode: "NW-ZX706 / NW-ZX707",
                    description: "Flagship High-Res DAP, Balanced 4.4mm, Native DSD, S-Master HX, Android 12, 5.0-inch HD display",
                    releaseYear: "2023",
                    storageOptions: "64GB Internal + MicroSD",
                    osType: "Android Walkman OS (Android 12)"
                ),
                SupportedWalkmanModel(
                    series: "NW-ZX500 Series",
                    modelCode: "NW-ZX505 / NW-ZX507",
                    description: "High-Res DAP, Balanced 4.4mm, Native DSD 11.2MHz, S-Master HX, Android 9, Aluminum chassis",
                    releaseYear: "2019",
                    storageOptions: "16GB / 64GB Internal + MicroSD",
                    osType: "Android Walkman OS (Android 9)"
                )
            ]
        ),
        (
            category: "Signature Series (Android Reference Flagships)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-WM1 Series M2",
                    modelCode: "NW-WM1AM2",
                    description: "Signature Series Reference Flagship, Precision Milled Aluminum, Balanced 4.4mm, Android 11, S-Master HX",
                    releaseYear: "2022",
                    storageOptions: "128GB Internal + MicroSD",
                    osType: "Android Walkman OS (Android 11)"
                ),
                SupportedWalkmanModel(
                    series: "NW-WM1 Series M2",
                    modelCode: "NW-WM1ZM2",
                    description: "Ultimate Reference Flagship, 99.99% Gold-Plated OFC Chassis, Kimber Kable, Balanced 4.4mm, Android 11",
                    releaseYear: "2022",
                    storageOptions: "256GB Internal + MicroSD",
                    osType: "Android Walkman OS (Android 11)"
                )
            ]
        ),
        (
            category: "NW-ZX Series (Non-Android Flagships)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-ZX300 Series",
                    modelCode: "NW-ZX300",
                    description: "Balanced 4.4mm Output, S-Master HX, Native DSD 11.2MHz, 384kHz/32-bit PCM, MQA, USB DAC",
                    releaseYear: "2017",
                    storageOptions: "64GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-ZX300 Series",
                    modelCode: "NW-ZX300A",
                    description: "Balanced 4.4mm Output, S-Master HX, Native DSD, MQA, USB DAC Mode",
                    releaseYear: "2017",
                    storageOptions: "16GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-ZX100 Series",
                    modelCode: "NW-ZX100 / NW-ZX100HN",
                    description: "High-Resolution Audio, S-Master HX, DSEE HX, LDAC, CNC Aluminum chassis",
                    releaseYear: "2015",
                    storageOptions: "128GB Internal + MicroSD"
                )
            ]
        ),
        (
            category: "Signature Series (Non-Android Reference Flagships)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-WM1 Series",
                    modelCode: "NW-WM1A",
                    description: "Signature Series Reference Flagship, Precision Milled Aluminum, Balanced 4.4mm Pentaconn, Dual Clocks",
                    releaseYear: "2016",
                    storageOptions: "128GB Internal + MicroSD"
                ),
                SupportedWalkmanModel(
                    series: "NW-WM1 Series",
                    modelCode: "NW-WM1Z",
                    description: "Ultimate Reference Flagship, Gold-Plated Oxygen-Free Copper (OFC) Chassis, Kimber Kable internal wiring",
                    releaseYear: "2016",
                    storageOptions: "256GB Internal + MicroSD"
                )
            ]
        ),
        (
            category: "Sports & Wearable Series (Non-Android)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-WS620 Series",
                    modelCode: "NW-WS623 / NW-WS625",
                    description: "Waterproof & Saltwater Resistant, Dustproof, Bluetooth with Ambient Sound Mode",
                    releaseYear: "2017",
                    storageOptions: "4GB / 16GB Waterproof Flash"
                ),
                SupportedWalkmanModel(
                    series: "NW-WS410 Series",
                    modelCode: "NW-WS413 / NW-WS414",
                    description: "All-in-One Ergonomic Waterproof & Saltwater Sports Walkman",
                    releaseYear: "2016",
                    storageOptions: "4GB / 8GB Waterproof Flash"
                )
            ]
        ),
        (
            category: "Compact & Stick Series (Non-Android)",
            models: [
                SupportedWalkmanModel(
                    series: "NW-E390 Series",
                    modelCode: "NW-E393 / NW-E394 / NW-E395",
                    description: "Lightweight Compact Walkman with FM Radio, ClearAudio+, 35-hour battery life",
                    releaseYear: "2016",
                    storageOptions: "4GB / 8GB / 16GB"
                ),
                SupportedWalkmanModel(
                    series: "NW-S310 Series",
                    modelCode: "NW-S313 / NW-S315",
                    description: "Compact Sony OS Walkman with Digital Noise Cancelling",
                    releaseYear: "2017",
                    storageOptions: "4GB / 16GB"
                ),
                SupportedWalkmanModel(
                    series: "NW-B180 Series",
                    modelCode: "NW-B183 / NW-B183F",
                    description: "Direct USB Plug Stick Walkman with Bass Boost & Quick Charge",
                    releaseYear: "2014",
                    storageOptions: "4GB Built-in USB"
                )
            ]
        )
    ]
    
    // -------------------------------------------------------------------------
    // Unsupported Models (Legacy placeholder, all Sony Android Walkmans supported)
    // -------------------------------------------------------------------------
    public static let unsupportedAndroidModels: [UnsupportedWalkmanModel] = []
    
    // -------------------------------------------------------------------------
    // Accurate Detection from Hardware Volumes
    // -------------------------------------------------------------------------
    public struct VolumeInspectionResult: Sendable {
        public let isWalkman: Bool
        public let isSupported: Bool
        public let isInternal: Bool
        public let isMicroSD: Bool
        public let modelRaw: String?
        public let vendor: String?
        public let rawXml: String?
    }
    
    /// Checks whether a model identifier belongs to a supported Sony Walkman DAP (Sony OS or Android DAP)
    public static func isSupportedModel(modelRaw: String) -> Bool {
        let clean = modelRaw.uppercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        
        // Supported Sony DAP series tokens (Non-Android & Android-based Walkmans)
        let supported = [
            // Android-based Walkman Series
            "A300", "A306", "A307",
            "A100", "A105", "A106", "A107",
            "ZX700", "ZX706", "ZX707",
            "ZX500", "ZX505", "ZX507",
            "WM1AM2", "WM1ZM2",
            // Non-Android Sony DAP series
            "A50", "A55", "A56", "A57",
            "A40", "A45", "A46", "A47",
            "A30", "A35", "A36", "A37",
            "A20", "A25", "A27",
            "A10", "A15", "A17",
            "A800", "A820", "A840", "A860",
            "ZX300", "ZX100",
            "WM1", "WM1A", "WM1Z",
            "WS620", "WS623", "WS625",
            "WS410", "WS413", "WS414",
            "E390", "E393", "E394", "E395",
            "S310", "S313", "S315",
            "B180", "B183"
        ]
        
        for token in supported {
            if clean.contains(token) {
                return true
            }
        }
        
        return false
    }

    /// Returns the asset file identifier for the corresponding Walkman hardware image
    public static func iconKey(for modelString: String?) -> String {
        guard let raw = modelString?.uppercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "") else {
            return "nw-a50"
        }
        
        if raw.contains("WM1ZM2") {
            return "nw-wm1zm2"
        } else if raw.contains("WM1AM2") {
            return "nw-wm1am2"
        } else if raw.contains("WM1Z") {
            return "nw-wm1z"
        } else if raw.contains("WM1") {
            return "nw-wm1a"
        } else if raw.contains("ZX700") || raw.contains("ZX706") || raw.contains("ZX707") {
            return "nw-zx700"
        } else if raw.contains("ZX500") || raw.contains("ZX505") || raw.contains("ZX507") {
            return "nw-zx500"
        } else if raw.contains("ZX300") {
            return "nw-zx300"
        } else if raw.contains("ZX100") {
            return "nw-zx100"
        } else if raw.contains("A300") || raw.contains("A306") || raw.contains("A307") {
            return "nw-a300"
        } else if raw.contains("A100") || raw.contains("A105") || raw.contains("A106") || raw.contains("A107") {
            return "nw-a100"
        } else if raw.contains("A50") || raw.contains("A55") || raw.contains("A56") || raw.contains("A57") {
            return "nw-a50"
        } else if raw.contains("A40") || raw.contains("A45") || raw.contains("A46") || raw.contains("A47") {
            return "nw-a40"
        } else if raw.contains("A30") || raw.contains("A35") || raw.contains("A36") || raw.contains("A37") {
            return "nw-a30"
        } else if raw.contains("A20") || raw.contains("A25") || raw.contains("A27") {
            return "nw-a20"
        } else if raw.contains("A10") || raw.contains("A15") || raw.contains("A17") {
            return "nw-a10"
        } else if raw.contains("WS620") || raw.contains("WS623") || raw.contains("WS625") {
            return "nw-ws620"
        } else if raw.contains("WS410") || raw.contains("WS413") || raw.contains("WS414") {
            return "nw-ws410"
        } else if raw.contains("E390") || raw.contains("E393") || raw.contains("E394") || raw.contains("E395") {
            return "nw-e390"
        } else if raw.contains("S310") || raw.contains("S313") || raw.contains("S315") {
            return "nw-s310"
        } else if raw.contains("B180") || raw.contains("B183") {
            return "nw-b180"
        } else {
            return "nw-a50"
        }
    }

    /// Inspects a mounted volume URL for authentic Sony Walkman hardware signatures
    public static func inspectVolume(at volumeURL: URL) -> VolumeInspectionResult? {
        let primaryXml = volumeURL.appendingPathComponent("default-capability.xml")
        let secondaryXml = volumeURL.appendingPathComponent("DEFAULT-CAPABILITY.XML")
        
        let xmlURL = FileManager.default.fileExists(atPath: primaryXml.path) ? primaryXml :
            (FileManager.default.fileExists(atPath: secondaryXml.path) ? secondaryXml : nil)
            
        if let url = xmlURL,
           let data = try? Data(contentsOf: url),
           let xml = String(data: data, encoding: .isoLatin1) ?? String(data: data, encoding: .utf8) {
            
            let vendor = extractXmlTag(tag: "vendor", from: xml)
            let classType = extractXmlTag(tag: "class", from: xml)
            let modelRaw = extractXmlTag(tag: "model", from: xml)
            let storageType = extractXmlTag(tag: "type", from: xml)?.uppercased()
            
            let vendorIsSony = vendor?.lowercased().contains("sony") ?? false
            let classIsWalkman = classType?.uppercased().contains("WALKMAN") ?? false
            let modelIsWalkman = modelRaw?.uppercased().contains("NW") ?? false
            
            guard vendorIsSony || classIsWalkman || modelIsWalkman else {
                return nil
            }
            
            let model = modelRaw ?? "NW-A50Series"
            let supported = isSupportedModel(modelRaw: model)
            let isInternal = (storageType == "INTERNAL") || (!volumeURL.lastPathComponent.uppercased().contains("SD") && storageType != "CARD")
            let isMicroSD = (storageType == "CARD") || volumeURL.lastPathComponent.uppercased().contains("SD")
            
            return VolumeInspectionResult(
                isWalkman: true,
                isSupported: supported,
                isInternal: isInternal,
                isMicroSD: isMicroSD,
                modelRaw: model,
                vendor: vendor,
                rawXml: xml
            )
        }
        
        // No XML: check for authentic Sony hardware signature files
        let volName = volumeURL.lastPathComponent.uppercased()
        let hasDevIcon = FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("DevIcon.fil").path)
        let hasSonyCardInd = FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Sony_Card.IND").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("SONY_CARD.IND").path)
        let hasMusicDir = FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("MUSIC").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Music").path)
        
        // Strict Sony Android Walkman app data signatures (never present on generic non-Sony Android devices)
        let hasSonyWalkmanPackage = FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/data/com.sony.snei.walkman").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/data/com.sony.walkman").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/media/com.sony.snei.walkman").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/media/com.sony.walkman").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/data/com.sony.walkman.soundsettings").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/data/com.sony.walkman.cassette").path)
            || FileManager.default.fileExists(atPath: volumeURL.appendingPathComponent("Android/data/com.sony.walkman.musiccenter").path)
        
        let connectedUsb = WalkmanUSBDetector.shared.connectedDevices.first(where: { $0.isAndroid })
        let connectedAnySonyUsb = WalkmanUSBDetector.shared.connectedDevices.first
        
        // Android Internal Storage Heuristic:
        let isAndroidInternalNamed = volName.contains("INTERNAL")
            || volName.contains("SHARED")
            || volName.contains("PRIMARY")
            || volName.contains("WM1")
            || volName.contains("ZX70")
            || volName.contains("ZX50")
            || volName.contains("A30")
            || volName.contains("A10")
            || volName.contains("STORAGE")
            || (volName.contains("WALKMAN") && !volName.contains("SD") && !volName.contains("CARD"))
            
        let isInternalCandidate = isAndroidInternalNamed
            || (hasSonyWalkmanPackage && !hasSonyCardInd)
            || (connectedUsb != nil && !hasSonyCardInd && !volName.contains("SD"))
            || (volName.hasPrefix("NW-") && !volName.contains("SD"))
        
        // Internal heuristic: Authentic internal storage (Sony OS or Android DAP)
        if isInternalCandidate && (hasDevIcon || hasMusicDir || hasSonyWalkmanPackage || connectedUsb != nil) {
            let model: String
            if let usb = connectedUsb {
                model = usb.modelName
            } else if volName.hasPrefix("NW-") {
                model = volName
            } else if volName.contains("WM1AM2") {
                model = "NW-WM1AM2"
            } else if volName.contains("WM1ZM2") {
                model = "NW-WM1ZM2"
            } else if volName.contains("ZX707") {
                model = "NW-ZX707"
            } else if volName.contains("ZX507") {
                model = "NW-ZX507"
            } else if volName.contains("A306") || volName.contains("A307") {
                model = "NW-A306"
            } else if volName.contains("A105") || volName.contains("A106") {
                model = "NW-A105"
            } else if hasSonyWalkmanPackage {
                // Capacity-based heuristic for Android Walkmans:
                // NW-A105 / NW-A306: ~32 GB internal (< 50 GB)
                // NW-ZX507 / NW-ZX707: ~64 GB internal (50-99 GB)
                // NW-WM1AM2: ~128 GB internal (100-199 GB)
                // NW-WM1ZM2: ~256 GB internal (>= 200 GB)
                var statv = statvfs()
                if statvfs(volumeURL.path, &statv) == 0 && statv.f_frsize > 0 && statv.f_blocks > 0 {
                    let totalGb = Double(Int64(statv.f_frsize) * Int64(statv.f_blocks)) / (1024 * 1024 * 1024)
                    if totalGb >= 200 {
                        model = "NW-WM1ZM2"
                    } else if totalGb >= 100 {
                        model = "NW-WM1AM2"
                    } else if totalGb >= 50 {
                        model = "NW-ZX707"
                    } else {
                        model = "NW-A306"
                    }
                } else {
                    model = "NW-WM1AM2"
                }
            } else {
                model = volName
            }
            
            return VolumeInspectionResult(
                isWalkman: true,
                isSupported: true,
                isInternal: true,
                isMicroSD: false,
                modelRaw: model,
                vendor: "Sony Corporation",
                rawXml: nil
            )
        }
        
        // MicroSD heuristic: MUST possess authentic Sony Walkman signatures or be mounted alongside a confirmed Sony USB Walkman:
        // 1. Sony_Card.IND (Sony format marker)
        // 2. DevIcon.fil with MUSIC/Music folder (Sony device icon)
        // 3. Sony Walkman Android package data (com.sony.walkman / com.sony.snei.walkman)
        // 4. Volume name starts with "NW-" / "NWZ-" with MUSIC/Music folder
        // 5. SD/Card/NO NAME volume with MUSIC/Music folder while a Sony Walkman USB device (Android or Sony OS like NWZ-A15) is connected
        let isSdOrUnlabeledVol = volName.contains("SD")
            || volName.contains("CARD")
            || volName == "NO NAME"
            || volName == "UNTITLED"
        let isAuthenticSonyMicroSD = hasSonyCardInd
            || (hasDevIcon && hasMusicDir)
            || (hasSonyWalkmanPackage && hasMusicDir)
            || ((volName.hasPrefix("NW-") || volName.hasPrefix("NWZ-")) && hasMusicDir)
            || (isSdOrUnlabeledVol && hasMusicDir && connectedAnySonyUsb != nil)
            
        if isAuthenticSonyMicroSD {
            let model: String?
            if let usb = connectedAnySonyUsb {
                model = usb.modelName
            } else if volName.hasPrefix("NW-") || volName.hasPrefix("NWZ-") {
                model = volName
            } else if hasSonyWalkmanPackage {
                model = WalkmanDeviceDetector.shared.currentLastKnownInternalDevice?.modelRaw ?? "NW-A300Series"
            } else {
                model = nil
            }
            return VolumeInspectionResult(
                isWalkman: true,
                isSupported: true,
                isInternal: false,
                isMicroSD: true,
                modelRaw: model,
                vendor: "Sony Corporation",
                rawXml: nil
            )
        }
        
        return nil
    }

    public func detect(drives: [WalkmanDrive]) -> WalkmanDeviceInfo? {
        return detectDevices(drives: drives).first?.deviceInfo
    }

    public func detectDevices(drives: [WalkmanDrive]) -> [WalkmanDevice] {
        guard !drives.isEmpty else { return [] }

        let internalDrives = drives.filter { $0.type == .internal }
        var microsdDrives = drives.filter { $0.type == .microsd }

        func readXml(from mountPoint: String) -> String? {
            let p1 = URL(fileURLWithPath: mountPoint).appendingPathComponent("default-capability.xml")
            let p2 = URL(fileURLWithPath: mountPoint).appendingPathComponent("DEFAULT-CAPABILITY.XML")
            if let data = try? Data(contentsOf: p1), let s = String(data: data, encoding: .isoLatin1) ?? String(data: data, encoding: .utf8) {
                return s
            }
            if let data = try? Data(contentsOf: p2), let s = String(data: data, encoding: .isoLatin1) ?? String(data: data, encoding: .utf8) {
                return s
            }
            return nil
        }

        func extractVolumeIndex(from mountPoint: String) -> Int {
            let last = URL(fileURLWithPath: mountPoint).lastPathComponent
            let parts = last.split(separator: " ")
            if parts.count > 1, let num = Int(parts.last!) {
                return num
            }
            return 0
        }

        var devices: [WalkmanDevice] = []

        // Pair each internal drive with its companion MicroSD drive if present
        for intDrive in internalDrives {
            let intXml = readXml(from: intDrive.mountPoint)
            let intModel = intXml.flatMap { Self.extractXmlTag(tag: "model", from: $0) }
            let intIdx = extractVolumeIndex(from: intDrive.mountPoint)

            var bestSdIndex: Int? = nil
            for (idx, sdDrive) in microsdDrives.enumerated() {
                let sdXml = readXml(from: sdDrive.mountPoint)
                let sdModel = sdXml.flatMap { Self.extractXmlTag(tag: "model", from: $0) }
                let sdIdx = extractVolumeIndex(from: sdDrive.mountPoint)

                // 1. Both have model XML and models match
                if let im = intModel, let sm = sdModel, im.localizedCaseInsensitiveCompare(sm) == .orderedSame {
                    if intIdx == sdIdx {
                        bestSdIndex = idx
                        break
                    }
                    if bestSdIndex == nil {
                        bestSdIndex = idx
                    }
                } else if intIdx == sdIdx && intIdx > 0 {
                    // 2. Matching numbered suffix e.g. WALKMAN 1 and SD_CARD 1
                    bestSdIndex = idx
                    break
                }
            }

            // Fallback: If only 1 internal drive and 1 SD card remain, pair them
            if bestSdIndex == nil && internalDrives.count == 1 && microsdDrives.count == 1 {
                bestSdIndex = 0
            }

            var pairedDrives: [WalkmanDrive] = [intDrive]
            var pairedSd: WalkmanDrive? = nil
            if let sdIdx = bestSdIndex {
                pairedSd = microsdDrives.remove(at: sdIdx)
                pairedDrives.append(pairedSd!)
            }

            let hasCfw = pairedDrives.contains(where: { $0.hasCfw })
            let capacityGb = Double(intDrive.totalBytes) / (1024 * 1024 * 1024)

            let info: WalkmanDeviceInfo
            if let xml = intXml ?? pairedSd.flatMap({ readXml(from: $0.mountPoint) }) {
                info = parseCapabilityXml(xml: xml, internalCapacityGb: capacityGb, hasCfw: hasCfw)
            } else {
                info = detectFromFilesystemHeuristics(drive: intDrive, drives: pairedDrives, capacityGb: capacityGb, hasCfw: hasCfw)
            }

            cacheLock.lock()
            lastKnownInternalDevice = info
            let cleanKey = info.modelRaw.uppercased().replacingOccurrences(of: "-", with: "")
            lastKnownDeviceByModelRaw[cleanKey] = info
            cacheLock.unlock()

            devices.append(WalkmanDevice(deviceInfo: info, drives: pairedDrives))
        }

        // Any leftover MicroSD cards (e.g. internal drive was ejected or plugged into a Mac USB card reader directly)
        for sdDrive in microsdDrives {
            let sdXml = readXml(from: sdDrive.mountPoint)
            let hasCfw = sdDrive.hasCfw
            let sdModelRaw = sdXml.flatMap { Self.extractXmlTag(tag: "model", from: $0) }
            let cleanSdKey = sdModelRaw?.uppercased().replacingOccurrences(of: "-", with: "")

            cacheLock.lock()
            let cached = (cleanSdKey != nil ? lastKnownDeviceByModelRaw[cleanSdKey!] : nil) ?? lastKnownInternalDevice
            cacheLock.unlock()

            let info: WalkmanDeviceInfo
            if let cached = cached, (sdModelRaw == nil || cached.modelRaw.localizedCaseInsensitiveCompare(sdModelRaw!) == .orderedSame) {
                // Internal storage was previously detected in this session; preserve the authentic identified model!
                info = cached
            } else if let xml = sdXml {
                // NOTE: sdDrive.totalBytes is the MICROSD capacity, NOT internal capacity!
                // Pass 0.0 for internal capacity so resolveSpecificModel does NOT guess based on SD card size!
                info = parseCapabilityXml(xml: xml, internalCapacityGb: 0.0, hasCfw: hasCfw)
            } else {
                info = detectFromFilesystemHeuristics(drive: sdDrive, drives: [sdDrive], capacityGb: 0.0, hasCfw: hasCfw)
            }

            devices.append(WalkmanDevice(deviceInfo: info, drives: [sdDrive]))
        }

        return devices
    }
    
    public static func isAndroidModel(modelRaw: String) -> Bool {
        let clean = modelRaw.uppercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let androidTokens = ["A100", "A105", "A106", "A107", "A300", "A306", "A307", "ZX500", "ZX505", "ZX507", "ZX700", "ZX706", "ZX707", "WM1AM2", "WM1ZM2", "ANDROID"]
        return androidTokens.contains(where: { clean.contains($0) })
    }

    private func parseCapabilityXml(xml: String, internalCapacityGb: Double, hasCfw: Bool) -> WalkmanDeviceInfo {
        let modelRaw = Self.extractXmlTag(tag: "model", from: xml) ?? "NW-A50Series"
        let marketingName = Self.extractXmlTag(tag: "marketingname", from: xml) ?? "WALKMAN \(modelRaw)"
        let vendor = Self.extractXmlTag(tag: "vendor", from: xml) ?? "Sony Corporation"
        let firmwareVersion = Self.extractXmlTag(tag: "firmwareversion", from: xml) ?? "1.02"
        let width = Self.extractXmlTag(tag: "width", from: xml) ?? "800"
        let height = Self.extractXmlTag(tag: "height", from: xml) ?? "480"
        
        let isAndroid = Self.isAndroidModel(modelRaw: modelRaw)
        let resolution = isAndroid && width == "800" ? "1280x720" : "\(width)x\(height)"
        let fw = isAndroid && firmwareVersion == "1.02" ? "Android Walkman OS" : firmwareVersion
        
        // Extract supported audio formats
        var formats: [String] = []
        let formatRegex = try? NSRegularExpression(pattern: #"<format\s+id="([^"]+)""#, options: [])
        if let matches = formatRegex?.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)) {
            for m in matches {
                if let r = Range(m.range(at: 1), in: xml) {
                    let fmt = String(xml[r])
                    if !formats.contains(fmt) {
                        formats.append(fmt)
                    }
                }
            }
        }
        if formats.isEmpty {
            formats = isAndroid ? ["FLAC", "MP3", "WAV", "AIFF", "ALAC", "DSD", "APE", "OGG", "OPUS"] : ["FLAC", "MP3", "WAV", "AIFF", "ALAC", "DSD", "APE"]
        } else if isAndroid {
            if !formats.contains("OGG") { formats.append("OGG") }
            if !formats.contains("OPUS") { formats.append("OPUS") }
        }
        
        // Resolve Specific Model Variant from internal capacity
        let (seriesName, specificModel, displayName) = resolveSpecificModel(modelRaw: modelRaw, capacityGb: internalCapacityGb, hasCfw: hasCfw)
        
        return WalkmanDeviceInfo(
            modelRaw: modelRaw,
            marketingName: marketingName,
            displayName: displayName,
            seriesName: seriesName,
            specificModel: specificModel,
            vendor: vendor,
            firmwareVersion: fw,
            isNonAndroid: !isAndroid,
            hasCfw: hasCfw,
            displayResolution: resolution,
            internalCapacityGb: internalCapacityGb,
            supportedAudioFormats: formats
        )
    }
    
    private func resolveSpecificModel(modelRaw: String, capacityGb: Double, hasCfw: Bool) -> (series: String, specific: String, display: String) {
        let upper = modelRaw.uppercased()
        
        if upper.contains("A300") || upper.contains("A306") || upper.contains("A307") {
            let specific: String
            if capacityGb > 0 && capacityGb < 45 {
                specific = "NW-A306"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A300")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                specific = "NW-A307"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A300")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A300") ?? "NW-A306"
            }
            return ("NW-A300 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("A100") || upper.contains("A105") || upper.contains("A106") || upper.contains("A107") {
            let specific: String
            if capacityGb > 0 && capacityGb < 25 {
                specific = "NW-A105"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A100")
            } else if capacityGb >= 25 && capacityGb < 45 {
                specific = "NW-A106"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A100")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                specific = "NW-A107"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A100")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A100") ?? "NW-A105"
            }
            return ("NW-A100 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("ZX700") || upper.contains("ZX706") || upper.contains("ZX707") {
            let specific: String
            if capacityGb > 0 && capacityGb < 45 {
                specific = "NW-ZX706"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX700")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                specific = "NW-ZX707"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX700")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_ZX700") ?? "NW-ZX707"
            }
            return ("NW-ZX700 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("ZX500") || upper.contains("ZX505") || upper.contains("ZX507") {
            let specific: String
            if capacityGb > 0 && capacityGb < 25 {
                specific = "NW-ZX505"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX500")
            } else if capacityGb >= 25 && capacityGb <= 75 {
                specific = "NW-ZX507"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX500")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_ZX500") ?? "NW-ZX507"
            }
            return ("NW-ZX500 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("WM1ZM2") {
            return ("NW-WM1 Series M2", "NW-WM1ZM2", "Sony Walkman NW-WM1ZM2")
        } else if upper.contains("WM1AM2") || upper.contains("WM1M2") {
            let specific = capacityGb >= 200 ? "NW-WM1ZM2" : "NW-WM1AM2"
            return ("NW-WM1 Series M2", specific, "Sony Walkman \(specific)")
        } else if upper.contains("ANDROID") {
            let specific: String
            let series: String
            if capacityGb >= 200 {
                series = "NW-WM1 Series M2"
                specific = "NW-WM1ZM2"
            } else if capacityGb >= 100 {
                series = "NW-WM1 Series M2"
                specific = "NW-WM1AM2"
            } else if capacityGb >= 50 {
                series = "NW-ZX700 Series"
                specific = "NW-ZX707"
            } else {
                series = "NW-A300 Series"
                specific = "NW-A306"
            }
            return (series, specific, "Sony Walkman \(specific)")
        } else if upper.contains("A50") {
            let specific: String
            if capacityGb > 0 && capacityGb < 20 {
                // 16GB internal model
                specific = "NW-A55 / NW-A55L"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A50")
            } else if capacityGb >= 20 && capacityGb < 45 {
                // 32GB internal model
                specific = "NW-A56"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A50")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                // 64GB internal model
                specific = "NW-A57"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A50")
            } else {
                // Unknown/unmounted internal drive or MicroSD capacity (>75GB): use cached or standard 16GB model
                let cached = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A50")
                specific = cached ?? "NW-A55 / NW-A55L"
            }
            let cfwTag = hasCfw ? " (Walkman One CFW)" : ""
            return ("NW-A50 Series", specific, "Sony Walkman \(specific)\(cfwTag)")
        } else if upper.contains("A40") {
            let specific: String
            if capacityGb > 0 && capacityGb < 20 {
                specific = "NW-A45"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A40")
            } else if capacityGb >= 20 && capacityGb < 45 {
                specific = "NW-A46"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A40")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                specific = "NW-A47"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A40")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A40") ?? "NW-A45"
            }
            return ("NW-A40 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("A30") {
            let specific: String
            if capacityGb > 0 && capacityGb < 20 {
                specific = "NW-A35"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A30")
            } else if capacityGb >= 20 && capacityGb < 45 {
                specific = "NW-A36"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A30")
            } else if capacityGb >= 45 && capacityGb <= 75 {
                specific = "NW-A37"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A30")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A30") ?? "NW-A35"
            }
            return ("NW-A30 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("ZX300") {
            let specific: String
            if capacityGb > 0 && capacityGb < 25 {
                specific = "NW-ZX300A"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX300")
            } else if capacityGb >= 25 && capacityGb <= 75 {
                specific = "NW-ZX300"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_ZX300")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_ZX300") ?? "NW-ZX300"
            }
            return ("NW-ZX300 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("WM1") {
            let specific: String
            if capacityGb > 0 && capacityGb < 180 {
                specific = "NW-WM1A"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_WM1")
            } else if capacityGb >= 180 && capacityGb <= 300 {
                specific = "NW-WM1Z"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_WM1")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_WM1") ?? "NW-WM1A"
            }
            return ("NW-WM1 Signature Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("ZX100") {
            return ("NW-ZX100 Series", "NW-ZX100", "Sony Walkman NW-ZX100")
        } else if upper.contains("A20") {
            let specific: String
            if capacityGb > 0 && capacityGb < 25 {
                specific = "NW-A25"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A20")
            } else if capacityGb >= 25 && capacityGb <= 75 {
                specific = "NW-A27"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A20")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A20") ?? "NW-A25"
            }
            return ("NW-A20 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("A10") {
            let specific: String
            if capacityGb > 0 && capacityGb < 25 {
                specific = "NW-A15"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A10")
            } else if capacityGb >= 25 && capacityGb <= 75 {
                specific = "NW-A17"
                UserDefaults.standard.set(specific, forKey: "last_known_walkman_specific_A10")
            } else {
                specific = UserDefaults.standard.string(forKey: "last_known_walkman_specific_A10") ?? "NW-A15"
            }
            return ("NW-A10 Series", specific, "Sony Walkman \(specific)")
        } else if upper.contains("WS620") {
            return ("NW-WS620 Series", "NW-WS623", "Sony Walkman NW-WS623")
        } else if upper.contains("WS410") {
            return ("NW-WS410 Series", "NW-WS413", "Sony Walkman NW-WS413")
        } else if upper.contains("E390") {
            return ("NW-E390 Series", "NW-E394", "Sony Walkman NW-E394")
        } else if upper.contains("B180") || upper.contains("B183") {
            return ("NW-B180 Series", "NW-B183F", "Sony Walkman NW-B183F")
        } else {
            return (modelRaw, modelRaw, "Sony Walkman \(modelRaw)")
        }
    }
    
    private func detectFromFilesystemHeuristics(drive: WalkmanDrive, drives: [WalkmanDrive], capacityGb: Double, hasCfw: Bool) -> WalkmanDeviceInfo {
        let name = drive.name.uppercased()
        let mountUrl = URL(fileURLWithPath: drive.mountPoint)
        
        let hasSonyPkg = FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("Android/data/com.sony.walkman").path)
            || FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("Android/data/com.sony.snei.walkman").path)
            || FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("Android/media/com.sony.walkman").path)
            || FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("Android/data/com.sony.walkman.soundsettings").path)
        
        let hasSonyCardInd = FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("Sony_Card.IND").path)
            || FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("SONY_CARD.IND").path)
        let hasDevIcon = FileManager.default.fileExists(atPath: mountUrl.appendingPathComponent("DevIcon.fil").path)
        
        let connectedUsb = WalkmanUSBDetector.shared.connectedDevices.first(where: { $0.isAndroid })
        let connectedAnySonyUsb = WalkmanUSBDetector.shared.connectedDevices.first

        let seriesRaw: String
        if let usb = connectedUsb ?? connectedAnySonyUsb {
            seriesRaw = usb.modelName
        } else if name.contains("WM1ZM2") {
            seriesRaw = "NW-WM1ZM2"
        } else if name.contains("WM1AM2") {
            seriesRaw = "NW-WM1AM2"
        } else if name.contains("ZX700") || name.contains("ZX707") {
            seriesRaw = "NW-ZX700Series"
        } else if name.contains("ZX500") || name.contains("ZX507") {
            seriesRaw = "NW-ZX500Series"
        } else if name.contains("A300") || name.contains("A306") || name.contains("A307") {
            seriesRaw = "NW-A300Series"
        } else if name.contains("A100") || name.contains("A105") || name.contains("A106") {
            seriesRaw = "NW-A100Series"
        } else if hasSonyPkg {
            if capacityGb >= 200 {
                seriesRaw = "NW-WM1ZM2"
            } else if capacityGb >= 100 {
                seriesRaw = "NW-WM1AM2"
            } else if capacityGb >= 50 {
                seriesRaw = "NW-ZX700Series"
            } else {
                seriesRaw = "NW-A300Series"
            }
        } else if name.contains("ZX300") {
            seriesRaw = "NW-ZX300Series"
        } else if name.contains("WM1") {
            seriesRaw = "NW-WM1Series"
        } else if name.contains("A50") || name.contains("A55") {
            seriesRaw = "NW-A50Series"
        } else if name.contains("A40") || name.contains("A45") {
            seriesRaw = "NW-A40Series"
        } else if name.contains("A30") || name.contains("A35") {
            seriesRaw = "NW-A30Series"
        } else if name.contains("ZX100") {
            seriesRaw = "NW-ZX100"
        } else if hasSonyCardInd || hasDevIcon {
            seriesRaw = "NW-A50Series"
        } else {
            seriesRaw = "Generic"
        }
        
        let isAndroid = Self.isAndroidModel(modelRaw: seriesRaw)
        
        if seriesRaw != "Generic" {
            let (seriesName, specificModel, displayName) = resolveSpecificModel(modelRaw: seriesRaw, capacityGb: capacityGb, hasCfw: hasCfw)
            return WalkmanDeviceInfo(
                modelRaw: seriesRaw,
                marketingName: displayName,
                displayName: displayName,
                seriesName: seriesName,
                specificModel: specificModel,
                vendor: "Sony Corporation",
                firmwareVersion: isAndroid ? "Android Walkman OS" : "Sony OS DAP",
                isNonAndroid: !isAndroid,
                hasCfw: hasCfw,
                displayResolution: isAndroid ? "1280x720" : "800x480",
                internalCapacityGb: capacityGb,
                supportedAudioFormats: isAndroid ? ["FLAC", "MP3", "WAV", "AIFF", "ALAC", "DSD", "APE", "OGG", "OPUS"] : ["FLAC", "MP3", "WAV", "AIFF", "ALAC", "DSD", "APE"]
            )
        }
        
        // Generic fallback when specific series is not identified
        let cfwTag = hasCfw ? " (Custom Firmware)" : ""
        return WalkmanDeviceInfo(
            modelRaw: "Sony Walkman DAP",
            marketingName: "Sony Walkman DAP",
            displayName: "Sony Walkman\(cfwTag)",
            seriesName: "Walkman DAP",
            specificModel: "Walkman",
            vendor: "Sony Corporation",
            firmwareVersion: "Sony OS DAP",
            isNonAndroid: true,
            hasCfw: hasCfw,
            displayResolution: "Standard RGB",
            internalCapacityGb: capacityGb,
            supportedAudioFormats: ["FLAC", "MP3", "WAV", "AIFF", "ALAC", "DSD", "APE"]
        )
    }
    
    public static func extractXmlTag(tag: String, from xml: String) -> String? {
        let pattern = "(?i)<\(tag)(?:\\s+[^>]*)?>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(xml.startIndex..., in: xml)
        if let match = regex.firstMatch(in: xml, options: [], range: range),
           let r = Range(match.range(at: 1), in: xml) {
            return String(xml[r]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }
}

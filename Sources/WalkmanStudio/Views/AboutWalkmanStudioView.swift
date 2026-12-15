import SwiftUI
import AppKit

// MARK: - About Tabs
public enum AboutTab: Int, CaseIterable, Identifiable {
    case developerSupport = 0
    case hardware = 1
    case supportedDAPs = 2
    case updates = 3

    public var id: Int { rawValue }

    var title: String {
        switch self {
        case .developerSupport: return "Developer & Support"
        case .hardware: return "Hardware"
        case .supportedDAPs: return "Supported DAPs"
        case .updates: return "Updates"
        }
    }

    var icon: String {
        switch self {
        case .developerSupport: return "person.crop.circle"
        case .hardware: return "cpu"
        case .supportedDAPs: return "music.note.list"
        case .updates: return "arrow.down.circle"
        }
    }
}

public struct AboutWalkmanStudioView: View {
    let currentDeviceInfo: WalkmanDeviceInfo?
    let initialTab: AboutTab
    let onDismiss: () -> Void
    
    @State private var selectedTab: AboutTab
    @State private var showActiveTransferConfirm: Bool = false
    @State private var enlargedDAPModel: SupportedWalkmanModel? = nil
    @ObservedObject private var updateService = AppUpdateService.shared
    @ObservedObject private var transferService = TransferQueueService.shared
    
    public init(
        currentDeviceInfo: WalkmanDeviceInfo?,
        initialTab: AboutTab = .developerSupport,
        onDismiss: @escaping () -> Void
    ) {
        self.currentDeviceInfo = currentDeviceInfo
        self.initialTab = initialTab
        self.onDismiss = onDismiss
        self._selectedTab = State(initialValue: initialTab)
    }
    
    private var appIcon: NSImage? {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOfFile: iconURL.path) ?? NSImage(contentsOf: iconURL) {
            return img
        }
        if let localIcon = NSImage(contentsOfFile: "assets/icon.png") {
            return localIcon
        }
        if let localIcns = NSImage(contentsOfFile: "assets/AppIcon.icns") {
            return localIcns
        }
        return NSImage(named: NSImage.applicationIconName)
    }

    private var developerAvatarImage: NSImage? {
        if let bundleURL = Bundle.main.url(forResource: "developer_avatar", withExtension: "jpg"),
           let img = NSImage(contentsOfFile: bundleURL.path) ?? NSImage(contentsOf: bundleURL) {
            return img
        }
        return NSImage(contentsOfFile: "assets/developer_avatar.jpg")
    }

    private var developerAvatarView: some View {
        AsyncImage(url: URL(string: "https://github.com/Jhay-EL.png?size=256")) { phase in
            if case .success(let image) = phase {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if let fallback = developerAvatarImage {
                Image(nsImage: fallback)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 50 / 255, green: 56 / 255, blue: 72 / 255),
                            Color(red: 26 / 255, green: 28 / 255, blue: 38 / 255)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(WalkmanTheme.silverLight)
                }
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(Circle())
        .overlay(
            Circle()
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }
    
    private func openURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Dismiss button on top right
            HStack {
                Spacer()
                SheetCloseButton(action: onDismiss)
            }
            .padding(.top, 16)
            .padding(.horizontal, 20)
            
            // Hero App Header (Apple macOS 27 Liquid Glass Style)
            VStack(spacing: 8) {
                if let icon = appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 92, height: 92)
                        .shadow(color: Color.black.opacity(0.40), radius: 12, x: 0, y: 6)
                } else {
                    Text("W.")
                        .font(.system(size: 48, weight: .black, design: .rounded))
                        .foregroundStyle(WalkmanTheme.hiResGold)
                        .shadow(color: WalkmanTheme.hiResGold.opacity(0.35), radius: 10)
                }
                
                Text("Walkman Studio")
                    .font(WalkmanFont.title1)
                    .foregroundStyle(.primary)
                
                Text("Version \(updateService.currentVersionString) • \(updateService.runningBuildArchitecture.displayName)")
                    .font(WalkmanFont.calloutMedium)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, -18)
            .padding(.bottom, 16)
            
            // Liquid Glass Segmented Pill Bar
            AboutSegmentedBar(
                selectedTab: $selectedTab,
                hasAvailableUpdate: updateService.hasAvailableUpdate
            )
            .padding(.bottom, 16)
            
            // Tab Content
            Group {
                switch selectedTab {
                case .developerSupport:
                    developerTabView
                case .hardware:
                    hardwareTabView
                case .supportedDAPs:
                    supportedModelsTabView
                case .updates:
                    updatesTabView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        // Studio Window Dimensions (Optimized macOS Modal Layout)
        .frame(width: 780, height: 650)
        .background(SheetCenteringHelper())
        .onAppear {
            selectedTab = initialTab
        }
        .onChange(of: selectedTab) { _, _ in
            enlargedDAPModel = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .checkForUpdates)) { _ in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                enlargedDAPModel = nil
                selectedTab = .updates
            }
        }
        .overlay {
            if let model = enlargedDAPModel {
                enlargedDAPPreviewOverlay(for: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    .zIndex(50)
            }
        }
        .background(
            ZStack {
                WalkmanTheme.card.opacity(0.88)
                    .background(.ultraThinMaterial)
                
                // Top specular sheen (Apple Liquid Glass refraction)
                VStack(spacing: 0) {
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.20), location: 0.0),
                            .init(color: .white.opacity(0.04), location: 0.5),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 7)
                    Spacer(minLength: 0)
                }
            }
            .ignoresSafeArea()
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.18), location: 0.0),
                            .init(color: .white.opacity(0.08), location: 0.5),
                            .init(color: .white.opacity(0.05), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 24, x: 0, y: 10)
    }
    
    // MARK: - Tab 0: Hardware View
    private var hardwareTabView: some View {
        VStack(spacing: 14) {
            if let dev = currentDeviceInfo {
                HStack(spacing: 14) {
                    WalkmanDeviceIconView(size: 48, deviceInfo: dev)
                    
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(dev.displayName)
                                .font(WalkmanFont.title3)
                                .foregroundStyle(.primary)
                            
                            HStack(spacing: 5) {
                                Circle().fill(Color.green).frame(width: 5.5, height: 5.5)
                                Text("Verified")
                                    .font(WalkmanFont.badge.weight(.bold))
                                    .foregroundStyle(Color.green)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.12))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.green.opacity(0.25), lineWidth: 0.8)
                            )
                        }
                        
                        Text("Connected via USB Mass Storage • S-Master HX DAC")
                            .font(WalkmanFont.subheadlineMedium)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                }
                .padding(14)
                .background(Color.white.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.85)
                )
                
                // Specifications Grid
                VStack(spacing: 1) {
                    SpecRow(label: "Hardware Model", value: dev.modelRaw)
                    SpecRow(label: "Firmware Version", value: "v\(dev.firmwareVersion)")
                    SpecRow(label: "Screen Engine", value: "\(dev.displayResolution) (Baseline RGB)")
                    SpecRow(label: "Internal Flash", value: String(format: "%.1f GB", dev.internalCapacityGb))
                    SpecRow(label: "Audio Pipeline", value: "S-Master HX, DSEE HX, Vinyl")
                    SpecRow(label: "Tag Standard", value: "Strict ID3v2.3 (UTF-16) & Vorbis")
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.85)
                )
            } else {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "cable.connector.horizontal")
                        .font(.system(size: 34))
                        .foregroundStyle(WalkmanTheme.silverMuted)
                    
                    Text("No Walkman Connected")
                        .font(WalkmanFont.headline)
                        .foregroundStyle(.primary)
                    
                    Text("Connect your Sony Walkman via USB in Mass Storage mode to inspect hardware specifications.")
                        .font(WalkmanFont.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.025))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.85)
                )
            }
        }
    }
    
    // MARK: - Tab 1: Supported Models View
    private var supportedModelsTabView: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(WalkmanDeviceDetector.supportedSeriesCategories, id: \.category) { cat in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(cat.category.uppercased())
                            .font(WalkmanFont.sectionHeader)
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 4)
                        
                        VStack(spacing: 1) {
                            ForEach(cat.models) { m in
                                HStack(spacing: 12) {
                                    SupportedDAPIconButton(modelCode: m.modelCode) {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                            enlargedDAPModel = m
                                        }
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.modelCode)
                                            .font(WalkmanFont.bodyMedium)
                                            .foregroundStyle(.primary)
                                        Text(m.description)
                                            .font(WalkmanFont.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    
                                    Spacer()
                                    
                                    Text(m.storageOptions)
                                        .font(WalkmanFont.monoSmall)
                                        .foregroundStyle(WalkmanTheme.silverMuted)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.03))
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.85)
                        )
                    }
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.green)
                    Text("Fully supports both classic Sony OS (Linux DAP) and modern Android-based Walkmans (NW-A100, NW-A300, NW-ZX500, NW-ZX700, NW-WM1M2).")
                        .font(WalkmanFont.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.025))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.85)
                )
            }
            .padding(.vertical, 4)
        }
    }
    
    private func enlargedDAPPreviewOverlay(for model: SupportedWalkmanModel) -> some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        enlargedDAPModel = nil
                    }
                }

            VStack(spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.series.uppercased())
                            .font(WalkmanFont.sectionHeader)
                            .foregroundStyle(WalkmanTheme.hiResGold)
                        Text(model.modelCode)
                            .font(WalkmanFont.title3)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }

                    Spacer()

                    SheetCloseButton {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            enlargedDAPModel = nil
                        }
                    }
                    .keyboardShortcut(.escape, modifiers: [])
                }

                ZStack {
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.11),
                            Color.white.opacity(0.03),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 16,
                        endRadius: 155
                    )
                    .frame(width: 310, height: 310)

                    WalkmanDeviceIconView(
                        size: 280,
                        modelName: model.modelCode,
                        hasBackground: false
                    )
                    .shadow(color: Color.black.opacity(0.55), radius: 22, x: 0, y: 12)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .background(Color.white.opacity(0.025))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.85)
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(model.description)
                        .font(WalkmanFont.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        statusPill(model.releaseYear, color: WalkmanTheme.silverLight)
                        statusPill(model.osType, color: WalkmanTheme.hiResGold)
                        Spacer()
                        Text(model.storageOptions)
                            .font(WalkmanFont.monoSmall)
                            .foregroundStyle(WalkmanTheme.silverMuted)
                    }
                }
            }
            .padding(20)
            .frame(width: 460)
            .background(
                ZStack {
                    WalkmanTheme.card.opacity(0.95)
                        .background(.ultraThinMaterial)
                    VStack(spacing: 0) {
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.18), location: 0.0),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 6)
                        Spacer(minLength: 0)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.9)
            )
            .shadow(color: Color.black.opacity(0.60), radius: 30, x: 0, y: 14)
        }
    }

    // MARK: - Tab 2: Developer & Support View
    private var developerTabView: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 12) {
                // Developer Profile Hero Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 14) {
                        developerAvatarView
                        
                        VStack(alignment: .leading, spacing: 3) {
                            Text("John Lloyd Malabanan")
                                .font(WalkmanFont.title2)
                                .foregroundStyle(.primary)
                            
                            Text("GitHub: @Jhay-EL • UX/UI Designer & Software Developer")
                                .font(WalkmanFont.subheadlineMedium)
                                .foregroundStyle(.secondary)
                        }
                        
                        Spacer()
                    }
                    
                    Text("Walkman Studio was designed and engineered from the ground up to solve the challenges of using modern macOS with Sony Walkman digital audio players. It automates strict ID3v2.3 & FLAC tagging, Baseline RGB JPEG cover art conversion, Sony 12 Tone / SenseMe acoustic analysis, synchronized .LRC lyrics, batch metadata editing, dual-partition storage routing, and AppleDouble ghost file cleanup.")
                        .font(WalkmanFont.callout)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                }
                .padding(14)
                .background(Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.85)
                )
                
                // Links Grid
                HStack(spacing: 12) {
                    // GitHub Profile Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(WalkmanTheme.silverLight)
                            
                            Text("GitHub Profile")
                                .font(WalkmanFont.headline)
                                .foregroundStyle(.primary)
                            
                            Spacer()
                            
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        
                        Text("Follow @Jhay-EL on GitHub to view open-source projects, releases, and development activity.")
                            .font(WalkmanFont.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        
                        Spacer(minLength: 4)
                        
                        TactileLinkButton(
                            title: "github.com/Jhay-EL",
                            icon: "arrow.up.forward",
                            url: "https://github.com/Jhay-EL"
                        )
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.85)
                    )
                    
                    // Walkman Studio Repo Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(WalkmanTheme.silverLight)
                            
                            Text("Project Repository")
                                .font(WalkmanFont.headline)
                                .foregroundStyle(.primary)
                            
                            Spacer()
                            
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        
                        Text("Star Walkman Studio on GitHub, report issues, contribute features, and read source documentation.")
                            .font(WalkmanFont.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        
                        Spacer(minLength: 4)
                        
                        TactileLinkButton(
                            title: "Jhay-EL/Walkman-Studio",
                            icon: "arrow.up.forward",
                            url: "https://github.com/Jhay-EL/Walkman-Studio"
                        )
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.85)
                    )
                }
                
                // Buy Me a Coffee Support Banner
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255).opacity(0.18))
                            .frame(width: 44, height: 44)
                        
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255))
                    }
                    
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Text("Support Walkman Studio Development")
                                .font(WalkmanFont.bodyBold)
                                .foregroundStyle(.primary)
                            
                            Text("Buy Me a Coffee")
                                .font(WalkmanFont.badge)
                                .foregroundStyle(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255).opacity(0.15))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255).opacity(0.30), lineWidth: 0.8)
                                )
                        }
                        
                        Text("If Walkman Studio enhances your music listening experience, consider buying a coffee to support maintenance and hardware testing.")
                            .font(WalkmanFont.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    
                    Spacer()
                    
                    TactileLinkButton(
                        title: "Support",
                        icon: "cup.and.saucer.fill",
                        url: "https://www.buymeacoffee.com/jhayel",
                        isAccent: true
                    )
                }
                .padding(12)
                .background(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255).opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255).opacity(0.22), lineWidth: 0.85)
                )
                
                // Contact & Licensing Footer Info
                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Image(systemName: "envelope.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Text("Contact:")
                            .font(WalkmanFont.subheadline)
                            .foregroundStyle(.secondary)
                        Button(action: {
                            openURL("mailto:jl.temporary@outlook.it")
                        }) {
                            Text("jl.temporary@outlook.it")
                                .font(WalkmanFont.monoSmall)
                                .foregroundStyle(WalkmanTheme.silverLight)
                                .underline()
                        }
                        .buttonStyle(.plain)
                        .onHover { h in
                            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                        }
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 6) {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Text("License: MIT (Free & Open Source)")
                            .font(WalkmanFont.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
        }
        .padding(.vertical, 2)
    }
    }

    // MARK: - Tab 4: Updates View
    private var hasActiveTransfers: Bool {
        transferService.queue.contains { $0.status == .optimizing || $0.status == .converting }
    }

    private var updatesTabView: some View {
        let target = updateService.installTarget

        return ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 12) {
                // Status & Primary Action Hero Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        updateStatusIconView

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(updateHeadlineTitle)
                                    .font(WalkmanFont.title3)
                                    .foregroundStyle(.primary)

                                updateStatusBadge
                            }

                            Text("Installed: v\(updateService.currentVersionString) • \(updateService.runningBuildArchitecture.shortLabel) • Target: \(target.destinationAppURL.path)")
                                .font(WalkmanFont.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            if let lastChecked = updateService.lastCheckedAt {
                                Text("Last checked \(lastChecked.formatted(date: .abbreviated, time: .shortened))")
                                    .font(WalkmanFont.monoSmall)
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        Spacer(minLength: 8)

                        updatePrimaryActionControl
                    }

                    // Active download / verification / ready bar
                    switch updateService.state {
                    case .downloading(let rel, let progress, let written, let total):
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: max(0.0, min(1.0, progress)))
                                .progressViewStyle(.linear)
                                .tint(WalkmanTheme.hiResGold)

                            HStack {
                                Text(rel.preferredAsset?.name ?? "Downloading archive...")
                                    .font(WalkmanFont.monoSmall)
                                    .foregroundStyle(WalkmanTheme.silverMuted)
                                    .lineLimit(1)

                                Spacer()

                                Text("\(formatBytes(written)) of \(formatBytes(max(total, written))) (\(Int((progress * 100).rounded()))%)")
                                    .font(WalkmanFont.monoSmall)
                                    .foregroundStyle(WalkmanTheme.silverLight)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    case .verifying(let rel, let stage):
                        HStack(spacing: 10) {
                            ProgressView()
                                .scaleEffect(0.65)
                                .frame(width: 16, height: 16)
                            Text(stage)
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(WalkmanTheme.silverLight)
                            Spacer()
                            Text(rel.tagName)
                                .font(WalkmanFont.monoSmall)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    case .readyToInstall(_, _, let checksumVerified):
                        HStack(spacing: 8) {
                            Image(systemName: checksumVerified ? "checkmark.shield.fill" : "checkmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(checksumVerified ? Color.green : WalkmanTheme.silverLight)
                            Text(checksumVerified
                                 ? "Archive verified via SHA-256 checksum & code signature. Click Install & Relaunch to update cleanly."
                                 : "Archive extracted & code-signature verified. Click Install & Relaunch to update.")
                                .font(WalkmanFont.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.green.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.green.opacity(0.22), lineWidth: 0.8)
                        )

                    case .installing:
                        HStack(spacing: 10) {
                            ProgressView()
                                .scaleEffect(0.65)
                                .frame(width: 16, height: 16)
                            Text("Closing Walkman Studio, replacing app bundle, and relaunching...")
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(WalkmanTheme.silverLight)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    case .failed(let message, _, _):
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.orange)
                                .padding(.top, 1)
                            Text(message)
                                .font(WalkmanFont.subheadline)
                                .foregroundStyle(Color.orange.opacity(0.95))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 0.8)
                        )

                    default:
                        EmptyView()
                    }

                    // Contextual Notices (Dev binary, Translocation, Read-only volume, Active Transfers)
                    if !target.isBundledApp {
                        updateNoticeRow(
                            icon: "hammer.fill",
                            color: WalkmanTheme.silverLight,
                            text: "Running unbundled build: release updates install cleanly into /Applications/Walkman Studio.app."
                        )
                    } else if target.isSourceOnReadOnlyVolume || target.isAppTranslocated {
                        updateNoticeRow(
                            icon: "externaldrive.badge.checkmark",
                            color: WalkmanTheme.silverLight,
                            text: "Running from a read-only or translocated volume: update will install to /Applications/Walkman Studio.app."
                        )
                    }

                    if hasActiveTransfers {
                        updateNoticeRow(
                            icon: "arrow.up.arrow.down.circle.fill",
                            color: Color.orange,
                            text: "A Transfer & Convert job is currently in progress. Wait for transfers to finish before relaunching."
                        )
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.85)
                )

                // Automatic Checks & Quick Links Bar
                HStack(spacing: 12) {
                    Toggle(isOn: $updateService.autoCheckOnLaunch) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Check for updates automatically")
                                .font(WalkmanFont.bodyBold)
                                .foregroundStyle(.primary)
                            Text("Checks GitHub Releases (Jhay-EL/Walkman-Studio) in the background on startup.")
                                .font(WalkmanFont.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    Spacer(minLength: 8)

                    TactileLinkButton(
                        title: "GitHub Releases",
                        icon: "arrow.up.forward",
                        url: updateService.availableRelease?.htmlURL.absoluteString ?? AppUpdateService.releasesPageURL.absoluteString
                    )

                    TactileLinkButton(
                        title: "Mirror",
                        icon: "externaldrive.fill",
                        url: AppUpdateService.googleDriveMirrorURL.absoluteString
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.85)
                )

                // Release Notes Panel
                if let release = updateService.availableRelease {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(release.title)
                                .font(WalkmanFont.headline)
                                .foregroundStyle(.primary)

                            Spacer()

                            if let published = release.publishedAt {
                                Text(published.formatted(date: .abbreviated, time: .omitted))
                                    .font(WalkmanFont.monoSmall)
                                    .foregroundStyle(.secondary)
                            }

                            if let asset = release.preferredAsset {
                                Text("• \(asset.flavorLabel) (\(formatBytes(asset.sizeBytes)))")
                                    .font(WalkmanFont.monoSmall)
                                    .foregroundStyle(WalkmanTheme.silverMuted)
                            }
                        }

                        Divider()
                            .overlay(Color.white.opacity(0.07))

                        ReleaseNotesFormattedView(markdown: release.releaseNotes)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.85)
                    )
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(WalkmanTheme.silverLight)
                            Text("Direct GitHub Release Installer")
                                .font(WalkmanFont.headline)
                                .foregroundStyle(.primary)
                        }
                        Text("Updates are fetched directly from github.com/Jhay-EL/Walkman-Studio, verified against SHA256SUMS.txt, checked for code-signature integrity, and applied automatically without manual DMG mounting.")
                            .font(WalkmanFont.callout)
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.025))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.85)
                    )
                }
            }
            .padding(.vertical, 2)
        }
        .alert("Transfer in Progress", isPresented: $showActiveTransferConfirm) {
            Button("Wait for Transfers", role: .cancel) {}
            Button("Quit, Update & Relaunch", role: .destructive) {
                updateService.installAndRelaunch()
            }
        } message: {
            Text("Walkman Studio is currently writing or converting files for your Walkman. Installing now will terminate those tasks before relaunching.")
        }
    }

    private func updateNoticeRow(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(WalkmanFont.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.025))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private var updateStatusIconView: some View {
        let iconSpec: (symbol: String, color: Color, isLoading: Bool) = {
            switch updateService.state {
            case .checking:
                return ("arrow.triangle.2.circlepath", WalkmanTheme.silverLight, true)
            case .upToDate:
                return ("checkmark.seal.fill", Color.green, false)
            case .available:
                return ("arrow.down.circle.fill", WalkmanTheme.hiResGold, false)
            case .downloading, .verifying, .installing:
                return ("arrow.down.circle.fill", WalkmanTheme.silverLight, true)
            case .readyToInstall:
                return ("checkmark.circle.fill", Color.green, false)
            case .failed:
                return ("exclamationmark.triangle.fill", Color.orange, false)
            case .idle:
                return ("arrow.triangle.2.circlepath", WalkmanTheme.silverLight, false)
            }
        }()

        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(iconSpec.color.opacity(0.14))
                .frame(width: 44, height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(iconSpec.color.opacity(0.28), lineWidth: 0.85)
                )

            if iconSpec.isLoading {
                ProgressView()
                    .scaleEffect(0.75)
            } else {
                Image(systemName: iconSpec.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(iconSpec.color)
            }
        }
    }

    private var updateHeadlineTitle: String {
        switch updateService.state {
        case .idle: return "Software Updates"
        case .checking: return "Checking GitHub Releases..."
        case .upToDate: return "Walkman Studio is Up to Date"
        case .available(let rel): return "Walkman Studio \(rel.tagName) Available"
        case .downloading(let rel, _, _, _): return "Downloading \(rel.tagName)..."
        case .verifying(let rel, _): return "Preparing \(rel.tagName)..."
        case .readyToInstall(let rel, _, _): return "\(rel.tagName) Ready to Install"
        case .installing(let rel): return "Installing \(rel.tagName)..."
        case .failed(_, let stage, _):
            switch stage {
            case .check: return "Update Check Failed"
            case .download: return "Update Download Failed"
            case .verification: return "Update Verification Failed"
            case .install: return "Update Installation Failed"
            }
        }
    }

    @ViewBuilder
    private var updateStatusBadge: some View {
        switch updateService.state {
        case .upToDate:
            statusPill("v\(updateService.currentVersionString)", color: .green)
        case .available(let rel):
            statusPill("New • \(rel.tagName)", color: WalkmanTheme.hiResGold)
        case .readyToInstall(let rel, _, _):
            statusPill("Staged • \(rel.tagName)", color: .green)
        case .failed:
            statusPill("Retry Needed", color: .orange)
        default:
            EmptyView()
        }
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(WalkmanFont.badge)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(color.opacity(0.32), lineWidth: 0.8)
            )
    }

    @ViewBuilder
    private var updatePrimaryActionControl: some View {
        switch updateService.state {
        case .idle, .upToDate:
            TactileActionButton(
                title: "Check for Updates",
                icon: "arrow.triangle.2.circlepath",
                isAccent: false
            ) {
                updateService.checkForUpdates(userInitiated: true)
            }
        case .checking:
            TactileActionButton(
                title: "Checking...",
                icon: "hourglass",
                isAccent: false,
                isDisabled: true
            ) {}
        case .available(let rel):
            TactileActionButton(
                title: "Download & Prepare",
                icon: "arrow.down.circle.fill",
                isAccent: true,
                accentColor: WalkmanTheme.hiResGold
            ) {
                updateService.downloadAndStageUpdate(rel)
            }
        case .downloading:
            TactileActionButton(
                title: "Cancel",
                icon: "xmark",
                isAccent: false
            ) {
                updateService.cancelDownload()
            }
        case .verifying, .installing:
            TactileActionButton(
                title: "Working...",
                icon: "gearshape.2",
                isAccent: false,
                isDisabled: true
            ) {}
        case .readyToInstall:
            TactileActionButton(
                title: "Install & Relaunch",
                icon: "arrow.clockwise.circle.fill",
                isAccent: true,
                accentColor: .green
            ) {
                if hasActiveTransfers {
                    showActiveTransferConfirm = true
                } else {
                    updateService.installAndRelaunch()
                }
            }
        case .failed(_, let stage, let release):
            if let rel = release, stage != .check {
                TactileActionButton(
                    title: "Retry Download",
                    icon: "arrow.clockwise",
                    isAccent: true,
                    accentColor: WalkmanTheme.hiResGold
                ) {
                    updateService.downloadAndStageUpdate(rel)
                }
            } else {
                TactileActionButton(
                    title: "Retry Check",
                    icon: "arrow.clockwise",
                    isAccent: false
                ) {
                    updateService.checkForUpdates(userInitiated: true)
                }
            }
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }
}

// MARK: - Release Notes Formatter
private enum ReleaseNotesParser {
    private static let htmlBlockRegex = try! NSRegularExpression(
        pattern: #"</?(?:h[1-6]|p|ul|ol|li|hr|br|table|thead|tbody|tr|th|td|strong|b|em|i|code|a)\b[^>]*>"#,
        options: [.caseInsensitive]
    )

    static func parseLines(_ rawNotes: String) -> [String] {
        let normalized = rawNotes.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
        let markdown: String
        if htmlBlockRegex.firstMatch(in: normalized, range: range) != nil {
            markdown = convertHTMLToMarkdown(normalized)
        } else {
            markdown = convertMarkdownTables(normalized)
        }
        return markdown.components(separatedBy: .newlines)
    }

    private static func convertHTMLToMarkdown(_ html: String) -> String {
        var text = html

        // Convert <ol> blocks with numbered items before general <li> conversion.
        text = replaceMatches(in: text, pattern: #"<ol\b[^>]*>(.*?)</ol>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { fullMatch, groups in
            guard let inner = groups.first else { return fullMatch }
            var index = 0
            let numbered = replaceMatches(in: inner, pattern: #"<li\b[^>]*>(.*?)</li>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, liGroups in
                index += 1
                let item = collapseInlineWhitespace(liGroups.first ?? "")
                return "\n\(index). \(item)\n"
            }
            return "\n\(numbered)\n"
        }

        // Convert <table> blocks into clean bullet rows, omitting header rows.
        text = convertHTMLTables(text)

        // Block-level elements
        text = replacing(text, pattern: #"<hr\b[^>]*/?>"#, with: "\n---\n", options: [.caseInsensitive])
        text = replacing(text, pattern: #"<br\b[^>]*/?>"#, with: "\n", options: [.caseInsensitive])

        for level in 1...6 {
            let prefix = String(repeating: "#", count: min(level, 3))
            text = replaceMatches(in: text, pattern: #"<h\#(level)\b[^>]*>(.*?)</h\#(level)>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
                let content = collapseInlineWhitespace(groups.first ?? "")
                return "\n\(prefix) \(content)\n\n"
            }
        }

        text = replaceMatches(in: text, pattern: #"<li\b[^>]*>(.*?)</li>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            let content = collapseInlineWhitespace(groups.first ?? "")
            return "\n* \(content)\n"
        }

        text = replaceMatches(in: text, pattern: #"<p\b[^>]*>(.*?)</p>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            let content = collapseInlineWhitespace(groups.first ?? "")
            return "\n\(content)\n\n"
        }

        // Inline elements
        text = replaceMatches(in: text, pattern: #"<a\b[^>]*href=["']([^"']+)["'][^>]*>(.*?)</a>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            let href = groups.count > 0 ? groups[0] : ""
            let label = groups.count > 1 ? collapseInlineWhitespace(groups[1]) : href
            return "[\(label)](\(href))"
        }
        text = replaceMatches(in: text, pattern: #"<(?:strong|b)\b[^>]*>(.*?)</(?:strong|b)>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            "**\(collapseInlineWhitespace(groups.first ?? ""))**"
        }
        text = replaceMatches(in: text, pattern: #"<(?:em|i)\b[^>]*>(.*?)</(?:em|i)>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            "*\(collapseInlineWhitespace(groups.first ?? ""))*"
        }
        text = replaceMatches(in: text, pattern: #"<code\b[^>]*>(.*?)</code>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            "`\(collapseInlineWhitespace(groups.first ?? ""))`"
        }

        // Strip any remaining structural/unknown tags and decode HTML entities.
        text = replacing(text, pattern: #"</?[a-zA-Z][^>]*>"#, with: "", options: [])
        text = decodeHTMLEntities(text)
        text = replacing(text, pattern: #"[ \t]+\n"#, with: "\n", options: [])
        text = replacing(text, pattern: #"\n{3,}"#, with: "\n\n", options: [])
        return collapseBlankLinesInsideLists(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func collapseBlankLinesInsideLists(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        let isListItem: (String) -> Bool = { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("* ") || t.hasPrefix("- ") { return true }
            if let dot = t.firstIndex(of: "."), !t[..<dot].isEmpty, t[..<dot].allSatisfy(\.isNumber) {
                let after = t.index(after: dot)
                return after < t.endIndex && t[after] == " "
            }
            return false
        }
        for i in lines.indices {
            if lines[i].trimmingCharacters(in: .whitespaces).isEmpty,
               let prev = result.last, isListItem(prev),
               i + 1 < lines.count, isListItem(lines[i + 1]) {
                continue
            }
            result.append(lines[i])
        }
        return result.joined(separator: "\n")
    }

    private static func convertHTMLTables(_ html: String) -> String {
        replaceMatches(in: html, pattern: #"<table\b[^>]*>(.*?)</table>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, groups in
            var inner = groups.first ?? ""
            inner = replacing(inner, pattern: #"<thead\b[^>]*>.*?</thead>"#, with: "", options: [.caseInsensitive, .dotMatchesLineSeparators])
            var rows: [String] = []
            _ = replaceMatches(in: inner, pattern: #"<tr\b[^>]*>(.*?)</tr>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, trGroups in
                let rowHTML = trGroups.first ?? ""
                var cells: [String] = []
                _ = replaceMatches(in: rowHTML, pattern: #"<td\b[^>]*>(.*?)</td>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) { _, tdGroups in
                    let cell = collapseInlineWhitespace(tdGroups.first ?? "")
                    if !cell.isEmpty { cells.append(cell) }
                    return ""
                }
                if !cells.isEmpty {
                    rows.append("* \(cells.joined(separator: " • "))")
                }
                return ""
            }
            return rows.isEmpty ? "" : "\n" + rows.joined(separator: "\n") + "\n\n"
        }
    }

    private static func convertMarkdownTables(_ markdown: String) -> String {
        let rawLines = markdown.components(separatedBy: .newlines)
        var out: [String] = []
        var i = 0
        while i < rawLines.count {
            let trimmed = rawLines[i].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("|") && trimmed.hasSuffix("|") {
                // Skip header + separator row (e.g. | :--- | :--- |)
                if i + 1 < rawLines.count {
                    let next = rawLines[i + 1].trimmingCharacters(in: .whitespaces)
                    if isMarkdownTableSeparator(next) {
                        i += 2
                        continue
                    }
                }
                if isMarkdownTableSeparator(trimmed) {
                    i += 1
                    continue
                }
                let cells = trimmed
                    .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if !cells.isEmpty {
                    out.append("* \(cells.joined(separator: " • "))")
                }
            } else {
                out.append(rawLines[i])
            }
            i += 1
        }
        return out.joined(separator: "\n")
    }

    private static func isMarkdownTableSeparator(_ line: String) -> Bool {
        guard line.hasPrefix("|") && line.contains("-") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: \t")
        return line.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func collapseInlineWhitespace(_ s: String) -> String {
        replacing(s, pattern: #"\s+"#, with: " ", options: [])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replacing(
        _ input: String,
        pattern: String,
        with template: String,
        options: NSRegularExpression.Options
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return input
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, range: range, withTemplate: template)
    }

    private static func replaceMatches(
        in input: String,
        pattern: String,
        options: NSRegularExpression.Options,
        transform: (String, [String]) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return input
        }
        let nsInput = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: nsInput.length))
        guard !matches.isEmpty else { return input }

        let result = NSMutableString()
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result.append(nsInput.substring(with: NSRange(location: cursor, length: match.range.location - cursor)))
            }
            let fullMatch = nsInput.substring(with: match.range)
            var groups: [String] = []
            for idx in 1..<match.numberOfRanges {
                let r = match.range(at: idx)
                groups.append(r.location != NSNotFound ? nsInput.substring(with: r) : "")
            }
            result.append(transform(fullMatch, groups))
            cursor = match.range.location + match.range.length
        }
        if cursor < nsInput.length {
            result.append(nsInput.substring(from: cursor))
        }
        return result as String
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        let named: [(String, String)] = [
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&nbsp;", " "),
            ("&ndash;", "–"),
            ("&mdash;", "—"),
            ("&times;", "×"),
            ("&bull;", "•"),
            ("&rsquo;", "’"),
            ("&lsquo;", "‘"),
            ("&rdquo;", "”"),
            ("&ldquo;", "“")
        ]
        var decoded = text
        for (entity, replacement) in named {
            decoded = decoded.replacingOccurrences(of: entity, with: replacement)
        }
        decoded = replaceMatches(in: decoded, pattern: #"&#(\d+);"#, options: []) { full, groups in
            guard let code = Int(groups.first ?? ""), let scalar = UnicodeScalar(code) else { return full }
            return String(scalar)
        }
        decoded = replaceMatches(in: decoded, pattern: #"&#x([0-9a-fA-F]+);"#, options: []) { full, groups in
            guard let code = Int(groups.first ?? "", radix: 16), let scalar = UnicodeScalar(code) else { return full }
            return String(scalar)
        }
        return decoded
    }
}

private struct ReleaseNotesFormattedView: View {
    let markdown: String

    var body: some View {
        let lines = ReleaseNotesParser.parseLines(markdown)
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, rawLine in
                lineView(rawLine.trimmingCharacters(in: .whitespaces))
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func lineView(_ trimmed: String) -> some View {
        if trimmed.isEmpty {
            Spacer().frame(height: 2)
        } else if trimmed == "---" || trimmed == "***" || trimmed == "___" {
            Divider()
                .overlay(Color.white.opacity(0.08))
                .padding(.vertical, 4)
        } else if trimmed.hasPrefix("### ") {
            inlineMarkdownText(String(trimmed.dropFirst(4)), font: WalkmanFont.bodyBold, color: WalkmanTheme.silverLight)
                .padding(.top, 4)
        } else if trimmed.hasPrefix("## ") {
            inlineMarkdownText(String(trimmed.dropFirst(3)), font: WalkmanFont.headline, color: .primary)
                .padding(.top, 5)
        } else if trimmed.hasPrefix("# ") {
            inlineMarkdownText(String(trimmed.dropFirst(2)), font: WalkmanFont.title3, color: .primary)
        } else if trimmed.hasPrefix("* ") || trimmed.hasPrefix("- ") {
            HStack(alignment: .top, spacing: 7) {
                Text("•")
                    .font(WalkmanFont.calloutBold)
                    .foregroundStyle(WalkmanTheme.hiResGold)
                inlineMarkdownText(String(trimmed.dropFirst(2)))
            }
            .padding(.leading, 4)
        } else if let (numberLabel, content) = orderedListParts(trimmed) {
            HStack(alignment: .top, spacing: 7) {
                Text(numberLabel)
                    .font(WalkmanFont.calloutBold)
                    .foregroundStyle(WalkmanTheme.hiResGold)
                inlineMarkdownText(content)
            }
            .padding(.leading, 4)
        } else {
            inlineMarkdownText(trimmed)
        }
    }

    private func orderedListParts(_ trimmed: String) -> (String, String)? {
        guard let dotIdx = trimmed.firstIndex(of: ".") else { return nil }
        let prefix = trimmed[..<dotIdx]
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber) else { return nil }
        let afterDot = trimmed.index(after: dotIdx)
        guard afterDot < trimmed.endIndex, trimmed[afterDot] == " " else { return nil }
        let contentStart = trimmed.index(after: afterDot)
        return ("\(prefix).", String(trimmed[contentStart...]))
    }

    @ViewBuilder
    private func inlineMarkdownText(
        _ source: String,
        font: Font = WalkmanFont.callout,
        color: Color = .secondary
    ) -> some View {
        if let attr = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attr)
                .font(font)
                .foregroundStyle(color)
                .tint(WalkmanTheme.hiResGold)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(source)
                .font(font)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Supported DAP Clickable Icon Button
private struct SupportedDAPIconButton: View {
    let modelCode: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(isHovered ? 0.12 : 0.0))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.0), lineWidth: 0.8)
                    )

                WalkmanDeviceIconView(
                    size: 32,
                    modelName: modelCode,
                    hasBackground: false
                )
                .scaleEffect(isHovered ? 1.12 : 1.0)
            }
            .frame(width: 38, height: 38)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Click to enlarge \(modelCode)")
        .onHover { h in
            withAnimation(.spring(response: 0.20, dampingFraction: 0.72)) {
                isHovered = h
            }
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

// MARK: - Liquid Glass Segmented Pill Bar
private struct AboutSegmentedBar: View {
    @Binding var selectedTab: AboutTab
    let hasAvailableUpdate: Bool
    @Namespace private var tabNamespace
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(AboutTab.allCases) { tab in
                AboutTabButton(
                    tab: tab,
                    isSelected: selectedTab == tab,
                    showBadgeDot: tab == .updates && hasAvailableUpdate,
                    namespace: tabNamespace,
                    action: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                            selectedTab = tab
                        }
                    }
                )
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.04))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.10), lineWidth: 0.85)
        )
    }
}

private struct AboutTabButton: View {
    let tab: AboutTab
    let isSelected: Bool
    let showBadgeDot: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    
    @State private var isHovered: Bool = false
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if showBadgeDot {
                    Circle()
                        .fill(WalkmanTheme.hiResGold)
                        .frame(width: 6, height: 6)
                }
            }
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.white : Color.white.opacity(0.68)))
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                ZStack {
                    if isSelected {
                        Capsule()
                            .fill(Color.white.opacity(0.16))
                            .matchedGeometryEffect(id: "activeAboutTab", in: namespace)
                        
                        VStack(spacing: 0) {
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.35), location: 0.0),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 6)
                            Spacer(minLength: 0)
                        }
                        .clipShape(Capsule())
                        .matchedGeometryEffect(id: "activeAboutTabSheen", in: namespace)
                    } else if isHovered {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                    }
                }
            )
            .overlay(
                Group {
                    if isSelected {
                        Capsule()
                            .stroke(Color.white.opacity(0.32), lineWidth: 0.85)
                            .matchedGeometryEffect(id: "activeAboutTabBorder", in: namespace)
                    }
                }
            )
            .shadow(color: isSelected ? Color.black.opacity(0.25) : Color.clear, radius: 3, y: 1)
            .scaleEffect(isHovered && !isSelected ? 1.025 : 1.0)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                isHovered = h
            }
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

// MARK: - Tactile Action Button
private struct TactileActionButton: View {
    let title: String
    let icon: String
    var isAccent: Bool = false
    var accentColor: Color = WalkmanTheme.hiResGold
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6.5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(WalkmanFont.calloutBold)
            }
            .foregroundStyle(
                isDisabled
                    ? Color.white.opacity(0.42)
                    : (isAccent
                        ? (isHovered ? Color(red: 20 / 255, green: 20 / 255, blue: 24 / 255) : accentColor)
                        : (isHovered ? Color.white : WalkmanTheme.silverLight))
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 7.5)
            .background(
                ZStack {
                    if isAccent && !isDisabled {
                        if isHovered {
                            accentColor
                        } else {
                            accentColor.opacity(0.16)
                        }
                    } else {
                        Color.white.opacity(isHovered && !isDisabled ? 0.14 : 0.07)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isAccent && !isDisabled
                            ? accentColor.opacity(isHovered ? 0.72 : 0.36)
                            : Color.white.opacity(isHovered && !isDisabled ? 0.25 : 0.12),
                        lineWidth: 0.85
                    )
            )
            .shadow(color: Color.black.opacity(isHovered && !isDisabled ? 0.25 : 0.08), radius: isHovered ? 4 : 2, y: isHovered ? 2 : 1)
            .scaleEffect(isHovered && !isDisabled ? 1.025 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { h in
            guard !isDisabled else { isHovered = false; return }
            withAnimation(.spring(response: 0.20, dampingFraction: 0.72)) {
                isHovered = h
            }
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

// MARK: - Tactile Link Button
private struct TactileLinkButton: View {
    let title: String
    let icon: String
    let url: String
    var isAccent: Bool = false
    var accentColor: Color = Color(red: 255 / 255, green: 221 / 255, blue: 0 / 255)
    
    @State private var isHovered: Bool = false
    
    var body: some View {
        Button(action: {
            if let u = URL(string: url) {
                NSWorkspace.shared.open(u)
            }
        }) {
            HStack(spacing: 6.5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(WalkmanFont.calloutBold)
            }
            .foregroundStyle(isAccent ? (isHovered ? Color(red: 20 / 255, green: 20 / 255, blue: 24 / 255) : accentColor) : (isHovered ? Color.white : WalkmanTheme.silverLight))
            .padding(.horizontal, 14)
            .padding(.vertical, 7.5)
            .background(
                ZStack {
                    if isAccent {
                        if isHovered {
                            accentColor
                        } else {
                            accentColor.opacity(0.14)
                        }
                    } else {
                        Color.white.opacity(isHovered ? 0.14 : 0.07)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isAccent
                            ? accentColor.opacity(isHovered ? 0.70 : 0.32)
                            : Color.white.opacity(isHovered ? 0.25 : 0.12),
                        lineWidth: 0.85
                    )
            )
            .shadow(color: Color.black.opacity(isHovered ? 0.25 : 0.08), radius: isHovered ? 4 : 2, y: isHovered ? 2 : 1)
            .scaleEffect(isHovered ? 1.025 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { h in
            withAnimation(.spring(response: 0.20, dampingFraction: 0.72)) {
                isHovered = h
            }
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

// MARK: - Sheet Close Button
private struct SheetCloseButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(WalkmanTheme.silverLight)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(LiquidGlassButtonStyle(variant: .glass, cornerRadius: 14))
        .keyboardShortcut(.cancelAction)
        .help("Close (Esc)")
    }
}

// MARK: - Subviews
private struct SpecRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(WalkmanFont.calloutMedium)
                .foregroundStyle(WalkmanTheme.silverMuted)
            Spacer()
            Text(value)
                .font(WalkmanFont.mono)
                .foregroundStyle(WalkmanTheme.silverLight)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .background(Color.white.opacity(0.035))
    }
}

// MARK: - Sheet Centering Helper
private struct SheetCenteringHelper: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        SheetCenteringNSView()
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class SheetCenteringNSView: NSView {
    private var parentResizeObserver: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let sheet = self.window else {
            if let obs = parentResizeObserver {
                NotificationCenter.default.removeObserver(obs)
                parentResizeObserver = nil
            }
            return
        }

        if let parent = sheet.sheetParent ?? sheet.parent ?? NSApp.mainWindow ?? NSApp.keyWindow {
            WindowConfigurator.ensureSheetCenteringDelegate(for: parent)

            if parentResizeObserver == nil {
                parentResizeObserver = NotificationCenter.default.addObserver(
                    forName: NSWindow.didResizeNotification,
                    object: parent,
                    queue: .main
                ) { [weak self, weak sheet] _ in
                    guard let self = self, let sheet = sheet else { return }
                    self.centerSheet(sheet)
                }
            }
        }

        DispatchQueue.main.async { [weak self, weak sheet] in
            guard let self = self, let sheet = sheet else { return }
            self.centerSheet(sheet)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self, weak sheet] in
            guard let self = self, let sheet = sheet else { return }
            self.centerSheet(sheet)
        }
    }

    deinit {
        if let obs = parentResizeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func centerSheet(_ sheet: NSWindow) {
        guard let parent = sheet.sheetParent ?? sheet.parent ?? NSApp.mainWindow ?? NSApp.keyWindow else { return }
        let parentFrame = parent.frame
        let sheetFrame = sheet.frame
        let targetX = parentFrame.minX + round((parentFrame.width - sheetFrame.width) / 2)
        if abs(sheetFrame.minX - targetX) > 1.0 {
            sheet.setFrameOrigin(NSPoint(x: targetX, y: sheetFrame.minY))
        }
    }
}

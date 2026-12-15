import SwiftUI
import AppKit

// =============================================================================
// LOCAL LIBRARY SYNC SHEET (LIQUID GLASS)
// Allows selecting All Albums or Specific Albums from Local Music Library to
// auto-sync with a connected Sony Walkman drive, with live diff preview.
// =============================================================================

public struct LocalLibrarySyncSheet: View {
    let drives: [WalkmanDrive]
    let initialDrive: WalkmanDrive?
    let deviceName: String?
    let localTracks: [Track]
    let localAlbums: [AlbumItem]
    let walkmanTracks: [Track]
    let walkmanTracksProvider: ((WalkmanDrive) -> [Track])?
    let onSyncCompleted: () -> Void
    let onDismiss: () -> Void

    @ObservedObject private var syncService = LocalLibrarySyncService.shared

    @State private var selectedDriveMount: String
    @State private var syncAllAlbums: Bool = false
    @State private var selectedAlbumKeys: Set<String> = []
    @State private var autoSyncOnConnect: Bool = false
    @State private var deleteUncheckedFromWalkman: Bool = true
    @State private var searchText: String = ""
    @State private var computedPlan: SyncDiffPlan? = nil
    @State private var completionMessage: String? = nil

    public init(
        drives: [WalkmanDrive],
        initialDrive: WalkmanDrive?,
        deviceName: String?,
        localTracks: [Track],
        localAlbums: [AlbumItem],
        walkmanTracks: [Track],
        walkmanTracksProvider: ((WalkmanDrive) -> [Track])? = nil,
        onSyncCompleted: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.drives = drives
        self.initialDrive = initialDrive
        self.deviceName = deviceName
        self.localTracks = localTracks
        self.localAlbums = localAlbums
        self.walkmanTracks = walkmanTracks
        self.walkmanTracksProvider = walkmanTracksProvider
        self.onSyncCompleted = onSyncCompleted
        self.onDismiss = onDismiss

        let startMount = initialDrive?.mountPoint ?? drives.first?.mountPoint ?? ""
        self._selectedDriveMount = State(initialValue: startMount)
    }

    private var activeTargetDrive: WalkmanDrive? {
        drives.first(where: { $0.mountPoint == selectedDriveMount }) ?? initialDrive ?? drives.first
    }

    private var filteredAlbums: [AlbumItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return localAlbums }
        return localAlbums.filter {
            $0.name.lowercased().contains(q) || $0.artist.lowercased().contains(q)
        }
    }

    private func buildDraftProfile() -> WalkmanSyncProfile? {
        guard let drive = activeTargetDrive else { return nil }
        var prof = syncService.profile(for: deviceName, drive: drive)
        prof.syncAllAlbums = syncAllAlbums
        prof.selectedAlbumKeys = selectedAlbumKeys
        prof.autoSyncOnConnect = autoSyncOnConnect
        prof.deleteUncheckedFromWalkman = deleteUncheckedFromWalkman
        return prof
    }

    private func loadProfileForSelectedDrive() {
        guard let drive = activeTargetDrive else { return }
        let prof = syncService.profile(for: deviceName, drive: drive)
        syncAllAlbums = prof.syncAllAlbums
        selectedAlbumKeys = prof.selectedAlbumKeys
        autoSyncOnConnect = prof.autoSyncOnConnect
        deleteUncheckedFromWalkman = prof.deleteUncheckedFromWalkman
        recomputeDiff()
    }

    private func recomputeDiff() {
        guard let drive = activeTargetDrive, let draft = buildDraftProfile() else {
            computedPlan = nil
            return
        }
        let locTracks = localTracks
        let isInitialDrive = (drive.mountPoint == initialDrive?.mountPoint)
        let providedTracks: [Track]? = isInitialDrive ? walkmanTracks : walkmanTracksProvider?(drive)
        Task.detached(priority: .userInitiated) {
            let wmTracks: [Track]
            if let provided = providedTracks, !provided.isEmpty {
                wmTracks = provided
            } else if isInitialDrive {
                wmTracks = providedTracks ?? []
            } else {
                wmTracks = LibraryScanner.shared.loadCachedTracks(forMount: drive.mountPoint)
            }
            let plan = LocalLibrarySyncService.computeDiff(
                profile: draft,
                localTracks: locTracks,
                walkmanTracks: wmTracks,
                targetDrive: drive
            )
            await MainActor.run {
                self.computedPlan = plan
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top Dismiss Control
            HStack {
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WalkmanTheme.silverLight)
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(LiquidGlassButtonStyle(variant: .glass, cornerRadius: 15))
                .keyboardShortcut(.cancelAction)
                .disabled(syncService.isSyncing)
            }
            .padding(.top, 14)
            .padding(.horizontal, 20)

            // Header
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(WalkmanTheme.hiResGold.opacity(0.14))
                        .frame(width: 46, height: 46)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WalkmanTheme.hiResGold.opacity(0.35), lineWidth: 0.85)
                        )
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(WalkmanTheme.hiResGold)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Local Library Sync")
                        .font(WalkmanFont.title2)
                        .foregroundStyle(.white)
                    Text("Choose albums from your Local Music Library to keep synced with \(deviceName ?? "your Sony Walkman").")
                        .font(WalkmanFont.callout)
                        .foregroundStyle(WalkmanTheme.silverMuted)
                        .lineLimit(2)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 14)

            Divider().overlay(Color.white.opacity(0.08))

            // Controls Deck (Target Drive + Mode + Toggles)
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    // Target Drive Picker
                    if drives.count > 1 {
                        HStack(spacing: 6) {
                            Text("Target:")
                                .font(WalkmanFont.caption)
                                .foregroundStyle(WalkmanTheme.silverMuted)
                            Picker("", selection: $selectedDriveMount) {
                                ForEach(drives) { drv in
                                    Text("\(drv.name) (\(WalkmanEngine.formatBytes(drv.freeBytes)) free)")
                                        .tag(drv.mountPoint)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: 265)
                        }
                    } else if let drv = activeTargetDrive {
                        HStack(spacing: 6) {
                            Image(systemName: drv.type == .microsd ? "sdcard.fill" : "internaldrive.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(WalkmanTheme.hiResGold)
                            Text("\(drv.name) • \(WalkmanEngine.formatBytes(drv.freeBytes)) free")
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(WalkmanTheme.silverLight)
                        }
                    }

                    Spacer()

                    // Sync Scope Picker
                    Picker("", selection: $syncAllAlbums) {
                        Text("Selected Albums").tag(false)
                        Text("Entire Local Library").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                // Toggles Row
                HStack(spacing: 18) {
                    Toggle("Auto-sync when Walkman connects", isOn: $autoSyncOnConnect)
                        .toggleStyle(.checkbox)
                        .font(WalkmanFont.callout)
                        .foregroundStyle(WalkmanTheme.silverLight)

                    Toggle("Remove unchecked synced albums", isOn: $deleteUncheckedFromWalkman)
                        .toggleStyle(.checkbox)
                        .font(WalkmanFont.callout)
                        .foregroundStyle(WalkmanTheme.silverLight)
                        .help("Only removes tracks previously synced by Walkman Studio; manually copied Walkman tracks are never touched.")

                    Spacer()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.025))

            Divider().overlay(Color.white.opacity(0.08))

            // Album Checklist
            if syncAllAlbums {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(WalkmanTheme.hiResGold)
                    Text("All \(localAlbums.count) Albums (\(localTracks.count) Tracks) Selected")
                        .font(WalkmanFont.title3)
                        .foregroundStyle(.white)
                    Text("Every album in your Local Music Library will stay synced to \(activeTargetDrive?.name ?? "your Walkman").")
                        .font(WalkmanFont.callout)
                        .foregroundStyle(WalkmanTheme.silverMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    // Search + Select All / Clear
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12.5))
                                .foregroundStyle(WalkmanTheme.silverMuted)
                            TextField("Search local albums or artists...", text: $searchText)
                                .textFieldStyle(.plain)
                                .font(WalkmanFont.callout)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
                        )

                        Button(action: {
                            selectedAlbumKeys = Set(localAlbums.map { LocalLibrarySyncService.albumKey(for: $0) })
                            recomputeDiff()
                        }) {
                            Text("Select All")
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(WalkmanTheme.silverLight)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(LiquidGlassButtonStyle(variant: .glass, cornerRadius: 17))

                        Button(action: {
                            selectedAlbumKeys.removeAll()
                            recomputeDiff()
                        }) {
                            Text("Clear")
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(WalkmanTheme.silverMuted)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(LiquidGlassButtonStyle(variant: .glass, cornerRadius: 17))
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)

                    if filteredAlbums.isEmpty {
                        VStack(spacing: 8) {
                            Spacer()
                            Text("No matching albums in Local Library")
                                .font(WalkmanFont.callout)
                                .foregroundStyle(WalkmanTheme.silverMuted)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            LazyVStack(spacing: 6) {
                                ForEach(filteredAlbums) { album in
                                    let key = LocalLibrarySyncService.albumKey(for: album)
                                    let isChecked = selectedAlbumKeys.contains(key)
                                    let albumBytes = album.tracks.reduce(Int64(0)) { $0 + $1.sizeBytes }

                                    Button(action: {
                                        if isChecked {
                                            selectedAlbumKeys.remove(key)
                                        } else {
                                            selectedAlbumKeys.insert(key)
                                        }
                                        recomputeDiff()
                                    }) {
                                        HStack(spacing: 12) {
                                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(isChecked ? WalkmanTheme.hiResGold : WalkmanTheme.silverMuted.opacity(0.6))

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(album.name)
                                                    .font(WalkmanFont.bodyMedium)
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text("\(album.artist) • \(album.trackCount) track\(album.trackCount == 1 ? "" : "s")")
                                                    .font(WalkmanFont.caption)
                                                    .foregroundStyle(WalkmanTheme.silverMuted)
                                                    .lineLimit(1)
                                            }

                                            Spacer()

                                            Text(WalkmanEngine.formatBytes(albumBytes))
                                                .font(WalkmanFont.monoSmall)
                                                .foregroundStyle(WalkmanTheme.silverMuted)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(isChecked ? WalkmanTheme.hiResGold.opacity(0.08) : Color.white.opacity(0.03))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(isChecked ? WalkmanTheme.hiResGold.opacity(0.30) : Color.white.opacity(0.07), lineWidth: 0.75)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.bottom, 12)
                        }
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            // Diff Preview & Action Footer
            VStack(spacing: 10) {
                if syncService.isSyncing {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(syncService.syncStatusText)
                                .font(WalkmanFont.calloutMedium)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int(syncService.syncProgress * 100))%")
                                .font(WalkmanFont.monoSmall)
                                .foregroundStyle(WalkmanTheme.hiResGold)
                        }
                        ProgressView(value: syncService.syncProgress)
                            .tint(WalkmanTheme.hiResGold)
                    }
                } else if let msg = completionMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(msg)
                            .font(WalkmanFont.calloutMedium)
                            .foregroundStyle(.white)
                        Spacer()
                    }
                } else if let err = syncService.lastSyncError {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(WalkmanFont.callout)
                            .foregroundStyle(.orange)
                        Spacer()
                    }
                } else if let plan = computedPlan, let drive = activeTargetDrive {
                    let fits = plan.fitsOnDrive(currentFreeBytes: drive.freeBytes)
                    HStack(spacing: 12) {
                        Label("+\(plan.tracksToAdd.count) to add (\(WalkmanEngine.formatBytes(plan.bytesToAdd)))", systemImage: "plus.circle.fill")
                            .font(WalkmanFont.caption)
                            .foregroundStyle(plan.tracksToAdd.isEmpty ? WalkmanTheme.silverMuted : Color.green)

                        Label("-\(plan.tracksToRemove.count) to remove", systemImage: "minus.circle.fill")
                            .font(WalkmanFont.caption)
                            .foregroundStyle(plan.tracksToRemove.isEmpty ? WalkmanTheme.silverMuted : Color.orange)

                        Label("\(plan.alreadySyncedCount) synced", systemImage: "checkmark.circle")
                            .font(WalkmanFont.caption)
                            .foregroundStyle(WalkmanTheme.silverMuted)

                        Spacer()

                        if !fits {
                            Text("Insufficient space!")
                                .font(WalkmanFont.caption)
                                .foregroundStyle(.red)
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button(action: {
                        if let draft = buildDraftProfile() {
                            syncService.saveProfile(draft)
                        }
                        onDismiss()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Save Preferences")
                                .font(WalkmanFont.calloutBold)
                        }
                        .foregroundStyle(WalkmanTheme.silverLight)
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(LiquidGlassButtonStyle(variant: .glass, cornerRadius: 12))
                    .disabled(syncService.isSyncing)

                    Spacer()

                    let canSyncNow = !syncService.isSyncing
                        && activeTargetDrive != nil
                        && (computedPlan?.hasChanges == true)
                        && (computedPlan?.fitsOnDrive(currentFreeBytes: activeTargetDrive?.freeBytes ?? 0) == true)

                    Button(action: {
                        guard let drive = activeTargetDrive, let draft = buildDraftProfile(), let plan = computedPlan else { return }
                        syncService.saveProfile(draft)
                        Task {
                            let res = await syncService.executeSync(profile: draft, plan: plan, targetDrive: drive)
                            if res.error == nil {
                                completionMessage = "Sync complete: +\(res.added) added, -\(res.removed) removed."
                                onSyncCompleted()
                                recomputeDiff()
                            }
                        }
                    }) {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 13, weight: .bold))
                            Text(syncService.isSyncing ? "Syncing..." : "Sync Now")
                                .font(WalkmanFont.calloutBold)
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 38)
                        .foregroundStyle(canSyncNow ? Color(red: 20/255, green: 20/255, blue: 24/255) : WalkmanTheme.silverMuted)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(LiquidGlassButtonStyle(variant: canSyncNow ? .prominent : .glass, cornerRadius: 12))
                    .disabled(!canSyncNow)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 720, height: 600)
        .modalGlassChassis(cornerRadius: 16)
        .onAppear {
            loadProfileForSelectedDrive()
        }
        .onChange(of: selectedDriveMount) { _, _ in
            loadProfileForSelectedDrive()
        }
        .onChange(of: syncAllAlbums) { _, _ in
            recomputeDiff()
        }
        .onChange(of: deleteUncheckedFromWalkman) { _, _ in
            recomputeDiff()
        }
    }
}

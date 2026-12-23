import SwiftUI
import UniformTypeIdentifiers

struct LiquidGlassView: View {
    @EnvironmentObject private var appModel: PlugModel
    @StateObject private var solarium = SolariumManager()
    @State private var showCarrierPicker = false

    var body: some View {
        List {
            accessSection
            primarySection
            borderSection
            optionalSection
            applySection
            notesSection
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Liquid Glass · hotd0g")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    solarium.readPreferences()
                } label: {
                    Label("Read", systemImage: "arrow.down.doc")
                }
                .disabled(solarium.isReading || solarium.isWriting)
            }
        }
        .onAppear {
            solarium.refreshHotd0gState()
            if !appModel.escapeActive && !appModel.escapeBusy {
                appModel.openEscape(.auto)
            }
            if !solarium.hasAccess && !solarium.isReading && !solarium.isWriting {
                solarium.readPreferences()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    if !solarium.hasAccess && !solarium.isReading && !solarium.isWriting {
                        solarium.readPreferences()
                    }
                }
            }
        }
        .refreshable {
            solarium.readPreferences()
        }
        .fileImporter(
            isPresented: $showCarrierPicker,
            allowedContentTypes: [.folder]
        ) { result in
            switch result {
            case let .success(url):
                _ = solarium.setCarrierFolder(url)
            case let .failure(error):
                solarium.errorText = error.localizedDescription
            }
        }
    }

    private var accessSection: some View {
        Section {
            HStack(spacing: 10) {
                let routeReady = solarium.carrierReady || !solarium.appGroups.isEmpty
                Image(systemName: routeReady ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(routeReady ? Plug.green : Plug.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(solarium.hasAccess ? "Preferences access active" : "Preferences access not established")
                        .font(.system(size: 15, weight: .semibold))
                    Text("hotd0g carrier: \(solarium.carrierStateText) · App Group: \(solarium.appGroups.isEmpty ? "none" : solarium.appGroups.joined(separator: ", "))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
            }

            if solarium.mdcFallbackActive {
                Text("Active route: AirLift / escape fallback. hotd0g and worse_query did not return a read-write grant, so preference files go through AirLift when paired (or the escape lease for MCM paths).")
                    .font(.caption)
                    .foregroundStyle(Plug.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !solarium.appGroups.isEmpty && !solarium.carrierReady {
                Text("worse_query is available — no carrier folder is needed. hotd0g remains the fallback.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let identity = solarium.identityProblem, !identity.isEmpty {
                Text(identity)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
                    .textSelection(.enabled)
            }

            Text(solarium.hotd0gStatusText)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            Text(solarium.cfprefsdFlushAvailable
                 ? "cfprefsd sync: available"
                 : "cfprefsd sync: private symbol unavailable — multi-round re-assert only")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(solarium.cfprefsdFlushAvailable ? Color.secondary : Plug.orange)

            HStack(spacing: 10) {
                Button {
                    solarium.readPreferences()
                } label: {
                    Label("Read preferences", systemImage: "lock.open")
                }
                .buttonStyle(.borderedProminent)
                .tint(Plug.accent)
                .disabled(solarium.isReading || solarium.isWriting)

                Spacer()

                Button {
                    showCarrierPicker = true
                } label: {
                    Label("Carrier folder…", systemImage: "folder")
                }
                .buttonStyle(.bordered)
            }

            if solarium.isReading || solarium.isWriting {
                HStack(spacing: 8) {
                    ProgressView().tint(Plug.accent)
                    Text(solarium.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if !solarium.statusText.isEmpty {
                Text(solarium.statusText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach(solarium.targetStatusLines, id: \.self) { line in
                Text(line)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(line.contains("FAILED") || line.contains("NOT VERIFIED") ? Plug.red : .secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Label("worse_query → hotd0g access", systemImage: "lock.open.fill")
        } footer: {
            Text("hotd0g is tried first with an automatic own-container carrier and PhotosFileProvider traversal to /private/var/mobile/Library (read-write). worse_query is second. Carrier folder… remains only if you want a real On My iPhone carrier. AirLift is the final fallback when paired. Read runs automatically on open.")
        }
    }

    private var primarySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { solarium.isPrimaryEnabled() },
                set: { solarium.setPrimaryEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Disable Liquid Glass (Solarium)")
                    Text("Writes com.apple.SwiftUI.DisableSolarium and SolariumForceFallback into .GlobalPreferences.plist (Managed Preferences + mobile Library), flushing cfprefsd.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!solarium.hasAccess)
        } header: {
            Label("Liquid Glass", systemImage: "sparkles")
        } footer: {
            Text("Tap Read preferences first to load the current on-disk values, then Apply and respring SpringBoard. A full restart may be needed if the UI still shows glass.")
        }
        .tint(Plug.accent)
    }

    private var borderSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { solarium.isBorderCleanupEnabled() },
                set: { solarium.setBorderCleanupEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Remove remaining borders (CC, folders, icons)")
                    Text("One tap sets every border/rim toggle below, zeroes border width and opacities, disables outer refraction and HDR shine, and writes SB* keys to both .GlobalPreferences and com.apple.springboard.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!solarium.hasAccess)

            ForEach(SolariumManager.toggles.filter { $0.category == .borders }) { spec in
                Toggle(isOn: Binding(
                    get: { solarium.pending[spec.id] ?? false },
                    set: { solarium.setToggle(id: spec.id, enabled: $0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spec.title)
                        Text(spec.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!solarium.hasAccess)
            }
        } header: {
            Label("Border cleanup", systemImage: "square.dashed")
        } footer: {
            Text("SB* keys are written to both .GlobalPreferences and com.apple.springboard in mobile Library and Managed Preferences. Every write is flushed through cfprefsd and re-asserted across rounds.")
        }
        .tint(Plug.accent)
    }

    private var optionalSection: some View {
        Section("Optional glass keys") {
            ForEach(SolariumManager.toggles.filter { $0.category == .optional }) { spec in
                Toggle(isOn: Binding(
                    get: { solarium.pending[spec.id] ?? false },
                    set: { solarium.setToggle(id: spec.id, enabled: $0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spec.title)
                        Text(spec.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!solarium.hasAccess)
            }
        }
        .tint(Plug.accent)
    }

    private var applySection: some View {
        Section {
            Button {
                solarium.applyPending()
            } label: {
                Label("Apply to .GlobalPreferences + SpringBoard", systemImage: "square.and.arrow.down.on.square")
            }
            .buttonStyle(TintedButton(color: Plug.blue, fullwidth: true))
            .disabled(!solarium.hasAccess || solarium.isReading || solarium.isWriting)
            .opacity(!solarium.hasAccess || solarium.isReading || solarium.isWriting ? 0.55 : 1)

            if let errorText = solarium.errorText, !errorText.isEmpty {
                Text(errorText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let backup = solarium.lastBackupName, !backup.isEmpty {
                Text("Backup: \(backup)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if !solarium.needsSyncKeys.isEmpty {
                Text("Copies disagree for \(solarium.needsSyncKeys.count) key(s): \(solarium.needsSyncKeys.sorted().joined(separator: ", ")). Tap Apply again to sync them.")
                    .font(.caption2)
                    .foregroundStyle(Plug.orange)
                    .textSelection(.enabled)
            }

            Text("On disk: \(onDiskSummary)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            Label("Apply", systemImage: "checkmark.circle.fill")
        } footer: {
            Text("Force-restart after Apply (hold Side + Volume Down until Apple logo); respring may not reload GlobalPreferences. If Liquid Glass still shows, reopen the page and Read to confirm keys persisted. The status lines above list all four copies: Managed Preferences and mobile Library for .GlobalPreferences and com.apple.springboard. Backups stay in Documents/PlugBackups.")
        }
    }

    private var notesSection: some View {
        Section("Setup / notes") {
            Text("1. hotd0g now builds a synthetic carrier from the app container automatically, so no Carrier folder is required. If you have one under On My iPhone you can still pick it. worse_query is the fallback.")
            Text("2. If hotd0g fails, check that Siri Shortcuts is not stuck (reboot the iPhone). AirLift works as an extra fallback when a pairing file is present and the loopback VPN is up.")
            Text("3. Enable the main Solarium switch first, then Border cleanup if any rims remain. Tap Apply, wait for the read-back + cfprefsd sync, then force-restart (respring does not always reload GlobalPreferences).")
            Text("4. Toggling off writes false or removes numeric opacity keys. Private glass keys can be ignored by some iOS 27 point releases; the main Disable Liquid Glass keys are the most reliable.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private var onDiskSummary: String {
        let on = SolariumManager.toggles.filter { solarium.loadedValues[$0.id] == true }
        if on.isEmpty { return "all known switches off" }
        return on.map(\.id).joined(separator: ", ")
    }
}

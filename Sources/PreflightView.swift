import SwiftUI
import UIKit

struct PreflightView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var checking = false
    @State private var message = ""
    @State private var checks: [PreflightCheck] = []

    struct PreflightCheck: Identifiable {
        let id = UUID()
        let title: String
        let ok: Bool
        let detail: String
    }

    var body: some View {
        List {
            Section {
                if checking {
                    HStack(spacing: 10) { ProgressView(); Text("Running checks…").foregroundStyle(.secondary) }
                } else {
                    ForEach(checks) { check in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(check.ok ? Plug.green : Plug.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(check.title).font(.subheadline.weight(.medium))
                                Text(check.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Button("Run Checks Again") { runChecks() }
                    .disabled(checking)
            } header: {
                Text("Pre-flight Check")
            } footer: {
                Text("Checks the app group, widget storage, escape lease and backups before applying changes.")
            }

            Section {
                Button {
                    model.openEscape(model.preferredEscape)
                } label: {
                    Label("Test Escape Chain", systemImage: "lock.open.fill")
                }
                .disabled(model.escapeBusy)

                Button {
                    refreshWidgetTimeline()
                } label: {
                    Label("Ping WidgetKit Reload", systemImage: "arrow.clockwise.circle")
                }

                Button {
                    exportDiagnostics()
                } label: {
                    Label("Export Diagnostics Bundle", systemImage: "square.and.arrow.up")
                }
            } header: {
                Text("Actions")
            } footer: {
                if !message.isEmpty { Text(message) }
            }

            Section("Live Status") {
                LabeledContent("Escape", value: model.escapeActive ? "Active (\(model.escapeProvider))" : "Offline")
                LabeledContent("Escape lease available", value: IOSRuntime.mdcLeaseAvailable ? "Yes" : "No")
                LabeledContent("App Group", value: appGroupOK ? "Accessible" : "Unavailable")
                LabeledContent("Widget wallpaper", value: widgetImageExists ? "Present" : "Not configured")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Pre-flight Check")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { runChecks() }
    }

    private var appGroupOK: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WelcomeWidgetStore.appGroup) != nil
    }

    private var widgetImageExists: Bool {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WelcomeWidgetStore.appGroup) else { return false }
        return FileManager.default.fileExists(atPath: group.appendingPathComponent("Library/Caches/WelcomeWidget/wallpaper.jpg").path)
    }

    private func runChecks() {
        checking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WelcomeWidgetStore.appGroup)
            var group = [PreflightCheck]()
            group.append(PreflightCheck(title: "iOS runtime", ok: true,
                                        detail: IOSRuntime.version.displayVersionWithBuild + " · " + (IOSRuntime.version.deviceModel.isEmpty ? "iPhone" : IOSRuntime.version.deviceModel)))
            group.append(PreflightCheck(title: "App Group container", ok: groupURL != nil,
                                        detail: groupURL?.path ?? "group.com.c0br4.plug is unavailable. Keep the app-group entitlement when signing."))
            let imageExists = groupURL.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Library/Caches/WelcomeWidget/wallpaper.jpg").path) } ?? false
            group.append(PreflightCheck(title: "Welcome widget wallpaper", ok: imageExists,
                                        detail: imageExists ? "Widget image is stored in the shared container." : "No widget wallpaper saved yet. Open Welcome Widget to choose one."))
            let widgetDefaults = UserDefaults(suiteName: WelcomeWidgetStore.appGroup)
            group.append(PreflightCheck(title: "Widget shared defaults", ok: widgetDefaults != nil,
                                        detail: widgetDefaults != nil ? "Shared defaults readable." : "Shared defaults unavailable."))
            let lease = mdc_status()
            group.append(PreflightCheck(title: "Escape chain", ok: lease.active || IOSRuntime.mdcLeaseAvailable,
                                        detail: lease.active ? "Active via \(lease.providerName)" : (IOSRuntime.mdcLeaseAvailable ? "Available — tap Test Escape Chain to open." : "No sandbox escape is live on this iOS build.")))
            let layout = IconThemeStore.shared.hasLayoutBackup
            group.append(PreflightCheck(title: "Icon layout backup", ok: true,
                                        detail: layout ? "Original layout backup exists." : "No icon layout backup yet (normal before applying an icon theme)."))
            let pass = KeypadThemeStore.shared.hasBackup
            group.append(PreflightCheck(title: "Passcode keypad backup", ok: true,
                                        detail: pass ? "Original keypad artwork backed up." : "No passcode backup yet."))
            group.append(PreflightCheck(title: "Respring preference", ok: true,
                                        detail: "Auto respring: \(UserDefaults.standard.bool(forKey: "autoRespring") ? "on" : "off") · Ask first: \(UserDefaults.standard.bool(forKey: "promptBeforeRespring") ? "on" : "off")"))
            DispatchQueue.main.async {
                checks = group
                checking = false
            }
        }
    }

    private func refreshWidgetTimeline() {
        WelcomeWidgetStore.save(WelcomeWidgetStore.load())
        message = "Requested a WidgetKit timeline reload."
    }

    private func exportDiagnostics() {
        var lines: [String] = []
        lines.append("Plug Diagnostics")
        lines.append("Generated: \(Date())")
        lines.append("Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
        lines.append("Runtime: \(IOSRuntime.version.displayVersionWithBuild) · \(IOSRuntime.version.deviceModel)")
        lines.append("Escape active: \(model.escapeActive) · provider: \(model.escapeProvider)")
        lines.append("Preferred escape: \(model.preferredEscape.title)")
        lines.append("")
        lines.append("Support matrix:")
        for mechanism in RuntimeMechanism.allCases {
            let s = mechanism.support
            lines.append("- \(mechanism.title): \(s.label)\(s.reason.map { " — \($0)" } ?? "")")
        }
        lines.append("")
        lines.append("Checks:")
        for c in checks { lines.append("- [\(c.ok ? "OK" : "WARN")] \(c.title): \(c.detail)") }
        lines.append("")
        lines.append("Recent log:")
        for entry in model.log.suffix(80) {
            lines.append("\(entry.time.formatted(date: .omitted, time: .standard)) \(entry.text)")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Plug-Diagnostics.txt")
        do {
            try lines.joined(separator: "\n").data(using: .utf8)?.write(to: url, options: .atomic)
            if PlugSharePresenter.shared.present(fileURL: url) {
                message = "Diagnostics bundle ready to share."
            } else {
                message = "Could not open the share sheet."
            }
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }
}

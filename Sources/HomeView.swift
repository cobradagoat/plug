import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var airliftPaired = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private var totalTweaks: Int {
        SolariumManager.toggles.count + GestaltTweak.allCases.count + SpringboardPref.allCases.count + SpringboardTweak.allCases.count
    }

    var body: some View {
        NavigationStack {
            List {
                deviceSection
                escapeSection
                supportSection
                toolsSection
                activitySection
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Plug")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        model.showLog = true
                    } label: {
                        Image(systemName: "terminal")
                    }
                    .accessibilityLabel("MDC Log")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        model.showEscapeSheet = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Escape settings")
                }
            }
            .onAppear {
                let path = PairingController.pairingFilePath()
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                airliftPaired = ((attrs?[.size] as? NSNumber)?.intValue ?? 0) > 0
            }
        }
    }

    // MARK: - Device

    private var deviceSection: some View {
        Section {
            HStack(spacing: 12) {
                Image("PlugMark")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plug")
                        .font(.headline)
                    Text("Version \(version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 2)

            LabeledContent("iOS") {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(IOSRuntime.version.displayVersion)
                    if !IOSRuntime.version.build.isEmpty {
                        Text(IOSRuntime.version.build)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            LabeledContent("Device", value: IOSRuntime.version.deviceModel.isEmpty ? "iPhone" : IOSRuntime.version.deviceModel)
            LabeledContent("Tweaks", value: "\(totalTweaks)+ · \(PlugPreset.builtIn.count) presets")
            LabeledContent("AirLift") {
                Text(airliftStatusText)
                    .foregroundStyle(airliftStatusColor)
            }
        } header: {
            Text("Device")
        } footer: {
            Text("Runtime gating checks this iOS version and build before enabling escapes and tweaks. Patched mechanisms are skipped and blocked.")
        }
    }

    private var airliftStatusText: String {
        if !IOSRuntime.airliftSupport.isAvailable { return "Blocked" }
        return airliftPaired ? "Paired" : "Not paired"
    }

    private var airliftStatusColor: Color {
        if !IOSRuntime.airliftSupport.isAvailable { return Plug.red }
        return airliftPaired ? Plug.green : .secondary
    }

    // MARK: - Escape

    private var escapeSection: some View {
        Section {
            HStack(spacing: 10) {
                Circle()
                    .fill(model.escapeActive ? Plug.green : Plug.orange)
                    .frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.escapeActive ? "Escape active" : (model.escapeBusy ? "Opening escape…" : "Escape offline"))
                        .font(.subheadline.weight(.medium))
                    Text(model.escapeActive ? escapeDetail : "Open the escape lease before writing system tweaks.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if model.escapeBusy {
                    ProgressView()
                } else {
                    Button(model.escapeActive ? "Manage" : "Enable") {
                        model.showEscapeSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            if !model.escapeError.isEmpty {
                Text(model.escapeError)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            escapeStatusRow("FaceTime race", on: model.faceTimeEscaped, support: IOSRuntime.faceTimeSupport)
            escapeStatusRow("TCC race", on: model.tccEscaped, support: IOSRuntime.tccSupport)
            escapeStatusRow("KAMUI class-7", on: model.kamuiEscaped, support: IOSRuntime.kamuiSupport)

            Button {
                model.respring()
            } label: {
                Label("Respring SpringBoard", systemImage: "arrow.clockwise")
            }
        } header: {
            Text("Escape")
        }
    }

    private var escapeDetail: String {
        var parts = [model.escapeProvider]
        if model.faceTimeEscaped { parts.append("FaceTime") }
        if model.tccEscaped { parts.append("TCC") }
        if model.kamuiEscaped { parts.append("KAMUI") }
        return parts.joined(separator: " · ")
    }

    private func escapeStatusRow(_ title: String, on: Bool, support: SupportLevel) -> some View {
        HStack {
            Text(title)
            Spacer()
            if !support.isAvailable {
                Text(support.label)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
            } else if on {
                Text("Active")
                    .font(.caption)
                    .foregroundStyle(Plug.green)
            } else {
                Text("Available")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Support matrix

    private var supportSection: some View {
        Section {
            ForEach(RuntimeMechanism.allCases) { mechanism in
                let support = mechanism.support
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: mechanism.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(support.isAvailable ? Plug.accent : Plug.red)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mechanism.title)
                            .font(.subheadline)
                        Text(mechanism.detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let reason = support.reason {
                            Text(reason)
                                .font(.caption2)
                                .foregroundStyle(Plug.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    SupportBadge(level: support)
                }
                .padding(.vertical, 1)
            }
        } header: {
            Text("iOS Support")
        } footer: {
            Text("Detected \(IOSRuntime.version.displayVersionWithBuild). Live mechanisms are available; patched mechanisms are disabled on this build.")
        }
    }

    // MARK: - Tools

    private var toolsSection: some View {
        Section {
            NavigationLink { LiquidGlassView() } label: {
                LabeledIcon(icon: "sparkles", title: "Liquid Glass", tint: Plug.blue)
            }
            NavigationLink { IconThemeTool() } label: {
                LabeledIcon(icon: "app.badge.fill", title: "Icon Themer", tint: Plug.accent)
            }
            NavigationLink { PasscodeThemeView() } label: {
                LabeledIcon(icon: "lock.rotation", title: "Passcode Theme", tint: Plug.purple)
            }
            NavigationLink { LiveWallpaperView() } label: {
                LabeledIcon(icon: "photo.on.rectangle.angled", title: "Live Wallpapers", tint: Plug.orange)
            }
            NavigationLink { GestaltView() } label: {
                LabeledIcon(icon: "slider.horizontal.3", title: "MobileGestalt", tint: Plug.purple)
            }
            NavigationLink { SpringboardToolsView() } label: {
                LabeledIcon(icon: "square.grid.2x2.fill", title: "SpringBoard", tint: Plug.accent)
            }
            NavigationLink { CustomKeysView() } label: {
                LabeledIcon(icon: "keyboard", title: "Custom Keys", tint: Plug.cyan)
            }
            NavigationLink { BlacklistView() } label: {
                LabeledIcon(icon: "checkmark.seal.fill", title: "Certificate Blacklists", tint: Plug.orange)
            }
            NavigationLink { KernelPocsView() } label: {
                LabeledIcon(icon: "cpu", title: "Kernel & PoCs", tint: Plug.green)
            }
        } header: {
            Text("Tools")
        }
    }

    // MARK: - Activity

    private var activitySection: some View {
        Section {
            HStack(alignment: .top, spacing: 8) {
                if model.busy { ProgressView() }
                Text(model.lastMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.log.suffix(5)) { line in
                HStack(alignment: .top, spacing: 8) {
                    Text(line.time, style: .time)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                    Text(line.text)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        } header: {
            HStack {
                Text("Activity")
                Spacer()
                Button("View Log") { model.showLog = true }
                    .font(.caption)
                    .textCase(nil)
            }
        }
    }
}

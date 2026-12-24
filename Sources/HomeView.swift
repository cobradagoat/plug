import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var airliftPaired = false
    @State private var query = ""
    @State private var confirmPanic = false
    @AppStorage("showHomeSupport") private var showHomeSupport = true
    @AppStorage("showHomeActivity") private var showHomeActivity = true

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private var filteredTools: [PlugTool] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return PlugTool.allCases.filter { $0.keywords.contains(q) || $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q) }
    }

    private var filteredTweaks: [PlugTweakHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard q.count >= 2 else { return [] }
        return PlugTweakHit.all.filter { $0.searchText.contains(q) }.prefix(12).map { $0 }
    }

    private var pinnedTools: [PlugTool] {
        PlugTool.allCases.filter { model.isFavorite($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    deviceSection
                    escapeSection
                    if !pinnedTools.isEmpty { pinnedSection }
                    if showHomeSupport { supportSection }
                    appearanceSection
                    sideloadSection
                    moreToolsSection
                    systemSection
                    securitySection
                    if showHomeActivity { activitySection }
                } else {
                    searchSection
                }
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Plug")
            .searchable(text: $query, prompt: L("Search tweaks and settings"))
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        model.showLog = true
                    } label: {
                        Image(systemName: "terminal")
                    }
                    .accessibilityLabel(L("Log"))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        PlugSettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(L("Settings"))
                }
            }
            .onAppear {
                let path = PairingController.pairingFilePath()
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                airliftPaired = ((attrs?[.size] as? NSNumber)?.intValue ?? 0) > 0
            }
            .confirmationDialog(L("Are you sure you want to run Panic Restore?"), isPresented: $confirmPanic, titleVisibility: .visible) {
                Button(L("Panic Restore"), role: .destructive) { model.performPanicRestore() }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("Panic Restore restores backups, original icons, passcode artwork and removes installed wallpapers, then resprings."))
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
                    Text("Plug").font(.headline)
                    Text("Version \(version)").font(.caption).foregroundStyle(.secondary)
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
            LabeledContent("AirLift") {
                Text(airliftStatusText).foregroundStyle(airliftStatusColor)
            }
        } header: {
            Text(L("Device"))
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

            Button(role: .destructive) {
                confirmPanic = true
            } label: {
                Label(L("Panic Restore"), systemImage: "exclamationmark.triangle.fill")
            }
            .disabled(model.busy || model.panicBusy)
        } header: {
            Text(L("Escape"))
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
                Text("Patched").font(.caption).foregroundStyle(Plug.red)
            } else {
                Text(on ? "Active" : "Available")
                    .font(.caption)
                    .foregroundStyle(on ? Plug.green : .secondary)
            }
        }
    }

    // MARK: - Pinned & Tools

    private var pinnedSection: some View {
        Section(L("Pinned")) {
            ForEach(pinnedTools) { tool in
                toolRow(tool)
            }
        }
    }

    private func toolRow(_ tool: PlugTool) -> some View {
        NavigationLink {
            tool.destination()
        } label: {
            LabeledIcon(icon: tool.icon, title: L(tool.title), tint: tool.tint)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                model.toggleFavorite(tool.id)
            } label: {
                Label(model.isFavorite(tool.id) ? "Unpin" : "Pin", systemImage: model.isFavorite(tool.id) ? "pin.slash" : "pin")
            }
            .tint(Plug.accent)
        }
        .contextMenu {
            Button {
                model.toggleFavorite(tool.id)
            } label: {
                Label(model.isFavorite(tool.id) ? "Unpin from Home" : "Pin to Home", systemImage: "pin")
            }
        }
    }

    private var appearanceSection: some View {
        Section(L("Appearance")) {
            ForEach([PlugTool.liquidGlass, .iconThemer, .passcodeTheme, .liveWallpapers, .welcomeWidget, .statusBar, .homePreview, .animationsFonts, .dylibs]) { tool in
                toolRow(tool)
            }
        }
    }

    private var sideloadSection: some View {
        Section("Sideloading") {
            ForEach([PlugTool.sideload, .multi]) { tool in
                toolRow(tool)
            }
        }
    }

    private var moreToolsSection: some View {
        Section("More Tools") {
            ForEach([PlugTool.badges, .callTones, .carPlay, .restrictions, .cleaner, .resolution, .videoWallpapers, .systemActions]) { tool in
                toolRow(tool)
            }
        }
    }

    private var systemSection: some View {
        Section(L("System Tweaks")) {
            ForEach([PlugTool.mobileGestalt, .springboard, .extras, .customKeys]) { tool in
                toolRow(tool)
            }
        }
    }

    private var securitySection: some View {
        Section(L("Security")) {
            ForEach([PlugTool.certificateLists, .themePacks, .preflight, .backupCenter, .settings]) { tool in
                toolRow(tool)
            }
        }
    }

    // MARK: - Search

    private var searchSection: some View {
        Section {
            if filteredTools.isEmpty && filteredTweaks.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                ForEach(filteredTools) { tool in
                    toolRow(tool)
                }
            }
            if !filteredTweaks.isEmpty {
                ForEach(filteredTweaks) { hit in
                    NavigationLink {
                        hit.tool.destination()
                    } label: {
                        LabeledIcon(icon: hit.tool.icon, title: hit.title, tint: hit.tool.tint)
                    }
                }
            }
        } header: {
            Text(L("Results"))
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
                        Text(mechanism.title).font(.subheadline)
                        Text(mechanism.detail).font(.caption2).foregroundStyle(.secondary)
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
                Text(L("Activity"))
                Spacer()
                Button(L("View Log")) { model.showLog = true }
                    .font(.caption)
                    .textCase(nil)
            }
        }
    }
}


struct PlugTweakHit: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let tool: PlugTool
    var searchText: String { "\(title) \(subtitle) \(tool.title)".lowercased() }

    static let all: [PlugTweakHit] = {
        var out: [PlugTweakHit] = []
        for toggle in SolariumManager.toggles {
            out.append(PlugTweakHit(id: "lg-\(toggle.id)", title: toggle.title, subtitle: toggle.detail, tool: .liquidGlass))
        }
        for tweak in GestaltTweak.allCases {
            out.append(PlugTweakHit(id: "gestalt-\(tweak.rawValue)", title: tweak.title, subtitle: tweak.detail, tool: .mobileGestalt))
        }
        for pref in SpringboardPref.allCases {
            out.append(PlugTweakHit(id: "pref-\(pref.rawValue)", title: pref.title, subtitle: pref.detail, tool: .springboard))
        }
        for tweak in SpringboardTweak.allCases {
            out.append(PlugTweakHit(id: "sb-\(tweak.rawValue)", title: tweak.title, subtitle: tweak.detail, tool: .springboard))
        }
        for tweak in StatusBarTweak.allCases {
            out.append(PlugTweakHit(id: "status-\(tweak.rawValue)", title: tweak.title, subtitle: tweak.detail, tool: .statusBar))
        }
        for tweak in SystemExtrasCatalog.all {
            out.append(PlugTweakHit(id: "extra-\(tweak.id)", title: tweak.title, subtitle: tweak.detail, tool: .extras))
        }
        return out
    }()
}

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var airliftPaired = false

    private let tileColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private var totalTweaks: Int {
        SolariumManager.toggles.count + GestaltTweak.allCases.count + SpringboardPref.allCases.count + SpringboardTweak.allCases.count
    }

    private var airliftState: SupportLevel { IOSRuntime.airliftSupport }

    var body: some View {
        NavigationStack {
            ZStack {
                PlugBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        runtimeCard
                        escapeCard
                        metricsRow
                        supportMatrix
                        quickActions
                        recentActivity
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 22)
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                let path = PairingController.pairingFilePath()
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                airliftPaired = ((attrs?[.size] as? NSNumber)?.intValue ?? 0) > 0
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Image("PlugMark")
                .resizable()
                .scaledToFill()
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Plug.borderBright, lineWidth: 1))
                .shadow(color: Plug.accent.opacity(0.28), radius: 12, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 1) {
                Text("PLUG")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .tracking(2.5)
                Text("iOS \(IOSRuntime.versionLabel.replacingOccurrences(of: "iOS ", with: "")) tweak console")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
            }

            Spacer(minLength: 0)

            Button {
                model.showLog = true
            } label: {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Plug.secondaryLabel)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Plug.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("MDC log")

            Button {
                model.showEscapeSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Plug.accent)
                    .frame(width: 38, height: 38)
                    .background(Plug.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Plug.accent.opacity(0.32), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Escape settings")
        }
        .padding(.top, 4)
    }

    // MARK: - Runtime / iOS version

    private var runtimeCard: some View {
        PlugCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("RUNTIME")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .tracking(1.8)
                            .foregroundStyle(Plug.secondaryLabel)
                        Text(IOSRuntime.version.displayVersion)
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("\(IOSRuntime.version.build.isEmpty ? "build unavailable" : IOSRuntime.version.build)  ·  \(IOSRuntime.version.deviceModel)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Plug.secondaryLabel)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: 6) {
                        PlugChip(text: IOSRuntime.mdcLeaseAvailable ? "Gating active" : "Escape dead",
                                 color: IOSRuntime.mdcLeaseAvailable ? Plug.green : Plug.red)
                        Text("Plug \(version)")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }

                Text(runtimeSummary)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)

                if !IOSRuntime.blockedMechanismSummary.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Plug.red)
                        Text("Patched here: " + IOSRuntime.blockedMechanismSummary.map(\.title).joined(separator: ", "))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Plug.red.opacity(0.95))
                    }
                }
            }
        }
    }

    private var runtimeSummary: String {
        var bits = ["Detected iOS \(IOSRuntime.version.versionString)"]
        if let why = IOSRuntime.faceTimeSupport.reason { bits.append("FaceTime: \(why)") }
        if let why = IOSRuntime.tccSupport.reason { bits.append("TCC: \(why)") }
        if let why = IOSRuntime.airliftSupport.reason { bits.append("AirLift: \(why)") }
        if let why = IOSRuntime.worseQuerySupport.reason { bits.append("worse_query: \(why)") }
        return bits.joined(separator: "\n")
    }

    // MARK: - Escape status

    private var escapeCard: some View {
        PlugCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill((model.escapeActive ? Plug.green : Plug.orange).opacity(0.15))
                            .frame(width: 46, height: 46)
                        Circle()
                            .stroke((model.escapeActive ? Plug.green : Plug.orange).opacity(0.35), lineWidth: 1)
                            .frame(width: 46, height: 46)
                        Image(systemName: model.escapeActive ? "lock.open.fill" : "lock.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(model.escapeActive ? Plug.green : Plug.orange)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.escapeActive ? "Escape active" : (model.escapeBusy ? "Opening escape…" : "Escape offline"))
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Text(escapeDetail)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Plug.secondaryLabel)
                            .lineLimit(3)
                            .minimumScaleFactor(0.72)
                    }

                    Spacer(minLength: 4)

                    if model.escapeBusy {
                        ProgressView().tint(Plug.accent)
                    } else {
                        Button(model.escapeActive ? "Manage" : "Enable") {
                            model.showEscapeSheet = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Plug.accent)
                        .controlSize(.small)
                    }
                }

                if !model.escapeError.isEmpty {
                    Text(model.escapeError)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.red)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Plug.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 8) {
                    routePill("FaceTime", on: model.faceTimeEscaped, support: IOSRuntime.faceTimeSupport)
                    routePill("TCC", on: model.tccEscaped, support: IOSRuntime.tccSupport)
                    routePill("KAMUI", on: model.kamuiEscaped, support: IOSRuntime.kamuiSupport)
                    Spacer(minLength: 0)
                    Button {
                        model.respring()
                    } label: {
                        Label("Respring", systemImage: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
    }

    private var escapeDetail: String {
        if model.escapeActive {
            var parts = [model.escapeProvider]
            if model.faceTimeEscaped { parts.append("FaceTime") }
            if model.tccEscaped { parts.append("TCC") }
            if model.kamuiEscaped { parts.append("KAMUI") }
            return parts.joined(separator: " · ")
        }
        if IOSRuntime.mdcLeaseAvailable {
            return "Open the escape lease before system writes."
        }
        return "No sandbox escape is available on \(IOSRuntime.versionLabel)."
    }

    private func routePill(_ title: String, on: Bool, support: SupportLevel) -> some View {
        let live = support.isAvailable
        return HStack(spacing: 5) {
            Circle()
                .fill(on ? Plug.green : (live ? Color(uiColor: .tertiaryLabel) : Plug.red.opacity(0.7)))
                .frame(width: 5, height: 5)
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(on ? .primary : (live ? Plug.secondaryLabel : Plug.red))
                .strikethrough(!live, color: Plug.red.opacity(0.6))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    // MARK: - Metrics

    private var metricsRow: some View {
        HStack(spacing: 10) {
            metricCard(value: "\(totalTweaks)+", label: "Tweaks", icon: "slider.horizontal.3", tint: Plug.accent)
            metricCard(value: "\(PlugPreset.builtIn.count)", label: "Presets", icon: "wand.and.stars", tint: Plug.cyan)
            metricCard(value: airliftMetric, label: "AirLift", icon: "antenna.radiowaves.left.and.right", tint: airliftMetricColor)
        }
    }

    private var airliftMetric: String {
        if !airliftState.isAvailable { return "Blocked" }
        return airliftPaired ? "Ready" : "—"
    }

    private var airliftMetricColor: Color {
        if !airliftState.isAvailable { return Plug.red }
        return airliftPaired ? Plug.green : Plug.blue
    }

    private func metricCard(value: String, label: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(label.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(Plug.secondaryLabel)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x121927), Color(hex: 0x0B1019)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Plug.border, lineWidth: 1))
    }

    // MARK: - iOS support matrix

    private var supportMatrix: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "iOS Support Matrix", detail: IOSRuntime.version.build)
            PlugCard {
                VStack(spacing: 0) {
                    ForEach(Array(RuntimeMechanism.allCases.enumerated()), id: \.element.id) { pair in
                        supportRow(pair.element)
                        if pair.offset < RuntimeMechanism.allCases.count - 1 {
                            Divider().overlay(Color.white.opacity(0.07)).padding(.vertical, 10)
                        }
                    }
                }
            }
        }
    }

    private func supportRow(_ mechanism: RuntimeMechanism) -> some View {
        let support = mechanism.support
        let tint: Color = support.isAvailable ? Plug.green : Plug.red
        return HStack(alignment: .top, spacing: 11) {
            PlugIconTile(icon: mechanism.icon, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(mechanism.title)
                        .font(.system(size: 14, weight: .semibold))
                    SupportBadge(level: support)
                }
                Text(mechanism.detail)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
                if let reason = support.reason {
                    Text(reason)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Plug.red.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Quick actions

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "Quick Actions", detail: "7 MODULES")

            LazyVGrid(columns: tileColumns, spacing: 12) {
                NavigationLink { LiquidGlassView() } label: {
                    actionTile("sparkles", "Liquid Glass", "Solarium · hotd0g", Plug.blue)
                }
                .buttonStyle(.plain)

                NavigationLink { IconThemeTool() } label: {
                    actionTile("app.badge.fill", "Icon Themer", ".aicon · WebClips", Plug.accent)
                }
                .buttonStyle(.plain)

                NavigationLink { GestaltView() } label: {
                    actionTile("slider.horizontal.3", "MobileGestalt", "CacheExtra presets", Plug.purple)
                }
                .buttonStyle(.plain)

                NavigationLink { SpringboardToolsView() } label: {
                    actionTile("square.grid.2x2.fill", "SpringBoard", "Recipes & prefs", Plug.cyan)
                }
                .buttonStyle(.plain)

                NavigationLink { CustomKeysView() } label: {
                    actionTile("keyboard", "Custom Keys", "Any key · any domain", Plug.gold)
                }
                .buttonStyle(.plain)

                NavigationLink { BlacklistView() } label: {
                    actionTile("checkmark.seal.fill", "Certificate Lists", "Blacklist presets", Plug.orange)
                }
                .buttonStyle(.plain)

                NavigationLink { KernelPocsView() } label: {
                    actionTile("cpu", "Kernel & PoCs", "Version-gated", Plug.green)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func actionTile(_ icon: String, _ title: String, _ subtitle: String, _ tint: Color) -> some View {
        HStack(spacing: 10) {
            PlugIconTile(icon: icon, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Text(subtitle)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x121927), Color(hex: 0x0B1019)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Plug.border, lineWidth: 1))
    }

    // MARK: - Recent activity

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PlugSectionHeader(title: "Recent Activity")
                Spacer()
                Button("View Log") {
                    model.showLog = true
                }
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Plug.accent)
            }

            PlugCard {
                VStack(alignment: .leading, spacing: 8) {
                    if model.busy {
                        HStack(spacing: 8) {
                            ProgressView().tint(Plug.accent)
                            Text(model.lastMessage)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(Plug.secondaryLabel)
                        }
                    } else {
                        Text(model.lastMessage)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Plug.secondaryLabel)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !model.log.isEmpty {
                        Divider().overlay(Color.white.opacity(0.07))
                        ForEach(model.log.suffix(4)) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Text(line.time, style: .time)
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                Text(line.text)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Plug.secondaryLabel)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }
}

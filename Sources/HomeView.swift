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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    escapeCard
                    metricsRow
                    quickActions
                    recentActivity
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Plug.group.ignoresSafeArea())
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
        HStack(spacing: 14) {
            Image("PlugMark")
                .resizable()
                .scaledToFill()
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Plug.border, lineWidth: 1))

            VStack(alignment: .leading, spacing: 2) {
                Text("Plug")
                    .font(.system(size: 32, weight: .bold))
                Text("iOS 27 tweak suite")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Version \(version)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            Button {
                model.showEscapeSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Plug.accent)
                    .frame(width: 38, height: 38)
                    .background(Plug.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Plug.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Escape settings")
        }
        .padding(.top, 4)
    }

    // MARK: - Escape status

    private var escapeCard: some View {
        PlugCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(model.escapeActive ? Plug.green.opacity(0.16) : Plug.orange.opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: model.escapeActive ? "lock.open.fill" : "lock.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(model.escapeActive ? Plug.green : Plug.orange)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.escapeActive ? "Escape active" : (model.escapeBusy ? "Opening escape…" : "Escape offline"))
                            .font(.headline)
                        Text(escapeDetail)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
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
                        .font(.caption.monospaced())
                        .foregroundStyle(Plug.red)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    routePill("KAMUI", on: model.kamuiEscaped)
                    routePill("FaceTime", on: model.faceTimeEscaped)
                    routePill("TCC", on: model.tccEscaped)
                    Spacer(minLength: 0)
                    Button {
                        model.respring()
                    } label: {
                        Label("Respring", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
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
        return "Open MDC before writing system tweaks."
    }

    private func routePill(_ title: String, on: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(on ? Plug.green : Color(uiColor: .tertiaryLabel))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(on ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: Capsule())
    }

    // MARK: - Metrics

    private var metricsRow: some View {
        HStack(spacing: 10) {
            metricCard(value: "\(totalTweaks)+", label: "Tweaks", icon: "slider.horizontal.3")
            metricCard(value: "\(PlugPreset.builtIn.count)", label: "Presets", icon: "wand.and.stars")
            metricCard(value: airliftPaired ? "Ready" : "—", label: "AirLift", icon: "antenna.radiowaves.left.and.right")
        }
    }

    private func metricCard(value: String, label: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Plug.accent)
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Plug.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Plug.border, lineWidth: 1))
    }

    // MARK: - Quick actions

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Actions")
                .font(.headline)

            LazyVGrid(columns: tileColumns, spacing: 12) {
                NavigationLink { LiquidGlassView() } label: {
                    actionTile("sparkles", "Liquid Glass", "Solarium keys · hotd0g", Plug.blue)
                }
                .buttonStyle(.plain)

                NavigationLink { IconThemeTool() } label: {
                    actionTile("app.badge.fill", "Icon Themer", "WebClips · .aicon · crop", Plug.accent)
                }
                .buttonStyle(.plain)

                NavigationLink { GestaltView() } label: {
                    actionTile("slider.horizontal.3", "MobileGestalt", "CacheExtra presets", Plug.purple)
                }
                .buttonStyle(.plain)

                NavigationLink { SpringboardToolsView() } label: {
                    actionTile("square.grid.2x2.fill", "SpringBoard", "Recipes & preferences", Plug.accent)
                }
                .buttonStyle(.plain)

                NavigationLink { CustomKeysView() } label: {
                    actionTile("keyboard", "Custom Keys", "Any key · any domain", Plug.cyan)
                }
                .buttonStyle(.plain)

                NavigationLink { BlacklistView() } label: {
                    actionTile("checkmark.seal.fill", "Certificate Lists", "Blacklist presets", Plug.orange)
                }
                .buttonStyle(.plain)

                NavigationLink { KernelPocsView() } label: {
                    actionTile("cpu", "Kernel & PoCs", "Diagnostics", Plug.green)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func actionTile(_ icon: String, _ title: String, _ subtitle: String, _ tint: Color) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .background(Plug.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Plug.border, lineWidth: 1))
    }

    // MARK: - Recent activity

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent Activity")
                    .font(.headline)
                Spacer()
                Button("View Log") {
                    model.showLog = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Plug.accent)
            }

            PlugCard {
                VStack(alignment: .leading, spacing: 8) {
                    if model.busy {
                        HStack(spacing: 8) {
                            ProgressView().tint(Plug.accent)
                            Text(model.lastMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text(model.lastMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !model.log.isEmpty {
                        Divider()
                        ForEach(model.log.suffix(4)) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Text(line.time, style: .time)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                Text(line.text)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }
}

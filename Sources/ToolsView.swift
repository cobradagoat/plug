import SwiftUI

struct ToolsView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            ZStack {
                PlugBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        modulesSection
                        escapeSection
                        systemSection
                        statusSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 22)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text("TWEAK")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .tracking(2)
                Text("Every write is checked against \(IOSRuntime.versionLabel)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
            }
            Spacer()
            PlugChip(text: IOSRuntime.mdcLeaseAvailable ? "Runtime gated" : "No escape",
                     color: IOSRuntime.mdcLeaseAvailable ? Plug.green : Plug.red)
        }
        .padding(.top, 4)
    }

    private var modulesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "Modules", detail: "7")
            PlugCard {
                VStack(spacing: 0) {
                    moduleLink("app.badge.fill", "Icon Themer", "WebClips · .aicon · crop", Plug.accent) { IconThemeTool() }
                    rowDivider
                    moduleLink("sparkles", "Liquid Glass", "Solarium preference keys", Plug.blue) { LiquidGlassView() }
                    rowDivider
                    moduleLink("slider.horizontal.3", "MobileGestalt", "CacheExtra presets", Plug.purple) { GestaltView() }
                    rowDivider
                    moduleLink("square.grid.2x2.fill", "SpringBoard", "Recipes & preferences", Plug.cyan) { SpringboardToolsView() }
                    rowDivider
                    moduleLink("keyboard", "Custom Keys", "Any key · any domain", Plug.gold) { CustomKeysView() }
                    rowDivider
                    moduleLink("checkmark.seal.fill", "Certificate Blacklists", "MobileIdentityData presets", Plug.orange) { BlacklistView() }
                    rowDivider
                    moduleLink("cpu", "Kernel & PoCs", "Primitive diagnostics · version-gated", Plug.green) { KernelPocsView() }
                }
            }
        }
    }

    private var rowDivider: some View {
        Divider().overlay(Color.white.opacity(0.07)).padding(.vertical, 11)
    }

    private func moduleLink<Destination: View>(_ icon: String, _ title: String, _ subtitle: String,
                                               _ tint: Color, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 12) {
                PlugIconTile(icon: icon, tint: tint, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var escapeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "Escape Chain", detail: IOSRuntime.version.build)
            PlugCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        PlugIconTile(icon: model.escapeActive ? "lock.open.fill" : "lock.fill",
                                     tint: model.escapeActive ? Plug.green : Plug.orange, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.escapeActive ? "MDC active · \(model.escapeProvider)" : "Escape offline")
                                .font(.system(size: 15, weight: .semibold))
                            Text(model.escapeActive ? "System writes are available." : "Enable an available escape before writing.")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(Plug.secondaryLabel)
                        }
                        Spacer(minLength: 0)
                    }

                    if !model.escapeError.isEmpty {
                        Text(model.escapeError)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Plug.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 8) {
                        Button {
                            model.showEscapeSheet = true
                        } label: {
                            Label(model.escapeActive ? "Manage Escape" : "Open Escape", systemImage: "lock.open.fill")
                        }
                        .buttonStyle(TintedButton(color: Plug.accent))

                        Button {
                            model.respring()
                        } label: {
                            Label("Respring", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(TintedButton(color: Plug.orange, fullwidth: false))
                    }
                }
            }
        }
    }

    private var systemSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "System")
            PlugCard {
                VStack(spacing: 0) {
                    Button {
                        model.showLog = true
                    } label: {
                        HStack(spacing: 12) {
                            PlugIconTile(icon: "terminal.fill", tint: Plug.cyan, size: 34)
                            Text("MDC Log")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    rowDivider

                    Button(role: .destructive) {
                        model.respring()
                    } label: {
                        HStack(spacing: 12) {
                            PlugIconTile(icon: "arrow.clockwise", tint: Plug.red, size: 34)
                            Text("Respring SpringBoard")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "Status")
            PlugCard {
                HStack(alignment: .top, spacing: 10) {
                    if model.busy { ProgressView().tint(Plug.accent) }
                    Text(model.lastMessage)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

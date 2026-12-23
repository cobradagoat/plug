import SwiftUI

struct ToolsView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { IconThemeTool() } label: {
                        LabeledIcon(icon: "app.badge.fill", title: "Icon Themer", tint: Plug.cyan)
                    }
                    NavigationLink { LiquidGlassView() } label: {
                        LabeledIcon(icon: "sparkles", title: "Liquid Glass", tint: Plug.blue)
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
                } header: {
                    Text("Tweaks")
                } footer: {
                    Text("Liquid Glass keys, MobileGestalt CacheExtra presets, SpringBoard recipes/preferences, and custom key writing across any preference domain.")
                }

                Section {
                    NavigationLink { BlacklistView() } label: {
                        LabeledIcon(icon: "checkmark.seal.fill", title: "Certificate Blacklists", tint: Plug.orange)
                    }
                    Button {
                        model.showEscapeSheet = true
                    } label: {
                        LabeledIcon(icon: "lock.open.fill", title: "Escape Chain", tint: Plug.orange)
                    }
                    .buttonStyle(.plain)
                    NavigationLink { KernelPocsView() } label: {
                        LabeledIcon(icon: "cpu", title: "Kernel & PoCs", tint: Plug.green)
                    }
                } header: {
                    Text("Security & Diagnostics")
                } footer: {
                    Text("KAMUI, worse_query, hotd0g, AirLift, FaceTime/TCC, MDC, certificate lists, and the KFD27 kernel chain. Each route reports its real status.")
                }

                Section {
                    Button {
                        model.showEscapeSheet = true
                    } label: {
                        LabeledIcon(icon: "lock.open.fill", title: model.escapeActive ? "MDC active · \(model.escapeProvider)" : "Enable MDC", tint: Plug.green)
                    }
                    .buttonStyle(.plain)

                    Button {
                        model.showLog = true
                    } label: {
                        LabeledIcon(icon: "terminal.fill", title: "MDC Log", tint: Color(uiColor: .darkGray))
                    }
                    .buttonStyle(.plain)

                    Button {
                        model.respring()
                    } label: {
                        LabeledIcon(icon: "arrow.clockwise", title: "Respring SpringBoard", tint: Plug.red)
                    }
                    .buttonStyle(.plain)
                } header: {
                    Text("System")
                }

                Section {
                    HStack(alignment: .top, spacing: 10) {
                        if model.busy { ProgressView().tint(Plug.accent) }
                        Text(model.lastMessage)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("Status")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Tweak")
        }
    }
}

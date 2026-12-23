import SwiftUI

struct ToolsView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            List {
                appearanceSection
                systemSection
                securitySection
                deviceSection
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Tweak")
        }
    }

    private var appearanceSection: some View {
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
        } header: {
            Text("Appearance")
        } footer: {
            Text("Liquid Glass preference keys, WebClip icon themes, passcode keypad themes (.passthm) and PosterBoard live wallpapers (.tendies).")
        }
    }

    private var systemSection: some View {
        Section {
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
            Text("System Tweaks")
        } footer: {
            Text("MobileGestalt CacheExtra presets, SpringBoard recipes and preferences, and custom preference keys.")
        }
    }

    private var securitySection: some View {
        Section {
            NavigationLink { BlacklistView() } label: {
                LabeledIcon(icon: "checkmark.seal.fill", title: "Certificate Blacklists", tint: Plug.orange)
            }
            NavigationLink { KernelPocsView() } label: {
                LabeledIcon(icon: "cpu", title: "Kernel & PoCs", tint: Plug.green)
            }
            Button {
                model.showEscapeSheet = true
            } label: {
                LabeledIcon(icon: "lock.open.fill", title: "Escape Chain", tint: Plug.orange)
            }
            .buttonStyle(.plain)
        } header: {
            Text("Security")
        } footer: {
            Text("KAMUI, worse_query, hotd0g, AirLift, FaceTime/TCC and MDC. Each route reports its real status for \(IOSRuntime.version.displayVersionWithBuild).")
        }
    }

    private var deviceSection: some View {
        Section {
            Button {
                model.showLog = true
            } label: {
                LabeledIcon(icon: "terminal.fill", title: "MDC Log", tint: .gray)
            }
            .buttonStyle(.plain)

            Button {
                model.respring()
            } label: {
                LabeledIcon(icon: "arrow.clockwise", title: "Respring SpringBoard", tint: Plug.red)
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 10) {
                if model.busy { ProgressView() }
                Text(model.lastMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Device")
        }
    }
}

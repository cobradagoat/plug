import SwiftUI

struct ToolsView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var confirmPanic = false
    @State private var confirmUnapply = false

    var body: some View {
        NavigationStack {
            List {
                appearanceSection
                sideloadSection
                systemSection
                moreToolsSection
                kernelSection
                securitySection
                escapeSection
                deviceSection
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle(L("Tweak"))
            .confirmationDialog("Delete and unapply all tweaks from the device?", isPresented: $confirmUnapply, titleVisibility: .visible) {
                Button("Unapply All Tweaks", role: .destructive) { model.unapplyAllTweaks() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Restores every backup Plug made, removes custom icons, keypad artwork, wallpapers and status bar overrides, restores original fonts, clears tweak toggles and resprings. Imported IPAs, credentials and backups stay saved.")
            }
            .confirmationDialog(L("Are you sure you want to run Panic Restore?"), isPresented: $confirmPanic, titleVisibility: .visible) {
                Button(L("Panic Restore"), role: .destructive) { model.performPanicRestore() }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("Panic Restore restores backups, original icons, passcode artwork and removes installed wallpapers, then resprings."))
            }
        }
    }

    private func toolLink(_ tool: PlugTool) -> some View {
        NavigationLink {
            tool.destination()
        } label: {
            LabeledIcon(icon: tool.icon, title: L(tool.title), tint: tool.tint)
        }
        .swipeActions(edge: .leading) {
            Button {
                model.toggleFavorite(tool.id)
            } label: {
                Label(model.isFavorite(tool.id) ? "Unpin" : "Pin", systemImage: "pin")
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
        Section {
            ForEach([PlugTool.liquidGlass, .iconThemer, .passcodeTheme, .liveWallpapers, .welcomeWidget, .statusBar, .homePreview, .animationsFonts, .dylibs]) { tool in
                toolLink(tool)
            }
        } header: {
            Text(L("Appearance"))
        } footer: {
            Text("Liquid Glass preference keys, WebClip icon themes, passcode keypad themes (.passthm), PosterBoard live wallpapers (.tendies) and status bar preferences.")
        }
    }

    private var sideloadSection: some View {
        Section {
            ForEach([PlugTool.sideload, .multi]) { tool in
                toolLink(tool)
            }
        } header: {
            Text("Sideloading")
        } footer: {
            Text("Built-in IPA signing with a certificate or Apple ID, local OTA installation, and Multi: up to 10 signed app slots with separate containers.")
        }
    }

    private var moreToolsSection: some View {
        Section {
            ForEach([PlugTool.badges, .callTones, .carPlay, .restrictions, .cleaner, .resolution, .videoWallpapers, .systemActions]) { tool in
                toolLink(tool)
            }
        } header: {
            Text("More Tools")
        } footer: {
            Text("Badges, call recording tones, CarPlay wallpapers, configuration restrictions, cache cleaner, render resolution, video wallpapers and system actions ported from Facet and Samae.")
        }
    }

    private var systemSection: some View {
        Section {
            ForEach([PlugTool.mobileGestalt, .springboard, .extras, .customKeys]) { tool in
                toolLink(tool)
            }
        } header: {
            Text(L("System Tweaks"))
        } footer: {
            Text("MobileGestalt CacheExtra presets, SpringBoard recipes and preferences, and custom preference keys.")
        }
    }

    private var kernelSection: some View {
        Section {
            toolLink(.terminus)
            toolLink(.remotecall)
        } header: {
            Text("Kernel & SpringBoard")
        } footer: {
            Text("Terminus ANE kernel read/write for iOS 27.0–27.2.1. Static profiles are used when present; otherwise the exact-build kernelcache is downloaded and KPF derives the device profile and offsets automatically.")
        }
    }

    private var securitySection: some View {
        Section {
            ForEach([PlugTool.certificateLists, .themePacks, .preflight, .backupCenter, .settings]) { tool in
                toolLink(tool)
            }
            Button {
                model.showEscapeSheet = true
            } label: {
                LabeledIcon(icon: "lock.open.fill", title: L("Escape Chain"), tint: Plug.orange)
            }
            .buttonStyle(.plain)
        } header: {
            Text(L("Security"))
        } footer: {
            Text("KAMUI, worse_query, hotd0g, AirLift and FaceTime/TCC. Each route reports its real status for \(IOSRuntime.version.displayVersionWithBuild).")
        }
    }

    private var escapeSection: some View {
        Section {
            Button {
                model.showEscapeSheet = true
            } label: {
                LabeledIcon(icon: "lock.open.fill", title: model.escapeActive ? "Escape active · \(model.escapeProvider)" : L("Enable Escape"), tint: Plug.orange)
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                confirmUnapply = true
            } label: {
                LabeledIcon(icon: "trash.fill", title: "Unapply All Tweaks", tint: Plug.red)
            }
            .buttonStyle(.plain)
            .disabled(model.busy || model.panicBusy)

            Button(role: .destructive) {
                confirmPanic = true
            } label: {
                LabeledIcon(icon: "exclamationmark.triangle.fill", title: L("Panic Restore"), tint: Plug.red)
            }
            .buttonStyle(.plain)
            .disabled(model.busy || model.panicBusy)
        } header: {
            Text(L("Emergency"))
        } footer: {
            Text("Unapply All Tweaks restores every Plug backup, removes icons, keypad artwork, wallpapers and status bar overrides, restores fonts, clears tweak toggles and resprings. Panic Restore is the faster emergency reset.")
        }
    }

    private var deviceSection: some View {
        Section {
            Button {
                model.showLog = true
            } label: {
                LabeledIcon(icon: "terminal.fill", title: L("Log"), tint: .gray)
            }
            .buttonStyle(.plain)

            Button {
                model.respring()
            } label: {
                LabeledIcon(icon: "arrow.clockwise", title: L("Respring SpringBoard"), tint: Plug.red)
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 10) {
                if model.busy || model.panicBusy { ProgressView() }
                Text(model.lastMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text(L("Device"))
        }
    }
}

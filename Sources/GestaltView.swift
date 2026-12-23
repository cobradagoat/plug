import SwiftUI

struct GestaltView: View {
    @EnvironmentObject private var model: PlugModel
    @AppStorage("autoRespring") private var autoRespring = true
    @State private var selections: [GestaltTweak: Bool] = [:]

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Button("Apply MobileGestalt") {
                        model.applyGestalt(selections, respring: autoRespring)
                    }
                    .buttonStyle(TintedButton(color: Plug.purple, fullwidth: true))
                    .disabled(model.busy || !model.escapeActive)
                    .opacity(model.busy || !model.escapeActive ? 0.55 : 1)

                    InfoButton(
                        title: "MobileGestalt",
                        message: "Edits CacheExtra keys in com.apple.MobileGestalt.plist through the active escape lease. Each key change is backed up and needs a respring to take effect."
                    )
                }

                Toggle("Auto respring after apply", isOn: $autoRespring)
                    .tint(Plug.accent)
            } header: {
                Label("Apply", systemImage: "slider.horizontal.3")
            } footer: {
                Text("Access order: worse_query App Group grant → hotd0g grant → KAMUI escape fallback. Direct writes go to /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist, are backed up under Documents/PlugBackups, and are read back byte-for-byte.")
            }

            Section {
                ForEach(GestaltTweak.allCases) { tweak in
                    Toggle(isOn: binding(for: tweak)) {
                        HStack(alignment: .top, spacing: 11) {
                            Image(systemName: tweak.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Plug.purple)
                                .frame(width: 26, height: 26)
                                .background(Plug.purple.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tweak.title)
                                    .font(.system(size: 15, weight: .medium))
                                Text(tweak.detail)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .tint(Plug.accent)
                }
            } header: {
                Label("CacheExtra", systemImage: "switch.2")
            } footer: {
                Text("Dynamic Island sets YlEtTtHlNesRBMal1CqRaA = true and ArtworkDeviceSubType = 2556. Turning a tweak off removes its key (Disable Parallax restores UIParallaxCapability = true). Some keys need a userspace reboot rather than a respring.")
            }

            Section {
                HStack(alignment: .top, spacing: 10) {
                    if model.busy { ProgressView().tint(Plug.accent) }
                    Text(model.lastMessage)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("MobileGestalt")
        .onAppear(perform: loadDefaults)
    }

    private func loadDefaults() {
        var saved: [GestaltTweak: Bool] = [:]
        for tweak in GestaltTweak.allCases {
            saved[tweak] = UserDefaults.standard.bool(forKey: "gestalt_\(tweak.rawValue)")
        }
        selections = saved
    }

    private func binding(for tweak: GestaltTweak) -> Binding<Bool> {
        Binding(
            get: { selections[tweak] ?? false },
            set: { next in
                selections[tweak] = next
                UserDefaults.standard.set(next, forKey: "gestalt_\(tweak.rawValue)")
            }
        )
    }
}

import SwiftUI

struct StatusBarView: View {
    @EnvironmentObject private var model: PlugModel
    @AppStorage("autoRespring") private var autoRespring = true
    @State private var selections: [StatusBarTweak: Bool] = [:]

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Button("Apply Status Bar") {
                        model.applyStatusBarTweaks(selections, respring: autoRespring)
                    }
                    .buttonStyle(TintedButton(color: Plug.blue, fullwidth: true))
                    .disabled(model.busy || !model.escapeActive)

                    InfoButton(
                        title: "Status Bar",
                        message: "Writes SpringBoard and GlobalPreferences keys through the active escape lease. Changes are backed up and need a respring to appear."
                    )
                }
                Toggle("Auto respring after apply", isOn: $autoRespring)
                    .tint(Plug.accent)
            } header: {
                Label("Apply", systemImage: "battery.75percent")
            } footer: {
                Text("Uses the escape lease on \(IOSRuntime.version.displayVersionWithBuild). Unsupported iOS versions are blocked by runtime gating; every write reports its real result in the log.")
            }

            Section {
                HStack(spacing: 8) {
                    presetButton("Minimal") { [:] }
                    presetButton("Nerd Stats") {
                        [.singleTapControlCenter: true, .showRSSI: true, .showBuildVersion: true, .showClockSeconds: true]
                    }
                    presetButton("Battery Pro") {
                        [.showBatteryPercentage: true, .showRSSI: true, .freezeClockSecondHand: true, .singleTapControlCenter: true]
                    }
                }
            } header: {
                Text("Presets")
            } footer: {
                Text("Sets the toggles above and applies them immediately.")
            }

            Section {
                ForEach(StatusBarTweak.allCases) { tweak in
                    Toggle(isOn: binding(tweak)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tweak.title)
                            Text(tweak.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Plug.accent)
                }
            } header: {
                Label("Status Bar Tweaks", systemImage: "switch.2")
            } footer: {
                Text("Some keys are best-effort and may vary by iOS build. Single-tap Control Center and battery percentage are the most reliable on iOS 27.")
            }

            Section {
                NavigationLink {
                    StatusBarOverridesView()
                } label: {
                    LabeledIcon(icon: "antenna.radiowaves.left.and.right", title: "Carrier & Status Overrides", tint: Plug.orange)
                }
            } header: {
                Text("Advanced")
            } footer: {
                Text("Override carrier names, status bar text, battery/Wi-Fi values and hide status icons via StatusBarOverrides.archive.")
            }

            Section("Status") {
                HStack(alignment: .top, spacing: 10) {
                    if model.busy { ProgressView() }
                    Text(model.lastMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Status Bar")
        .onAppear(perform: load)
    }

    private func presetButton(_ title: String, _ values: @escaping () -> [StatusBarTweak: Bool]) -> some View {
        Button(title) {
            let selected = values()
            selections = selected
            for tweak in StatusBarTweak.allCases {
                UserDefaults.standard.set(selected[tweak] ?? false, forKey: "statusbar_\(tweak.rawValue)")
            }
            model.applyStatusBarTweaks(selected, respring: autoRespring)
        }
        .font(.caption.weight(.semibold))
        .buttonStyle(.bordered)
        .controlSize(.small)
        .frame(maxWidth: .infinity)
        .disabled(model.busy || !model.escapeActive)
    }

    private func load() {
        var out: [StatusBarTweak: Bool] = [:]
        for tweak in StatusBarTweak.allCases {
            out[tweak] = UserDefaults.standard.bool(forKey: "statusbar_\(tweak.rawValue)")
        }
        selections = out
    }

    private func binding(_ tweak: StatusBarTweak) -> Binding<Bool> {
        Binding(
            get: { selections[tweak] ?? false },
            set: { next in
                selections[tweak] = next
                UserDefaults.standard.set(next, forKey: "statusbar_\(tweak.rawValue)")
            }
        )
    }
}

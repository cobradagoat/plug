import SwiftUI

struct SpringboardToolsView: View {
    @EnvironmentObject private var model: PlugModel
    @AppStorage("autoRespring") private var autoRespring = true

    @State private var selections: [SpringboardTweak: Bool] = [:]
    @State private var prefs: [SpringboardPref: Bool] = [:]

    private let columns = [
        GridItem(.adaptive(minimum: 140), spacing: 10),
    ]

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Button("Apply") {
                        model.applyHomeTweaks(springboard: selections, prefs: prefs, respring: autoRespring)
                    }
                    .buttonStyle(TintedButton(color: Plug.blue, fullwidth: true))
                    .disabled(model.busy || !model.escapeActive)
                    .opacity(model.busy || !model.escapeActive ? 0.55 : 1)

                    InfoButton(
                        title: "SpringBoard Tools",
                        message: "Corrupts the selected material recipes so SpringBoard drops the dock, home bar, folder backgrounds and blurs. Unselected recipes with a backup are restored from the saved backup."
                    )
                }
            }

            Section {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(SpringboardTweak.allCases) { tweak in
                        SpringboardCard(tweak: tweak,
                                        isOn: selections[tweak] ?? false,
                                        supported: tweak.isSupportedOnThisOS) {
                            toggle(tweak)
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            } header: {
                Label("Visual Tweaks", systemImage: "square.grid.2x2.fill")
            } footer: {
                Text(springboardFooter)
            }

            Section {
                ForEach(SpringboardPref.allCases) { pref in
                    Toggle(isOn: prefBinding(pref)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pref.title)
                            Text(pref.detail)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .tint(Plug.accent)
                }
            } header: {
                Label("Preferences", systemImage: "gearshape.2.fill")
            } footer: {
                Text("Writes SpringBoard and .GlobalPreferences keys through the active escape lease or Terminus sandbox tokens (grant them on the Terminus KRW screen). Respring after applying.")
            }

            Section {
                Toggle("Auto respring after apply", isOn: $autoRespring)
                    .tint(Plug.accent)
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
        .navigationTitle("SpringBoard Tools")
        .onAppear(perform: loadDefaults)
    }

    private var springboardFooter: String {
        if SpringboardTweak.dock.isSupportedOnThisOS {
            return "Targets live under /System/Library/PrivateFrameworks. If the sealed system volume refuses the write, the log reports the exact path and errno."
        }
        return "Legacy on this iOS. lara caps these recipes at iOS 18.9 (Home Bar and App Switcher at 26.0). iOS 26+ uses Liquid Glass views (SBHomeScreenMaterialView / SBHMultiplexingWrapperGlassBackgroundView) for the dock, so the old materialrecipe cards are marked Legacy and skipped."
    }

    private func loadDefaults() {
        var sb: [SpringboardTweak: Bool] = [:]
        for tweak in SpringboardTweak.allCases {
            sb[tweak] = tweak.isSupportedOnThisOS ? UserDefaults.standard.bool(forKey: tweak.defaultsKey) : false
        }
        selections = sb

        var pr: [SpringboardPref: Bool] = [:]
        for pref in SpringboardPref.allCases {
            pr[pref] = UserDefaults.standard.bool(forKey: pref.defaultsKey)
        }
        prefs = pr
    }

    private func toggle(_ tweak: SpringboardTweak) {
        guard tweak.isSupportedOnThisOS else { return }
        let next = !(selections[tweak] ?? false)
        selections[tweak] = next
        UserDefaults.standard.set(next, forKey: tweak.defaultsKey)
    }

    private func prefBinding(_ pref: SpringboardPref) -> Binding<Bool> {
        Binding(
            get: { prefs[pref] ?? false },
            set: { next in
                prefs[pref] = next
                UserDefaults.standard.set(next, forKey: pref.defaultsKey)
            }
        )
    }
}

private struct SpringboardCard: View {
    let tweak: SpringboardTweak
    let isOn: Bool
    let supported: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: supported ? tweak.icon : "xmark.circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(supported ? (isOn ? .white : Plug.blue) : .secondary)
                    .frame(width: 44, height: 44)
                    .background(supported ? (isOn ? Plug.accent : Plug.blue.opacity(0.13)) : Color(uiColor: .tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Text(tweak.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(supported ? Plug.label : .secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)

                Text(supported ? (isOn ? "Hidden" : "Visible") : "Legacy")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(supported ? (isOn ? Plug.accent : .secondary) : .secondary)

                Image(systemName: supported ? (isOn ? "checkmark.circle.fill" : "circle") : "lock.slash")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(supported ? (isOn ? Plug.accent : Color(uiColor: .tertiaryLabel)) : Color(uiColor: .tertiaryLabel))
            }
            .frame(maxWidth: .infinity, minHeight: 134)
            .padding(10)
            .background(supported ? (isOn ? Plug.accent.opacity(0.10) : Plug.blue.opacity(0.05)) : Color(uiColor: .tertiarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(supported && isOn ? Plug.accent.opacity(0.55) : Color.clear, lineWidth: 1.5)
            )
            .opacity(supported ? 1 : 0.65)
        }
        .buttonStyle(.plain)
        .disabled(!supported)
    }
}

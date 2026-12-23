import SwiftUI

struct PresetDryRunView: View {
    let preset: PlugPreset

    private var springboardTweaks: [SpringboardTweak] {
        SpringboardTweak.allCases.filter { preset.springboard[$0] == true }
    }
    private var prefs: [SpringboardPref] {
        SpringboardPref.allCases.filter { preset.prefs[$0] == true }
    }
    private var gestalt: [GestaltTweak] {
        GestaltTweak.allCases.filter { preset.gestalt[$0] == true }
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Preset", value: preset.title)
                LabeledContent("Respring", value: preset.respring ? "Requested" : "No")
                LabeledContent("Clear certificate lists", value: preset.clearBlacklists ? "Yes" : "No")
            } header: {
                Text("Summary")
            } footer: {
                Text("Dry run only — nothing is written from this screen.")
            }

            if !springboardTweaks.isEmpty {
                Section("SpringBoard material recipes") {
                    ForEach(springboardTweaks) { tweak in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(tweak.title).font(.subheadline.weight(.medium))
                                Spacer()
                                if !tweak.isSupportedOnThisOS {
                                    Text("Legacy").font(.caption2).foregroundStyle(Plug.orange)
                                }
                            }
                            ForEach(tweak.paths, id: \.self) { path in
                                Text(path)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }

            if !prefs.isEmpty {
                Section("SpringBoard preferences") {
                    ForEach(prefs) { pref in
                        Text(pref.rawValue).font(.caption.monospaced())
                    }
                    Text("/var/mobile/Library/Preferences/com.apple.springboard.plist")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            if !gestalt.isEmpty {
                Section("MobileGestalt CacheExtra") {
                    ForEach(gestalt) { tweak in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tweak.title).font(.subheadline.weight(.medium))
                            ForEach(tweak.enableActions, id: \.path) { action in
                                Text("\(action.path) = \(String(describing: action.value))")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text("/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            if preset.clearBlacklists {
                Section("Certificate lists") {
                    ForEach(PlugModel.blacklistPaths, id: \.path) { item in
                        Text(item.path)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Preview Changes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

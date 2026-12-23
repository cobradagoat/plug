import SwiftUI

struct ExploreView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            List {
                if !IOSRuntime.mdcLeaseAvailable {
                    Section {
                        Label("Presets are blocked on \(IOSRuntime.versionLabel): every sandbox escape they use is patched on this iOS version.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(Plug.red)
                    }
                }

                Section {
                    ForEach(PlugPreset.builtIn) { preset in
                        presetRow(preset)
                    }
                } header: {
                    Text("Built-in Presets")
                } footer: {
                    Text("Each preset runs through the same escape primitives as the individual toggles and writes only the keys listed above.")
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
            .navigationTitle("Presets")
        }
    }

    private func presetRow(_ preset: PlugPreset) -> some View {
        let tint = Color(hex: preset.tintHex)
        let blocked = !IOSRuntime.mdcLeaseAvailable
        let legacyCount = preset.springboard.filter { $0.value && !$0.key.isSupportedOnThisOS }.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 11) {
                PlugIconTile(icon: preset.icon, tint: tint, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(preset.title)
                            .font(.headline)
                        if legacyCount > 0 {
                            Text("\(legacyCount) legacy")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Plug.orange)
                        }
                    }
                    Text(preset.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if !preset.bullets.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(preset.bullets, id: \.self) { bullet in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(tint)
                                .padding(.top, 2)
                            Text(bullet)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.leading, 2)
            }

            NavigationLink {
                PresetDryRunView(preset: preset)
            } label: {
                Label("Preview Changes", systemImage: "doc.text.magnifyingglass")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                guard !blocked else { return }
                if model.escapeActive {
                    model.applyPreset(preset)
                } else {
                    model.showEscapeSheet = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: blocked ? "nosign" : (model.escapeActive ? "play.fill" : "lock.open.fill"))
                    Text(blocked ? "Blocked on \(IOSRuntime.versionLabel)"
                          : (model.escapeActive ? "Apply Preset" : "Enable Escape First"))
                }
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(blocked ? .gray : tint)
            .controlSize(.small)
            .disabled(model.busy || blocked)
        }
        .padding(.vertical, 3)
    }
}

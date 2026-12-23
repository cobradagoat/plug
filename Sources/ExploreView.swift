import SwiftUI

struct ExploreView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(PlugPreset.builtIn) { preset in
                        presetRow(preset)
                    }
                } header: {
                    Text("Built-in Presets")
                } footer: {
                    Text("Each preset runs through the same MDC/escape primitives as the individual toggles. Presets write only the keys listed in the row.")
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
            .navigationTitle("Presets")
        }
    }

    private func presetRow(_ preset: PlugPreset) -> some View {
        let tint = Color(hex: preset.tintHex)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: preset.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 38, height: 38)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.title)
                        .font(.system(size: 16, weight: .semibold))
                    Text(preset.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if !preset.bullets.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(preset.bullets, id: \.self) { bullet in
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(tint)
                            Text(bullet)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.leading, 4)
            }

            Button {
                if model.escapeActive {
                    model.applyPreset(preset)
                } else {
                    model.showEscapeSheet = true
                }
            } label: {
                Label(model.escapeActive ? "Apply Preset" : "Enable MDC First",
                      systemImage: model.escapeActive ? "play.fill" : "lock.open.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Plug.accent)
            .controlSize(.small)
            .disabled(model.busy)
        }
        .padding(.vertical, 4)
    }
}

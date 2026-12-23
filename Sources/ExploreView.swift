import SwiftUI

struct ExploreView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        NavigationStack {
            ZStack {
                PlugBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        if !IOSRuntime.mdcLeaseAvailable {
                            blockedBanner
                        }
                        ForEach(PlugPreset.builtIn) { preset in
                            presetCard(preset)
                        }
                        statusCard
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
                Text("PRESETS")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .tracking(2)
                Text("One-tap chains · checked against \(IOSRuntime.versionLabel)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
            }
            Spacer()
            PlugChip(text: "\(PlugPreset.builtIn.count) BUILT-IN", color: Plug.cyan)
        }
        .padding(.top, 4)
    }

    private var blockedBanner: some View {
        PlugCard {
            HStack(alignment: .top, spacing: 11) {
                PlugIconTile(icon: "exclamationmark.triangle.fill", tint: Plug.red, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Presets blocked on \(IOSRuntime.versionLabel)")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Every sandbox escape required by these presets is patched on this iOS version.")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func presetCard(_ preset: PlugPreset) -> some View {
        let tint = Color(hex: preset.tintHex)
        let blocked = !IOSRuntime.mdcLeaseAvailable
        let legacyCount = preset.springboard.filter { $0.value && !$0.key.isSupportedOnThisOS }.count
        return PlugCard {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 12) {
                    PlugIconTile(icon: preset.icon, tint: tint, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Text(preset.title)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                            if legacyCount > 0 {
                                PlugChip(text: "\(legacyCount) legacy", color: Plug.orange)
                            }
                        }
                        Text(preset.tagline)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Plug.secondaryLabel)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                if !preset.bullets.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(preset.bullets, id: \.self) { bullet in
                            HStack(alignment: .top, spacing: 7) {
                                Circle()
                                    .fill(tint)
                                    .frame(width: 4, height: 4)
                                    .padding(.top, 5)
                                Text(bullet)
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Plug.secondaryLabel)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                Button {
                    if !IOSRuntime.mdcLeaseAvailable {
                        return
                    }
                    if model.escapeActive {
                        model.applyPreset(preset)
                    } else {
                        model.showEscapeSheet = true
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: blocked ? "nosign" : (model.escapeActive ? "play.fill" : "lock.open.fill"))
                        Text(blocked ? "Blocked on \(IOSRuntime.versionLabel)"
                              : (model.escapeActive ? "Apply Preset" : "Enable Escape First"))
                    }
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(tint.opacity(blocked ? 0.08 : 0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(blocked ? 0.16 : 0.34), lineWidth: 1))
                    .foregroundStyle(blocked ? Plug.red : tint)
                }
                .buttonStyle(.plain)
                .disabled(model.busy || blocked)
            }
        }
    }

    private var statusCard: some View {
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

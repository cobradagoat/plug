import SwiftUI

struct EscapeSheet: View {
    @EnvironmentObject private var model: PlugModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PlugBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        runtimeCard
                        statusCard
                        providerSection
                        actions
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("MDC Escape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(Plug.accent)
                }
            }
        }
    }

    private var runtimeCard: some View {
        PlugCard {
            HStack(alignment: .top, spacing: 12) {
                PlugIconTile(icon: "iphone.gen3", tint: Plug.accent, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(IOSRuntime.version.displayVersionWithBuild)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                    Text("\(IOSRuntime.version.deviceModel) · gating enabled")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                    Text("Providers patched on this iOS version are disabled and skipped by Auto.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var statusCard: some View {
        PlugCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    PlugStatusDot(on: model.escapeActive)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.escapeActive ? "MDC active" : (model.escapeBusy ? "Opening…" : "MDC offline"))
                            .font(.system(size: 15, weight: .semibold))
                        Text(model.escapeActive ? "provider: \(model.escapeProvider)" : "no escape lease")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Plug.secondaryLabel)
                    }
                    Spacer()
                    if model.escapeBusy { ProgressView().tint(Plug.accent) }
                }

                HStack(spacing: 8) {
                    flagPill("FaceTime", on: model.faceTimeEscaped, support: IOSRuntime.faceTimeSupport, tint: Plug.blue)
                    flagPill("TCC", on: model.tccEscaped, support: IOSRuntime.tccSupport, tint: Plug.purple)
                    flagPill("KAMUI", on: model.kamuiEscaped, support: IOSRuntime.kamuiSupport, tint: Plug.accent)
                }

                if !model.escapeError.isEmpty {
                    Text(model.escapeError)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.red)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Plug.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private func flagPill(_ title: String, on: Bool, support: SupportLevel, tint: Color) -> some View {
        let live = support.isAvailable
        return HStack(spacing: 5) {
            Circle()
                .fill(on ? tint : (live ? Color(uiColor: .tertiaryLabel) : Plug.red.opacity(0.65)))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(on ? .primary : (live ? Plug.secondaryLabel : Plug.red))
                .strikethrough(!live, color: Plug.red.opacity(0.5))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlugSectionHeader(title: "Provider", detail: "AUTO SKIPS PATCHED")
            VStack(spacing: 10) {
                ForEach(PlugEscapeChoice.allCases) { choice in
                    providerRow(choice)
                }
            }
            Text("Auto runs only the mechanisms that are live on \(IOSRuntime.versionLabel). A race that does not confirm still falls through to KAMUI instead of faking success.")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Plug.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func providerRow(_ choice: PlugEscapeChoice) -> some View {
        let support = choice.support
        let available = support.isAvailable
        let selected = model.preferredEscape == choice
        return Button {
            model.setPreferredEscape(choice)
        } label: {
            HStack(alignment: .top, spacing: 11) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(choice.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(available ? Plug.label : Plug.red.opacity(0.9))
                        SupportBadge(level: support)
                    }
                    Text(choice.detail)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                    if let why = support.reason {
                        Text(why)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Plug.red.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? Plug.accent : Color(uiColor: .tertiaryLabel))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(selected ? Plug.accent.opacity(0.10) : Color(hex: 0x101622))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? Plug.accent.opacity(0.55) : Plug.border, lineWidth: 1)
            )
            .opacity(available ? 1 : 0.7)
        }
        .buttonStyle(.plain)
        .disabled(!available || model.escapeBusy)
    }

    @ViewBuilder
    private var actions: some View {
        if model.escapeBusy {
            PlugCard {
                HStack(spacing: 10) {
                    ProgressView().tint(Plug.accent)
                    Text("Opening MDC…")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                }
            }
        } else {
            VStack(spacing: 10) {
                Button(model.escapeActive ? "Reopen MDC" : "Open MDC") {
                    model.openEscape(model.preferredEscape)
                }
                .buttonStyle(TintedButton(color: Plug.accent, fullwidth: true))
                .disabled(!model.preferredEscape.isAvailableOnThisOS || !IOSRuntime.mdcLeaseAvailable)

                if model.escapeActive {
                    Button("Close Escape") {
                        model.closeEscape()
                    }
                    .buttonStyle(TintedButton(color: Plug.red, fullwidth: true))
                }

                Text("Keep the app-group entitlement (group.com.c0br4.plug) when re-signing, or KAMUI's class-7 strategy cannot resolve its container.")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

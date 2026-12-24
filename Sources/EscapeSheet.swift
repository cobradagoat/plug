import SwiftUI

struct EscapeSheet: View {
    @EnvironmentObject private var model: PlugModel
    @ObservedObject private var amfi = AMFIStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                runtimeSection
                statusSection
                providerSection
                actionSection
                experimentalSection
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("Escape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var runtimeSection: some View {
        Section {
            LabeledContent("iOS", value: IOSRuntime.version.displayVersionWithBuild)
            LabeledContent("Device", value: IOSRuntime.version.deviceModel.isEmpty ? "iPhone" : IOSRuntime.version.deviceModel)
        } header: {
            Text("Runtime")
        } footer: {
            Text("Providers patched on this iOS version are disabled and skipped by Auto.")
        }
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 10) {
                PlugStatusDot(on: model.escapeActive)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.escapeActive ? "Escape active" : (model.escapeBusy ? "Opening…" : "Escape offline"))
                        .font(.subheadline.weight(.medium))
                    Text(model.escapeActive ? "provider: \(model.escapeProvider)" : "no escape lease")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.escapeBusy { ProgressView() }
            }

            flagRow("FaceTime race", on: model.faceTimeEscaped, support: IOSRuntime.faceTimeSupport)
            flagRow("TCC race", on: model.tccEscaped, support: IOSRuntime.tccSupport)
            flagRow("KAMUI class-7", on: model.kamuiEscaped, support: IOSRuntime.kamuiSupport)

            if !model.escapeError.isEmpty {
                Text(model.escapeError)
                    .font(.caption)
                    .foregroundStyle(Plug.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Escape Status")
        }
    }

    private func flagRow(_ title: String, on: Bool, support: SupportLevel) -> some View {
        HStack {
            Text(title)
            Spacer()
            if !support.isAvailable {
                Text("Patched")
                    .font(.caption)
                    .foregroundStyle(Plug.red)
            } else {
                Text(on ? "Confirmed" : "Not confirmed")
                    .font(.caption)
                    .foregroundStyle(on ? Plug.green : .secondary)
            }
        }
    }

    private var providerSection: some View {
        Section {
            ForEach(PlugEscapeChoice.allCases) { choice in
                choiceRow(choice)
            }
        } header: {
            Text("Provider")
        } footer: {
            Text("Auto runs only the mechanisms that are live on \(IOSRuntime.versionLabel). A race that does not confirm falls through to KAMUI instead of faking success.")
        }
    }

    private func choiceRow(_ choice: PlugEscapeChoice) -> some View {
        let support = choice.support
        let available = support.isAvailable
        let selected = model.preferredEscape == choice
        return Button {
            model.setPreferredEscape(choice)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(choice.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(available ? Plug.label : Plug.secondaryLabel)
                        if !available {
                            Text(support.label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Plug.red)
                        }
                    }
                    Text(choice.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let why = support.reason {
                        Text(why)
                            .font(.caption2)
                            .foregroundStyle(Plug.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Plug.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available || model.escapeBusy)
    }

    private var experimentalSection: some View {
        Section {
            NavigationLink {
                AMFIExperimentalView()
            } label: {
                HStack(spacing: 10) {
                    LabeledIcon(icon: "bolt.shield.fill", title: "AMFI Diagnostics (Experimental)", tint: Plug.orange)
                    Spacer(minLength: 0)
                    if amfi.elevated {
                        PlugChip(text: "BYPASS", color: Plug.green)
                    } else if amfi.result?.devSignedOnly == true {
                        PlugChip(text: "DEV", color: Plug.orange)
                    }
                }
            }
            if let result = amfi.result {
                Text("\(result.verdictText) · cs_flags \(result.flagsHexAfter)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Experimental")
        } footer: {
            Text("CVE-2026-132369 code-signing probe with readback verification. Patched on iOS 27.1 and later; never assumes KAMUI escape means AMFI elevation.")
        }
    }

    private var actionSection: some View {
        Section {
            if model.escapeBusy {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Opening escape…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Button(model.escapeActive ? "Reopen Escape" : "Open Escape") {
                    model.openEscape(model.preferredEscape)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.preferredEscape.isAvailableOnThisOS || !IOSRuntime.mdcLeaseAvailable)

                if model.escapeActive {
                    Button("Close Escape", role: .destructive) {
                        model.closeEscape()
                    }
                }
            }
        } footer: {
            Text("Keep the app-group entitlement (group.com.c0br4.plug) when re-signing, or KAMUI's class-7 strategy cannot resolve its container.")
        }
    }
}

import SwiftUI

struct EscapeSheet: View {
    @EnvironmentObject private var model: PlugModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        PlugStatusDot(on: model.escapeActive)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.escapeActive ? "MDC active" : "MDC offline")
                                .font(.system(size: 15, weight: .semibold))
                            Text(model.escapeActive ? "provider: \(model.escapeProvider)" : (model.escapeBusy ? "opening…" : "no escape lease"))
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if model.escapeBusy { ProgressView().tint(Plug.accent) }
                    }

                    flagRow("FaceTime race", model.faceTimeEscaped, Plug.blue)
                    flagRow("TCC race", model.tccEscaped, Plug.purple)
                    flagRow("KAMUI class-7", model.kamuiEscaped, Plug.accent)

                    if !model.escapeError.isEmpty {
                        Text(model.escapeError)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(Plug.red)
                            .textSelection(.enabled)
                    }
                } header: {
                    Label("MDC Status", systemImage: "lock.open.fill")
                }

                Section {
                    ForEach(PlugEscapeChoice.allCases) { choice in
                        Button {
                            model.setPreferredEscape(choice)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(choice.title)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(Plug.label)
                                    Text(choice.detail)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                                if model.preferredEscape == choice {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(Plug.accent)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Label("Provider", systemImage: "wand.and.stars")
                } footer: {
                    Text("Auto tries the FaceTime race, then the TCC race, then KAMUI's class-7 sandbox extension. A race that does not confirm falls through to KAMUI instead of faking success.")
                }

                Section {
                    if model.escapeBusy {
                        HStack(spacing: 10) {
                            ProgressView().tint(Plug.accent)
                            Text("Opening MDC…")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    } else {
                        Button(model.escapeActive ? "Reopen MDC" : "Open MDC") {
                            model.openEscape(model.preferredEscape)
                        }
                        .buttonStyle(TintedButton(color: Plug.accent, fullwidth: true))

                        if model.escapeActive {
                            Button("Close Escape") {
                                model.closeEscape()
                            }
                            .buttonStyle(TintedButton(color: Plug.red, fullwidth: true))
                        }
                    }
                } footer: {
                    Text("Keep the app-group entitlement (group.com.c0br4.plug) when re-signing, or KAMUI's class-7 strategy cannot resolve its container.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("MDC Escape")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(Plug.accent)
                }
            }
        }
        
    }

    private func flagRow(_ title: String, _ on: Bool, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(on ? color : Color(uiColor: .tertiaryLabel))
                .frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 14, weight: .medium))
            Spacer()
            Text(on ? "confirmed" : "not confirmed")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(on ? color : .secondary)
        }
    }
}

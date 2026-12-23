import SwiftUI

struct BlacklistView: View {
    @EnvironmentObject private var model: PlugModel

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("Check") {
                            model.refreshBlacklistStatus()
                        }
                        .buttonStyle(TintedButton(color: Plug.blue, fullwidth: true))
                        .disabled(model.blacklistBusy)

                        Button("Restore") {
                            model.restoreBlacklists()
                        }
                        .buttonStyle(TintedButton(color: Plug.green, fullwidth: true))
                        .disabled(!model.canEditBlacklists || model.blacklistBusy)
                        .opacity(!model.canEditBlacklists || model.blacklistBusy ? 0.55 : 1)
                    }

                    Button("Clear Certificate Blacklists") {
                        model.clearBlacklists()
                    }
                    .buttonStyle(TintedButton(color: Plug.orange, fullwidth: true))
                    .disabled(!model.canEditBlacklists || model.blacklistBusy)
                    .opacity(!model.canEditBlacklists || model.blacklistBusy ? 0.55 : 1)

                    HStack(spacing: 8) {
                        if model.blacklistBusy { ProgressView().tint(Plug.accent) }
                        Text(model.blacklistMessage)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 2)
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            } header: {
                Label("Whitelist Preset", systemImage: "xmark.seal.fill")
            } footer: {
                Text("Writes the three MobileIdentityData plists as empty XML plists. Existing files get a local backup and (when possible) a fixed-size page overwrite; missing files are created. KAMUI, hotd0g and AirLift are all tried, so absent files no longer block the preset.")
            }

            Section {
                if model.blacklistFiles.isEmpty {
                    Text("Open the escape lease or pair AirLift, then tap Check.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(model.blacklistFiles) { file in
                        blacklistRow(file)
                    }
                }
            } header: {
                Label("Files", systemImage: "doc.text.fill")
            } footer: {
                Text("iOS 26/27 note: misagent may also keep state in UserTrust.db. This preset writes only the three plists, creates empty ones when absent, and never touches UserTrust.db. NO ACCESS means the current escape cannot reach /private/var/db/MobileIdentityData; pair AirLift for the AirTraffic fallback.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Certificate Blacklists")
        .onAppear {
            model.refreshBlacklistStatus()
        }
    }

    private func blacklistRow(_ file: PlugBlacklistFile) -> some View {
        let present = file.exists
        let empty = file.empty
        let looksMissing = file.detail.localizedCaseInsensitiveContains("not present") ||
            file.detail.localizedCaseInsensitiveContains("No such file") ||
            file.detail.localizedCaseInsensitiveContains("ENOENT")
        let color: Color = !present ? (looksMissing ? .secondary : Plug.orange) : (empty ? Plug.green : Plug.orange)
        let label = !present ? (looksMissing ? "ABSENT" : "NO ACCESS") : (empty ? "EMPTY" : "PRESENT")

        return HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                Text(file.name)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                if present {
                    Text("\(file.size) bytes · backup \(file.backup ? "yes" : "no")")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                } else {
                    Text(file.detail.isEmpty ? "not found" : file.detail)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 4)

            Text(label)
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(color.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(.vertical, 2)
    }
}

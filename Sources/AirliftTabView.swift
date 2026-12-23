import SwiftUI

struct AirliftTabView: View {
    @StateObject private var flagsModel = LegacyFlagsModel()
    @StateObject private var pairing = PairingController()
    @ObservedObject private var logs = LogCenter.shared
    @Environment(\.openURL) private var openURL

    private var airliftAvailable: Bool { IOSRuntime.airliftSupport.isAvailable }

    var body: some View {
        NavigationStack {
            List {
                if !airliftAvailable { patchedBanner }
                introSection
                deviceSection
                if airliftAvailable {
                    presetsSection
                    legacySection
                }
                actionsSection
                supportSection
            }
            .listStyle(.insetGrouped)
            .plugScreenBackground()
            .navigationTitle("AirLift")
            .onAppear {
                flagsModel.refreshPairingState()
                flagsModel.refreshNetwork()
                flagsModel.refreshBackups()
            }
            .onChange(of: pairing.hasPairingFile) { _, _ in
                flagsModel.refreshPairingState()
            }
        }
        
        .environmentObject(flagsModel)
        .environmentObject(pairing)
        .environmentObject(logs)
    }

    private var patchedBanner: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                PlugIconTile(icon: "nosign", tint: Plug.red, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text("AirLift blocked on \(IOSRuntime.versionLabel)")
                            .font(.system(size: 15, weight: .semibold))
                        SupportBadge(level: IOSRuntime.airliftSupport)
                    }
                    Text(IOSRuntime.airliftSupport.reason ?? "AirTraffic / ATAirlock escape is patched on this iOS version.")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("FeatureFlags read/write and canary actions are disabled. Pairing and logs remain available for diagnostics.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Plug.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var introSection: some View {
        Section {
            HStack(spacing: 12) {
                Image("PlugMark")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("AirLift legacy toggles")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Pair this iPhone with itself, start the loopback VPN, then read and write FeatureFlags on device.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var deviceSection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: pairing.hasPairingFile ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(pairing.hasPairingFile ? Plug.green : Plug.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pairing.hasPairingFile ? "Pairing file ready" : "No pairing file")
                        .font(.system(size: 15, weight: .semibold))
                    Text(pairing.hasPairingFile
                         ? "\(pairing.pairingFileSize) bytes · \(pairing.pairedDeviceName ?? "device") · \(flagsModel.vpnUp ? "tunnel up" : "tunnel down")"
                         : "Open On-Device Pairing below, or import a pairing plist.")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
            }

            HStack {
                Text("Tunnel host")
                Spacer()
                TextField("10.7.0.1", text: $flagsModel.targetHost)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.numbersAndPunctuation)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .frame(maxWidth: 160)
                    .onSubmit { flagsModel.refreshNetwork() }
            }

            HStack(spacing: 14) {
                Label(flagsModel.vpnUp ? "VPN tunnel up" : "VPN tunnel down",
                      systemImage: flagsModel.vpnUp ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(flagsModel.vpnUp ? Plug.green : Plug.orange)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Label(flagsModel.wifiUp ? "Wi-Fi up" : "Wi-Fi down", systemImage: "wifi")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12, weight: .medium))
            }

            HStack(spacing: 10) {
                Button {
                    flagsModel.refreshNetwork()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)

                Spacer()

                Menu {
                    Button {
                        if let url = URL(string: "localdevvpn://") { openURL(url) }
                    } label: {
                        Label("LocalDevVPN", systemImage: "lock.shield")
                    }
                    Button {
                        if let url = URL(string: "stosvpn://") { openURL(url) }
                    } label: {
                        Label("SideStore VPN", systemImage: "network")
                    }
                } label: {
                    Label("Open VPN", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.borderedProminent)
                .tint(Plug.accent)
            }

            if !flagsModel.networkDetail.isEmpty {
                Text(flagsModel.networkDetail)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        } header: {
            Label("Pairing + VPN", systemImage: "link")
        } footer: {
            Text("AirLift dials RSD on port 49152. 127.0.0.1 is rejected by remotepairingdeviced; start LocalDevVPN or SideStore's WireGuard tunnel and use its host address, default 10.7.0.1.")
        }
    }

    private var presetsSection: some View {
        Section {
            ForEach(LegacyFlagsModel.presets) { preset in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(.system(size: 14, weight: .semibold))
                            Text(preset.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                    }
                    Button {
                        flagsModel.applyPreset(preset)
                    } label: {
                        Label("Apply one tap", systemImage: "bolt.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Plug.purple)
                    .controlSize(.small)
                    .disabled(!airliftAvailable || !pairing.hasPairingFile || flagsModel.isLoading || flagsModel.isWriting || flagsModel.isTesting)
                }
                .padding(.vertical, 3)
                .opacity(airliftAvailable ? 1 : 0.55)
            }
        } header: {
            Label("One-Tap FeatureFlags", systemImage: "bolt.fill")
        } footer: {
            Text("Reads Settings.plist (fallback Global.plist) automatically, applies the fixed flag set, and writes it back. If both reads fail it falls back to write-first. No manual flag hunting needed; the raw editor remains under Legacy Toggles.")
        }
    }

    private var legacySection: some View {
        Section {
            NavigationLink(destination: LegacyFlagsView()
                .environmentObject(flagsModel)
                .environmentObject(pairing)) {
                HStack(spacing: 12) {
                    Image(systemName: "switch.2")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Plug.purple)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Legacy Toggles")
                            .font(.system(size: 15, weight: .semibold))
                        Text("FeatureFlags · Settings.plist / Global.plist")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(!airliftAvailable)
            .opacity(airliftAvailable ? 1 : 0.5)

            NavigationLink(destination: AirliftPairingView()
                .environmentObject(pairing)
                .environmentObject(flagsModel)) {
                HStack(spacing: 12) {
                    Image(systemName: "person.badge.key.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Plug.blue)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("On-Device Pairing")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Bonjour RPPairing host · PIN in Developer Mode")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Label("Legacy Toggles", systemImage: "switch.2")
        }
    }

    private var actionsSection: some View {
        Section {
            Button {
                flagsModel.runCanary()
            } label: {
                LabeledIcon(icon: "checkmark.shield.fill", title: "Canary Test", tint: Plug.orange)
            }
            .buttonStyle(.plain)
            .disabled(!airliftAvailable || !pairing.hasPairingFile || flagsModel.isLoading || flagsModel.isWriting || flagsModel.isTesting)

            Button {
                flagsModel.respring()
            } label: {
                LabeledIcon(icon: "arrow.triangle.2.circlepath", title: "AirLift Respring", tint: Plug.red)
            }
            .buttonStyle(.plain)
            .disabled(!airliftAvailable || !pairing.hasPairingFile || flagsModel.isLoading || flagsModel.isWriting || flagsModel.isTesting)

            NavigationLink(destination: AirliftLogView().environmentObject(logs)) {
                LabeledIcon(icon: "terminal.fill", title: "AirLift Log", tint: Color(uiColor: .darkGray))
            }

            HStack(alignment: .top, spacing: 10) {
                if flagsModel.isLoading || flagsModel.isWriting || flagsModel.isTesting {
                    ProgressView().tint(Plug.accent)
                }
                Text(flagsModel.statusText)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let error = flagsModel.errorText, !error.isEmpty {
                Text(error)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Plug.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Label("Actions", systemImage: "bolt.fill")
        }
    }

    private var supportSection: some View {
        Section {
            Text("AirLift's AirTraffic / ATAirlock path is live on iOS 27.0 – 27.2 beta 2 and was fixed in iOS 27.2 beta 3. Detected: \(IOSRuntime.version.displayVersionWithBuild).")
            if let why = IOSRuntime.airliftSupport.reason {
                Text("Blocked on this device: \(why)")
                    .foregroundStyle(Plug.red)
            }
            Text("Open Apple Books once so the com.apple.atc sync path is ready.")
            Text("Read is a move-out / read-back / restore cycle and can fail on some builds. If Read fails for both plists, use Legacy Toggles → ⋯ → New empty plist or Import local plist, edit it, then Write. Write verification degrades to a warning when the read channel is unavailable.")
            Text("FeatureFlags targets: /private/var/preferences/FeatureFlags/Settings.plist and Global.plist. Backups live in Documents/PlugBackups.")
        } header: {
            Label("Support Window", systemImage: "info.circle")
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
    }
}

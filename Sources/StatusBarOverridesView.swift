import SwiftUI
import UIKit

struct StatusBarConfig {
    var carrierOn = false
    var carrier = ""
    var cellularType = 10
    var secondaryCarrierOn = false
    var secondaryCarrier = ""
    var timeOn = false
    var time = ""
    var batteryOn = false
    var battery = 100
    var gsmOn = false
    var gsmBars = 4
    var secondaryGsmOn = false
    var secondaryGsmBars = 4
    var wifiOn = false
    var wifiBars = 3
    var breadcrumbOn = false
    var breadcrumb = ""
    var hideVPN = false
    var hideLocation = false
    var hideRotationLock = false
    var hideAlarm = false
    var hideRingerSilence = false
    var hideQuietMode = false
    var hideBluetooth = false
    init() {}
}

struct StatusBarOverridesView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var carrierOn = false
    @State private var carrier = ""
    @State private var secondaryCarrierOn = false
    @State private var secondaryCarrier = ""
    @State private var timeOn = false
    @State private var time = ""
    @State private var batteryOn = false
    @State private var battery = 100
    @State private var wifiOn = false
    @State private var wifiBars = 3
    @State private var hideVPN = false
    @State private var hideLocation = false
    @State private var hideRotationLock = false
    @State private var hideAlarm = false
    @State private var hideRingerSilence = false
    @State private var hideQuietMode = false
    @State private var hideBluetooth = false
    @State private var busy = false
    @State private var message = ""
    @State private var hasBackup = false

    private let archivePath = "/private/var/mobile/Library/SpringBoard/StatusBarOverrides.archive"

    private var backupURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("PlugBackups/StatusBarOverrides.archive.orig")
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    Button("Carrier: Plug") {
                        carrierOn = true; carrier = "Plug"; hideVPN = true; hideLocation = true
                    }
                    Button("Nerd") {
                        batteryOn = true; battery = 100; wifiOn = true; wifiBars = 3; hideRotationLock = true; hideAlarm = true
                    }
                    Button("Clear Fields") {
                        carrierOn = false; carrier = ""; secondaryCarrierOn = false; secondaryCarrier = ""
                        timeOn = false; time = ""; batteryOn = false; wifiOn = false
                        hideVPN = false; hideLocation = false; hideRotationLock = false; hideAlarm = false
                        hideRingerSilence = false; hideQuietMode = false; hideBluetooth = false
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } header: {
                Text("Quick Presets")
            }

            Section {
                Toggle("Override carrier name", isOn: $carrierOn)
                if carrierOn {
                    TextField("Carrier text", text: $carrier)
                }
                Toggle("Override secondary carrier", isOn: $secondaryCarrierOn)
                if secondaryCarrierOn {
                    TextField("Secondary carrier text", text: $secondaryCarrier)
                }
                Toggle("Override status bar time text", isOn: $timeOn)
                if timeOn {
                    TextField("Time text (e.g. 9:41)", text: $time)
                }
            } header: {
                Text("Carrier & Time")
            } footer: {
                Text("Writes StatusBarOverrides.archive using the iOS 27 binary keyed-archive format. Respring after applying.")
            }

            Section {
                Toggle("Override battery percentage", isOn: $batteryOn)
                if batteryOn {
                    Stepper("Battery: \(battery)%", value: $battery, in: 0...100)
                }
                Toggle("Override Wi-Fi bars", isOn: $wifiOn)
                if wifiOn {
                    Stepper("Wi-Fi bars: \(wifiBars)", value: $wifiBars, in: 0...3)
                }
            } header: {
                Text("Battery & Wi-Fi")
            }

            Section {
                Toggle("Hide VPN icon", isOn: $hideVPN)
                Toggle("Hide Location icon", isOn: $hideLocation)
                Toggle("Hide Rotation Lock icon", isOn: $hideRotationLock)
                Toggle("Hide Alarm icon", isOn: $hideAlarm)
                Toggle("Hide Ringer Silence icon", isOn: $hideRingerSilence)
                Toggle("Hide Quiet Mode icon", isOn: $hideQuietMode)
                Toggle("Hide Bluetooth icon", isOn: $hideBluetooth)
            } header: {
                Text("Hide Status Icons")
            }

            Section {
                Button {
                    applyOverrides()
                } label: {
                    Label("Apply Status Bar Archive", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || (!carrierOn && !secondaryCarrierOn && !timeOn && !batteryOn && !wifiOn && !hideVPN && !hideLocation && !hideRotationLock && !hideAlarm && !hideRingerSilence && !hideQuietMode && !hideBluetooth))

                Button(role: .destructive) {
                    restoreArchive()
                } label: {
                    Label("Restore Original Status Bar", systemImage: "arrow.uturn.backward")
                }
                .disabled(busy)

                if busy {
                    HStack(spacing: 8) { ProgressView(); Text("Working…").foregroundStyle(.secondary) }
                }
                if !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Apply")
            } footer: {
                Text(hasBackup ? "Original archive backup exists." : "No archive backup saved yet; the current archive will be backed up before applying.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Carrier & Status Overrides")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { hasBackup = FileManager.default.fileExists(atPath: backupURL.path) }
    }

    private func makeConfig() -> StatusBarConfig {
        var c = StatusBarConfig()
        c.carrierOn = carrierOn
        c.carrier = carrier
        c.secondaryCarrierOn = secondaryCarrierOn
        c.secondaryCarrier = secondaryCarrier
        c.timeOn = timeOn
        c.time = time
        c.batteryOn = batteryOn
        c.battery = battery
        c.wifiOn = wifiOn
        c.wifiBars = wifiBars
        c.hideVPN = hideVPN
        c.hideLocation = hideLocation
        c.hideRotationLock = hideRotationLock
        c.hideAlarm = hideAlarm
        c.hideRingerSilence = hideRingerSilence
        c.hideQuietMode = hideQuietMode
        c.hideBluetooth = hideBluetooth
        return c
    }

    private func applyOverrides() {
        guard !busy else { return }
        busy = true
        message = ""
        let cfg = makeConfig()
        let backup = backupURL
        let path = archivePath
        Task.detached(priority: .userInitiated) {
            let result: Result<String, Error> = {
                do {
                    guard let data = StatusBarArchive.data(from: cfg) else {
                        throw NSError(domain: "PlugStatusBar", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode status bar archive"])
                    }
                    if !FileManager.default.fileExists(atPath: backup.path) {
                        if let old = try Hotd0g.readOptional(path) {
                            try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
                            try old.write(to: backup, options: .atomic)
                        }
                    }
                    try Hotd0g.grant("/private/var/mobile/Library/SpringBoard")
                    try Hotd0g.writeCreating(path, data)
                    return .success("Wrote StatusBarOverrides.archive (\(data.count) bytes). Respring to apply.")
                } catch {
                    return .failure(error)
                }
            }()
            await MainActor.run {
                busy = false
                switch result {
                case .success(let msg):
                    message = msg
                    hasBackup = FileManager.default.fileExists(atPath: backup.path)
                    model.respring()
                case .failure(let error):
                    message = "Apply failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func restoreArchive() {
        guard !busy else { return }
        busy = true
        message = ""
        let backup = backupURL
        let path = archivePath
        Task.detached(priority: .userInitiated) {
            let result: Result<String, Error> = {
                do {
                    try Hotd0g.grant("/private/var/mobile/Library/SpringBoard")
                    if FileManager.default.fileExists(atPath: backup.path) {
                        let data = try Data(contentsOf: backup)
                        try Hotd0g.writeCreating(path, data)
                        return .success("Restored original StatusBarOverrides.archive.")
                    } else {
                        try? Hotd0g.remove(path)
                        return .success("Removed StatusBarOverrides.archive.")
                    }
                } catch { return .failure(error) }
            }()
            await MainActor.run {
                busy = false
                switch result {
                case .success(let msg): message = msg; model.respring()
                case .failure(let error): message = "Restore failed: \(error.localizedDescription)"
                }
            }
        }
    }
}

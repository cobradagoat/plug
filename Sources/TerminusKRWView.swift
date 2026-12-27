import SwiftUI
import UIKit

final class TerminusKRWModel: ObservableObject {
    @Published var running = false
    @Published var ready = false
    @Published var supported = true
    @Published var message = ""
    @Published var transcript = ""
    @Published var infoSummary = ""
    @Published var profile = ""
    @Published var device = ""
    @Published var kernelcache = ""
    @Published var sandboxReady = false

    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    deinit { timer?.invalidate() }

    func refresh() {
        let newRunning = PlugTerminusIsRunning()
        let newReady = PlugTerminusIsReady()
        let newMessage = PlugTerminusLastMessage()
        let newTranscript = PlugTerminusTranscript()
        let newInfo = PlugTerminusInfoSummary()
        let newProfile = PlugTerminusProfileDescription()
        let newDevice = PlugTerminusDeviceDescription()
        let newKernelcache = PlugTerminusKernelcachePath()
        let newSupported = PlugTerminusBuildSupported()
        let newSandbox = PlugTerminusHasSandboxAccess()

        if running != newRunning { running = newRunning }
        if ready != newReady { ready = newReady }
        if message != newMessage { message = newMessage }
        if transcript != newTranscript { transcript = newTranscript }
        if infoSummary != newInfo { infoSummary = newInfo }
        if profile != newProfile { profile = newProfile }
        if device != newDevice { device = newDevice }
        if kernelcache != newKernelcache { kernelcache = newKernelcache }
        if supported != newSupported { supported = newSupported }
        if sandboxReady != newSandbox {
            sandboxReady = newSandbox
            if newSandbox { DispatchQueue.main.async { PlugModel.shared.refreshEscapeState() } }
        }
    }

    func start() {
        PlugTerminusStart(nil)
        refresh()
    }

    func grantSandbox() {
        PlugTerminusGrantSandboxAccess(nil)
        refresh()
    }

    func probe() {
        PlugTerminusRunProbe(nil)
        refresh()
    }

    func stop() {
        PlugTerminusShutdown()
        refresh()
    }

    func clearTranscript() {
        PlugTerminusClearTranscript()
        refresh()
    }
}

struct TerminusKRWView: View {
    @StateObject private var model = TerminusKRWModel()

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: model.ready ? "memorychip.fill" : "memorychip")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(model.ready ? Plug.green : Plug.accent)
                        .frame(width: 40, height: 40)
                        .background((model.ready ? Plug.green : Plug.accent).opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Terminus KRW").font(.headline)
                        Text(model.message.isEmpty ? "Not started" : model.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
                if !model.supported {
                    Label("Terminus supports iOS 27.0 through 27.2.1 (24A/24B builds).", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Plug.orange)
                }
                if model.running { ProgressView("Running Terminus…") }
                Button {
                    model.start()
                } label: {
                    Label(model.ready ? "Reinitialize Terminus" : "Run Terminus KRW", systemImage: "bolt.fill")
                }
                .disabled(model.running || !model.supported)
                Button {
                    model.grantSandbox()
                } label: {
                    Label(model.sandboxReady ? "Sandbox Access Active" : "Grant Filesystem Sandbox Access",
                          systemImage: model.sandboxReady ? "lock.open.fill" : "folder.badge.plus")
                }
                .disabled(!model.ready || model.running || model.sandboxReady)
                Button {
                    model.probe()
                } label: {
                    Label("Run KRW Probe", systemImage: "checkmark.shield.fill")
                }
                .disabled(!model.ready || model.running)
                Button(role: .destructive) {
                    model.stop()
                } label: {
                    Label("Shut Down KRW", systemImage: "power")
                }
                .disabled(!model.ready && !model.running)
            } header: {
                Text("Kernel Read / Write")
            } footer: {
                Text("Automatic profile derivation: static Terminus profile when present, otherwise the exact-build kernelcache is downloaded with libgrabkernel2, parsed with KPF and converted into a KRWTargetProfile. KASLR uses the freed-page disclosure resolver. No profile is guessed. Grant Filesystem Sandbox Access uses the live KRW session to issue sandbox extension tokens for / and /private/var so Plug's SpringBoard/system preference tools can write files after a respring; tokens are cached for this boot.")
            }

            Section {
                LabeledContent("Device", value: model.device)
                LabeledContent("Profile", value: model.profile)
                LabeledContent("Build supported", value: model.supported ? "Yes" : "No")
                LabeledContent("Sandbox access", value: model.sandboxReady ? "Granted" : "No")
                LabeledContent("Kernelcache") {
                    Text(model.kernelcache.isEmpty ? "—" : model.kernelcache)
                        .font(.caption2.monospaced())
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                }
                if !model.infoSummary.isEmpty {
                    Text(model.infoSummary)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            } header: {
                Text("Automatic Profile / Offsets")
            } footer: {
                Text("KPF derives kernel layout, host_statistics64 relay/bulk cache addresses, trace ring, scratch window and ANE plane geometry from the exact kernelcache. The KPF-derived profile is cached per kernelcache file.")
            }

            Section {
                if model.transcript.isEmpty {
                    Text("No Terminus log yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        Text(model.transcript)
                            .font(.caption2.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 220, maxHeight: 420)
                    Button(role: .destructive) {
                        model.clearTranscript()
                    } label: {
                        Label("Clear Log", systemImage: "trash")
                    }
                }
            } header: {
                Text("Terminus Log")
            } footer: {
                Text("Logs are also written to Documents/PlugTerminus.log. The first run may download a ~20–80 MB kernelcache and scan it with KPF; KASLR stack grooming can take up to a minute.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Terminus KRW")
        .onAppear { model.refresh() }
    }
}

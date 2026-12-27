import SwiftUI

final class RemoteCallModel: ObservableObject {
    @Published var terminusReady = false
    @Published var profileAvailable = false
    @Published var profileDescription = ""
    @Published var ready = false
    @Published var busy = false
    @Published var status = "Idle"
    @Published var transcript = ""
    @Published var resultMessage = ""

    @Published var darkSword: [Int: Bool] = [:]
    @Published var extraLeft = 0.0
    @Published var extraRight = 0.0
    @Published var extraTop = 0.0
    @Published var extraBottom = 0.0
    @Published var dockLeft = 0.0
    @Published var dockRight = 0.0
    @Published var homeScale = 1.0
    @Published var dockScale = 1.0

    @Published var dockIcons = 4
    @Published var homeCols = 4
    @Published var homeRows = 6
    @Published var hideLabels = false

    private var timer: Timer?
    private let workQueue = DispatchQueue(label: "com.c0br4.plug.remotecall", qos: .userInitiated)

    init() {
        refresh()
        reloadDarkSword()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    deinit { timer?.invalidate() }

    func refresh() {
        let nt = PlugTerminusIsReady()
        let np = PlugRemoteCallHasProfile()
        let npd = PlugRemoteCallProfileDescription()
        let nr = PlugRemoteCallIsReady()
        let nb = PlugRemoteCallIsBusy()
        let ns = PlugRemoteCallStatus()
        let nTr = PlugRemoteCallTranscript()
        if terminusReady != nt { terminusReady = nt }
        if profileAvailable != np { profileAvailable = np }
        if profileDescription != npd { profileDescription = npd }
        if ready != nr { ready = nr }
        if busy != nb { busy = nb }
        if status != ns { status = ns }
        if transcript != nTr { transcript = nTr }
    }

    func reloadDarkSword() {
        var values: [Int: Bool] = [:]
        for id in 0..<6 { values[id] = PlugRemoteCallDarkSwordPending(id) }
        darkSword = values
    }

    func start() {
        resultMessage = "Opening SpringBoard session…"
        PlugRemoteCallStart(nil)
        refresh()
    }

    func stop() {
        PlugRemoteCallStop()
        refresh()
    }

    func clearLog() {
        PlugRemoteCallClearTranscript()
        refresh()
    }

    func setDarkSword(_ id: Int, enabled: Bool) {
        darkSword[id] = enabled
        resultMessage = enabled ? "Applying tweak…" : "Undoing tweak…"
        workQueue.async { [weak self] in
            let ok = PlugRemoteCallApplyDarkSword(id, enabled)
            let pending = PlugRemoteCallDarkSwordPending(id)
            DispatchQueue.main.async {
                self?.darkSword[id] = pending
                self?.resultMessage = ok ? (pending ? "Tweak applied" : "Tweak removed") : "Tweak failed — see log"
                self?.refresh()
            }
        }
    }

    func applyLayout() {
        resultMessage = "Applying layout…"
        let args = (extraLeft, extraRight, extraTop, extraBottom, dockLeft, dockRight, homeScale, dockScale)
        workQueue.async { [weak self] in
            let ok = PlugRemoteCallApplyLayout(args.0, args.1, args.2, args.3, args.4, args.5, args.6, args.7)
            DispatchQueue.main.async {
                self?.resultMessage = ok ? "Layout applied" : "Layout apply failed — see log"
                self?.refresh()
            }
        }
    }

    func restoreLayout() {
        resultMessage = "Restoring layout…"
        workQueue.async { [weak self] in
            let ok = PlugRemoteCallRestoreLayout()
            DispatchQueue.main.async {
                self?.extraLeft = 0; self?.extraRight = 0; self?.extraTop = 0; self?.extraBottom = 0
                self?.dockLeft = 0; self?.dockRight = 0; self?.homeScale = 1; self?.dockScale = 1
                self?.resultMessage = ok ? "Layout restored" : "Restore failed — see log"
                self?.refresh()
            }
        }
    }

    func applySBCustomizer() {
        resultMessage = "Applying home layout…"
        let (d, c, r, h) = (dockIcons, homeCols, homeRows, hideLabels)
        workQueue.async { [weak self] in
            let ok = PlugRemoteCallApplySBCustomizer(Int32(d), Int32(c), Int32(r), h, false, 24, 24, false, nil)
            DispatchQueue.main.async {
                self?.resultMessage = ok ? "Dock & grid applied" : "Dock & grid failed — see log"
                self?.refresh()
            }
        }
    }
}

struct RemoteCallView: View {
    @StateObject private var model = RemoteCallModel()

    private let darkTweaks: [(Int, String, String, String)] = [
        (0, "Disable App Library", "Remove the App Library page from the Home Screen", "square.grid.2x2"),
        (1, "Disable Icon Fly-In", "Skip the icon fly-in animation after unlock", "arrow.down.right.circle"),
        (2, "Hide New App Dots", "Clear blue new-app dots and suppress new ones", "app.badge"),
        (3, "Zero Wake Animation", "Remove the wake animation latency", "sunrise"),
        (4, "Zero Backlight Fade", "Remove the display fade-in/fade-out", "sun.min"),
        (5, "Double Tap to Lock", "Double-tap the Home Screen to lock the device", "lock.fill"),
    ]

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: model.ready ? "wand.and.stars" : "wand.and.stars.inverse")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(model.ready ? Plug.green : Plug.orange)
                        .frame(width: 40, height: 40)
                        .background((model.ready ? Plug.green : Plug.orange).opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SpringBoard RemoteCall").font(.headline)
                        Text(model.status).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !model.terminusReady {
                    Label("Run Terminus KRW first", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Plug.orange)
                } else if !model.profileAvailable {
                    Label("No RemoteCall profile for this device/build", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Plug.orange)
                }
                if !model.profileDescription.isEmpty {
                    Text(model.profileDescription)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if model.busy { ProgressView("Working…") }
                Button {
                    model.start()
                } label: {
                    Label(model.ready ? "Reopen SpringBoard Session" : "Open SpringBoard RemoteCall",
                          systemImage: "bolt.horizontal.circle.fill")
                }
                .disabled(model.busy || !model.terminusReady || !model.profileAvailable)
                Button(role: .destructive) {
                    model.stop()
                } label: {
                    Label("Close RemoteCall Session", systemImage: "xmark.circle")
                }
                .disabled(model.busy || !model.ready)
            } header: {
                Text("RemoteCall Session")
            } footer: {
                Text("Uses Terminus kernel R/W to park a SpringBoard thread through Mach exception delivery, then runs Objective-C calls in SpringBoard. Keep Plug in the foreground while a session is open; closing the session restores the hijacked thread.")
            }

            Section {
                ForEach(darkTweaks, id: \.0) { item in
                    Toggle(isOn: Binding(
                        get: { model.darkSword[item.0] ?? false },
                        set: { model.setDarkSword(item.0, enabled: $0) }
                    )) {
                        HStack(spacing: 10) {
                            PlugIconTile(icon: item.3, tint: Plug.orange, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.1).font(.subheadline.weight(.semibold))
                                Text(item.2).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .tint(Plug.accent)
                    .disabled(model.busy || !model.ready)
                }
            } header: {
                Text("DarkSword SpringBoard Tweaks")
            } footer: {
                Text("Live SpringBoard patches with an undo journal. Turning a switch off restores the original method or value; a respring also clears all patches.")
            }

            Section {
                sliders
            } header: {
                Text("Home Layout Extras")
            } footer: {
                Text("Extra padding is added to SpringBoard’s native insets. Scale 1.00 leaves icon size unchanged.")
            }

            Section {
                Stepper("Dock icons: \(model.dockIcons)", value: $model.dockIcons, in: 4...7)
                Stepper("Home columns: \(model.homeCols)", value: $model.homeCols, in: 3...7)
                Stepper("Home rows: \(model.homeRows)", value: $model.homeRows, in: 4...8)
                Toggle("Hide icon labels", isOn: $model.hideLabels).tint(Plug.accent)
                Button {
                    model.applySBCustomizer()
                } label: {
                    Label("Apply Dock & Grid", systemImage: "square.grid.3x3.fill")
                }
                .disabled(model.busy || !model.ready)
            } header: {
                Text("SBCustomizer")
            }

            if !model.resultMessage.isEmpty {
                Section { Text(model.resultMessage).font(.caption).foregroundStyle(.secondary) }
            }

            Section {
                if model.transcript.isEmpty {
                    Text("No RemoteCall log yet.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        Text(model.transcript)
                            .font(.caption2.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 180, maxHeight: 360)
                    Button(role: .destructive) { model.clearLog() } label: {
                        Label("Clear Log", systemImage: "trash")
                    }
                }
            } header: {
                Text("RemoteCall Log")
            } footer: {
                Text("Also saved to Documents/PlugRemoteCall.log. A SpringBoard session can take a few seconds to open; first use may pause briefly while threads are armed.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("RemoteCall & Tweaks")
        .onAppear { model.refresh(); model.reloadDarkSword() }
    }

    @ViewBuilder
    private var sliders: some View {
        Group {
            VStack(alignment: .leading) { Text("Home extra left: \(Int(model.extraLeft))"); Slider(value: $model.extraLeft, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text("Home extra right: \(Int(model.extraRight))"); Slider(value: $model.extraRight, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text("Home extra top: \(Int(model.extraTop))"); Slider(value: $model.extraTop, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text("Home extra bottom: \(Int(model.extraBottom))"); Slider(value: $model.extraBottom, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text("Dock extra left: \(Int(model.dockLeft))"); Slider(value: $model.dockLeft, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text("Dock extra right: \(Int(model.dockRight))"); Slider(value: $model.dockRight, in: 0...40, step: 2) }
            VStack(alignment: .leading) { Text(String(format: "Home icon scale: %.2f", model.homeScale)); Slider(value: $model.homeScale, in: 0.7...1.2, step: 0.02) }
            VStack(alignment: .leading) { Text(String(format: "Dock icon scale: %.2f", model.dockScale)); Slider(value: $model.dockScale, in: 0.7...1.2, step: 0.02) }
            Button {
                model.applyLayout()
            } label: {
                Label("Apply Layout Extras", systemImage: "rectangle.3.group.fill")
            }
            .disabled(model.busy || !model.ready)
            Button(role: .destructive) {
                model.restoreLayout()
            } label: {
                Label("Restore Native Layout", systemImage: "arrow.uturn.backward")
            }
            .disabled(model.busy || !model.ready)
        }
    }
}

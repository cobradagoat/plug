// Experimental AMFI probe/trigger (CVE-2026-132369).
// Ported from Limitless's amfi_bypass.m with honest readback: KAMUI sandbox
// escape alone never counts as AMFI elevation. Read-only diagnostics, local
// process only, no kernel code, no SpringBoard/system-process injection.
import Foundation
import SwiftUI
import Darwin

private let csOpsStatus: UInt32 = 0
private let csOpsSetStatus: UInt32 = 9
private let csGetTaskAllow: UInt32 = 0x00000004
private let csDebugged: UInt32 = 0x10000000
private let csPlatformBinary: UInt32 = 0x04000000
private let csPrivilegedMask: UInt32 = csGetTaskAllow | csDebugged | csPlatformBinary

struct AMFIResult: Equatable {
    let reachable: Bool
    let elevated: Bool
    let flagsBefore: UInt32
    let flagsAfter: UInt32
    let sandboxEscaped: Bool
    let launchSPI: Bool
    let setStatusRC: Int32
    let setStatusErrno: Int32
    let detail: String
    let timestamp: Date

    var flagsHexBefore: String { String(format: "0x%08X", flagsBefore) }
    var flagsHexAfter: String { String(format: "0x%08X", flagsAfter) }
    var hasGetTaskAllow: Bool { (flagsAfter & csGetTaskAllow) != 0 }
    var hasDebugged: Bool { (flagsAfter & csDebugged) != 0 }
    var hasPlatformBinary: Bool { (flagsAfter & csPlatformBinary) != 0 }
    /// Only DEBUGGED or PLATFORM_BINARY count as an AMFI code-signing bypass.
    /// GET_TASK_ALLOW is commonly present on development/ad-hoc installs.
    var amfiBypass: Bool { hasDebugged || hasPlatformBinary }
    var devSignedOnly: Bool { hasGetTaskAllow && !amfiBypass }
    var verdictText: String {
        if amfiBypass { return "AMFI bypass verified" }
        if devSignedOnly { return "Development-signed only · get-task-allow" }
        return "Not elevated"
    }
}

private func isAMFIBypass(_ flags: UInt32) -> Bool {
    (flags & (csDebugged | csPlatformBinary)) != 0
}

final class AMFIStore: ObservableObject {
    static let shared = AMFIStore()
    @Published private(set) var busy = false
    @Published private(set) var result: AMFIResult?
    @Published private(set) var elevated = false
    @Published private(set) var logLines: [String] = []

    private init() {}

    // MARK: csops helpers

    private func csopsCall(_ op: UInt32, value: inout UInt32) -> Int32 {
        withUnsafeMutablePointer(to: &value) { pointer in
            csops(getpid(), op, UnsafeMutableRawPointer(pointer), MemoryLayout<UInt32>.size)
        }
    }

    private func readFlags() -> (flags: UInt32?, rc: Int32, err: Int32) {
        var flags: UInt32 = 0
        errno = 0
        let rc = csopsCall(csOpsStatus, value: &flags)
        return (rc == 0 ? flags : nil, rc, errno)
    }

    private func strerrorString(_ code: Int32) -> String {
        guard let text = strerror(code) else { return "errno \(code)" }
        return String(cString: text)
    }

    private func hasLaunchSPI() -> Bool {
        guard let handle = dlopen(nil, RTLD_NOW) else { return false }
        defer { _ = dlclose(handle) }
        return dlsym(handle, "posix_spawnattr_set_launch_type_np") != nil
    }

    private func runKAMUIEscape() -> (Bool, String) {
        guard BQCoreInit() else {
            return (false, "BQCoreInit unavailable (app-group entitlement / MCM)")
        }
        var link: NSString?
        let target = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches"
        let handle = BQEscape(target, &link)
        if handle >= 0 {
            BQEndEscape(handle)
            return (true, "KAMUI BQEscape ok handle=\(handle)")
        }
        return (false, "KAMUI BQEscape failed (\(handle))")
    }

    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            self.logLines.append(line)
            if self.logLines.count > 80 { self.logLines.removeFirst(self.logLines.count - 80) }
        }
    }

    // MARK: Actions

    /// Read-only probe. Does not attempt any state change.
    func probe() {
        guard !busy else { return }
        let read = readFlags()
        let flags = read.flags ?? 0
        let reachable = read.flags != nil
        let elevatedNow = isAMFIBypass(flags)
        let detail: String
        if reachable {
            let devNote = (flags & csGetTaskAllow) != 0 ? " · GET_TASK_ALLOW is present (development signing; not an AMFI bypass)" : ""
            detail = String(format: "AMFI reachable — cs_flags=0x%08X; privileged bits=0x%08X", flags, flags & csPrivilegedMask) + devNote
        } else {
            detail = "csops failed rc=\(read.rc) errno=\(read.err): \(strerrorString(read.err))"
        }
        let r = AMFIResult(
            reachable: reachable, elevated: elevatedNow,
            flagsBefore: flags, flagsAfter: flags,
            sandboxEscaped: false, launchSPI: hasLaunchSPI(),
            setStatusRC: -1, setStatusErrno: 0,
            detail: detail, timestamp: Date()
        )
        DispatchQueue.main.async {
            self.result = r
            self.elevated = elevatedNow
            self.logLines.append("[probe] \(detail)")
        }
    }

    /// Runs the experimental trigger on Plug's own process. Any success claim
    /// requires the privileged bits to appear in a fresh csops readback.
    func runTrigger() {
        guard !busy else { return }
        busy = true
        appendLog("[trigger] starting experimental AMFI sequence…")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let beforeRead = self.readFlags()
            guard let before = beforeRead.flags else {
                let detail = "csops read failed before trigger: rc=\(beforeRead.rc) errno=\(beforeRead.err) (\(self.strerrorString(beforeRead.err)))"
                let r = AMFIResult(
                    reachable: false, elevated: false, flagsBefore: 0, flagsAfter: 0,
                    sandboxEscaped: false, launchSPI: self.hasLaunchSPI(),
                    setStatusRC: -1, setStatusErrno: beforeRead.err,
                    detail: detail, timestamp: Date()
                )
                DispatchQueue.main.async {
                    self.result = r
                    self.elevated = false
                    self.busy = false
                    self.logLines.append("[trigger] \(detail)")
                }
                return
            }

            // KAMUI self-test is a prerequisite check only — never counted as AMFI success.
            let (sandboxEscaped, escapeDetail) = self.runKAMUIEscape()
            self.appendLog("[trigger] \(escapeDetail)")

            var requested = before | csPrivilegedMask
            errno = 0
            let setRC = self.csopsCall(csOpsSetStatus, value: &requested)
            let setErr = errno
            let afterRead = self.readFlags()
            let after = afterRead.flags ?? before
            let launchSPI = self.hasLaunchSPI()
            let privilegedBefore = before & csPrivilegedMask
            let privilegedAfter = after & csPrivilegedMask
            let bypassBefore = isAMFIBypass(before)
            let elevatedNow = isAMFIBypass(after)
            let changed = after != before

            var parts: [String] = []
            parts.append(String(format: "cs_flags 0x%08X → 0x%08X", before, after))
            parts.append("SET_STATUS rc=\(setRC) errno=\(setErr) (\(self.strerrorString(setErr)))")
            parts.append("privileged bits \(String(format: "0x%08X → 0x%08X", privilegedBefore, privilegedAfter))")
            parts.append("launch-type SPI \(launchSPI ? "present" : "missing")")
            parts.append(escapeDetail)

            if elevatedNow && !bypassBefore {
                parts.append("AMFI bypass verified — new DEBUGGED/PLATFORM_BINARY bit set in readback.")
            } else if elevatedNow && bypassBefore {
                parts.append("DEBUGGED/PLATFORM_BINARY was already set before trigger; no new bits added.")
            } else if (before & csGetTaskAllow) != 0 && !changed {
                parts.append("No AMFI bypass — GET_TASK_ALLOW was already present from development/ad-hoc signing; DEBUGGED and PLATFORM_BINARY remain masked.")
            } else if setRC == 0 && !changed {
                parts.append("Not elevated — SET_STATUS returned success but the kernel masked the flags.")
            } else {
                parts.append("Not elevated — AMFI flags denied/masked on this iOS build.")
            }
            if !sandboxEscaped {
                parts.append("KAMUI escape prerequisite unavailable.")
            }
            let detail = parts.joined(separator: " · ")
            let r = AMFIResult(
                reachable: true, elevated: elevatedNow,
                flagsBefore: before, flagsAfter: after,
                sandboxEscaped: sandboxEscaped, launchSPI: launchSPI,
                setStatusRC: setRC, setStatusErrno: setErr,
                detail: detail, timestamp: Date()
            )
            DispatchQueue.main.async {
                self.result = r
                self.elevated = elevatedNow
                self.busy = false
                self.logLines.append("[trigger] \(detail)")
            }
        }
    }

    /// Clears only the local status indicator. Code-signing flags cannot be
    /// cleared from userland; relaunching Plug resets its process state.
    func teardown() {
        elevated = false
        appendLog("[teardown] local elevated indicator cleared; relaunch Plug to reset process code-signing state")
    }
}

// MARK: - View

struct AMFIExperimentalView: View {
    @ObservedObject private var store = AMFIStore.shared
    @State private var confirmTrigger = false

    var body: some View {
        List {
            warningSection
            statusSection
            actionsSection
            detailSection
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("AMFI Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if store.result == nil { store.probe() }
        }
        .confirmationDialog("Run the experimental AMFI trigger on Plug?", isPresented: $confirmTrigger, titleVisibility: .visible) {
            Button("Run Experimental Trigger", role: .destructive) { store.runTrigger() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This attempts csops SET_STATUS on Plug's own process after a KAMUI escape self-test. It is readback-verified and expected to be blocked on patched iOS 27 builds. It does not inject into SpringBoard or install unsigned apps.")
        }
    }

    private var warningSection: some View {
        Section {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Plug.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Experimental — AMFI / CVE-2026-132369")
                        .font(.subheadline.weight(.semibold))
                    Text("Code-signing privilege probe ported from Limitless. Fixed in iOS 27.1, live only on affected beta builds. Plug reports only flags confirmed by readback.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("Warning")
        } footer: {
            Text("KAMUI sandbox escape alone never counts as AMFI elevation. This panel applies to Plug's own process only; it cannot inject dylibs into SpringBoard or other system processes, and it adds no kernel exploit code.")
        }
    }

    private var statusSection: some View {
        Section {
            HStack {
                Text("Verdict")
                Spacer()
                Text(store.result?.verdictText ?? (store.elevated ? "AMFI bypass verified" : "Not elevated"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(store.elevated ? Plug.green : ((store.result?.devSignedOnly ?? false) ? Plug.orange : Plug.secondaryLabel))
            }
            if let result = store.result {
                LabeledContent("cs_flags before", value: result.flagsHexBefore)
                LabeledContent("cs_flags after", value: result.flagsHexAfter)
                flagRow("GET_TASK_ALLOW (dev signing)", on: result.hasGetTaskAllow, neutral: true)
                flagRow("DEBUGGED", on: result.hasDebugged)
                flagRow("PLATFORM_BINARY", on: result.hasPlatformBinary)
                LabeledContent("KAMUI escape self-test", value: result.sandboxEscaped ? "Confirmed" : "Not confirmed")
                LabeledContent("Launch-type SPI", value: result.launchSPI ? "Present" : "Missing")
                if result.setStatusRC >= 0 {
                    LabeledContent("SET_STATUS", value: "rc=\(result.setStatusRC) errno=\(result.setStatusErrno)")
                }
                Text(result.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No probe result yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Code-Signing Status")
        } footer: {
            Text("Only DEBUGGED or PLATFORM_BINARY verified by readback count as an AMFI bypass. GET_TASK_ALLOW alone is normal for development/ad-hoc signed installs and is shown separately.")
        }
    }

    private func flagRow(_ title: String, on: Bool, neutral: Bool = false) -> some View {
        HStack {
            Text(title).font(.subheadline.monospaced())
            Spacer()
            Text(on ? (neutral ? "set (normal for dev install)" : "set") : "not set")
                .font(.caption.weight(.semibold))
                .foregroundStyle(on ? (neutral ? Plug.orange : Plug.green) : .secondary)
        }
    }

    private var actionsSection: some View {
        Section {
            Button {
                store.probe()
            } label: {
                Label("Refresh Probe (read-only)", systemImage: "stethoscope")
            }
            .disabled(store.busy)

            Button {
                confirmTrigger = true
            } label: {
                HStack(spacing: 8) {
                    if store.busy { ProgressView() }
                    Label(store.busy ? "Running experimental trigger…" : "Run Experimental AMFI Trigger", systemImage: "bolt.shield")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Plug.orange)
            .disabled(store.busy)

            Button(role: .destructive) {
                store.teardown()
            } label: {
                Label("Teardown Local Indicator", systemImage: "xmark.circle")
            }
            .disabled(store.busy)
        } header: {
            Text("Actions")
        } footer: {
            Text("The trigger probes, runs the KAMUI self-test, attempts csops SET_STATUS on Plug, and re-reads flags. It does not retry in the background or persist elevated state across launches.")
        }
    }

    private var detailSection: some View {
        Section {
            if store.logLines.isEmpty {
                Text("No experimental AMFI activity yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(store.logLines.enumerated().reversed()), id: \.offset) { item in
                    Text(item.element)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } header: {
            Text("Diagnostic Log")
        }
    }
}

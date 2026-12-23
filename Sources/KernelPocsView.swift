import SwiftUI

struct KernelPocsView: View {
    @StateObject private var kernel = KernelModel.shared
    @State private var showAddress = "0xfffffff007004000"
    @State private var writeAddress = ""
    @State private var writeValue = ""

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    PlugIconTile(icon: "iphone.gen3", tint: Plug.accent, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(IOSRuntime.version.displayVersionWithBuild)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                        Text("Version-gated kernel backends are refused before kopen runs.")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            } header: {
                Label("Runtime", systemImage: "shield.lefthalf.filled")
            }

            Section {
                HStack(spacing: 10) {
                    Circle()
                        .fill(kernel.opened ? Plug.green : (kernel.running ? Plug.orange : Plug.red))
                        .frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kernel.running ? "Opening kernel chain…" : (kernel.opened ? "KRW open" : "Kernel chain closed"))
                            .font(.system(size: 15, weight: .semibold))
                        Text("handle \(kernel.handleHex) · kbase \(kernel.baseHex)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if kernel.running { ProgressView().tint(Plug.accent) }
                }

                KeyValueRow(key: "slide", value: kernel.slideHex)
                KeyValueRow(key: "kread", value: kernel.kreadBackend)
                KeyValueRow(key: "kwrite", value: kernel.kwriteBackend)

                if !kernel.lastError.isEmpty {
                    Text(kernel.lastError)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.red)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(kernel.opened ? "KCLOSE" : "CHECK KRW") {
                    if kernel.opened { kernel.close() } else { kernel.open() }
                }
                .buttonStyle(TintedButton(color: kernel.opened ? Plug.orange : Plug.blue, fullwidth: true))
                .disabled(kernel.running)
            } header: {
                Label("libkfd27 · kopen / kread / kwrite", systemImage: "cpu")
            } footer: {
                Text("kopen is hard-gated: no public verified kernel R/W chain exists for iOS 27.x. The old GPU F1OOB OOB scan, AppleAVE2 NTL/DPB trigger and IOSurface UAF race are crash-only PoCs and are disabled so this page cannot panic the device. The KRW API returns unavailable until a real backend exists.")
            }

            Section {
                Picker("Entry / KASLR", selection: $kernel.entry) {
                    ForEach(KEntry.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .disabled(kernel.opened || kernel.running)

                Picker("Kread backend", selection: $kernel.kreadKind) {
                    ForEach(KReadKind.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .disabled(kernel.opened || kernel.running)

                Picker("Kwrite backend", selection: $kernel.kwriteKind) {
                    ForEach(KWriteKind.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .disabled(kernel.opened || kernel.running)

                Text("\(kernel.entry.detail)\n\(kernel.kreadKind.detail)\n\(kernel.kwriteKind.detail)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                backendStatus("Entry", title: kernel.entry.title, support: kernel.entry.support)
                backendStatus("Kread", title: kernel.kreadKind.title, support: kernel.kreadKind.support)
                backendStatus("Kwrite", title: kernel.kwriteKind.title, support: kernel.kwriteKind.support)
            } header: {
                Label("Backends", systemImage: "slider.horizontal.3")
            }

            Section {
                HStack {
                    TextField("kernel address", text: $showAddress)
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("KREAD64") { kernel.readAddress = showAddress; kernel.read64() }
                        .buttonStyle(.bordered)
                        .disabled(!kernel.opened)
                }
                if !kernel.readResult.isEmpty {
                    Text(kernel.readResult)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Plug.green)
                        .textSelection(.enabled)
                }
                HStack {
                    TextField("address", text: $writeAddress)
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("value", text: $writeValue)
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("KWRITE64") { kernel.writeAddress = writeAddress; kernel.writeValue = writeValue; kernel.write64() }
                        .buttonStyle(.bordered)
                        .disabled(!kernel.opened)
                }
            } header: {
                Label("Memory", systemImage: "memorychip")
            }

            Section {
                pocRow("CVE-2026-112477", "IOSurfaceRoot notify UAF → kread chain", Plug.blue)
                pocRow("CVE-2026-112466 / 112470", "AppleAVE2 VPS read / layer-set write", Plug.purple)
                pocRow("CVE-2026-65350", "IGMP UAF kwrite · IGMP v1/v2 gate", Plug.orange)
                pocRow("CVE-2026-65387", "AppleFSCompression OOB read", Plug.blue)
                pocRow("CVE-2026-132508", "Logging subsystem race kread", Plug.blue)
                pocRow("CVE-2026-132416", "Kernel layout leak (KASLR fallback)", Plug.green)
                pocRow("vm_map_copy.cpy_data", "kalloc.256 kwrite primitive", Plug.orange)
                pocRow("F1OOB", "GPU cross-object KASLR defeat", Plug.green)
            } header: {
                Label("Kernel PoCs (copied unchanged)", systemImage: "ant")
            } footer: {
                Text("Crash-only research references only — NOT executed. AVE targeted read/write are stubs; IOSurface 112477 is negative on iOS 27.0.x; IGMP requires v1/v2; FSCompression and Lograce do not implement arbitrary-address reads. A working KRW cannot be added from non-public exploit code.")
            }

            Section {
                pocRow("KAMUI class-7", "MCM part-directory symlink → sandbox extension", Plug.green)
                pocRow("worse_query", "App Group Library/Caches symlink → containment token", Plug.green)
                pocRow("hotd0g", "siriactionsd bookmark + PhotosFileProvider traversal", Plug.orange)
                pocRow("FaceTime OOB", "CVE-2026-132466 trigger (copied)", Plug.blue)
                pocRow("TCC race", "CVE-2026-132413 trigger (copied)", Plug.purple)
                pocRow("AirLift", "AirTraffic / ATAirlock Books-sync escape (27.0–27.2b2)", Plug.accent)
                pocRow("MDC page overwrite", "0x4000 chunk write / verify / rollback", Plug.blue)
            } header: {
                Label("Sandbox escapes / PoCs", systemImage: "lock.open.fill")
            } footer: {
                Text("worse_query and hotd0g feed MobileGestalt and the Liquid Glass preference writes. hotd0g needs a FileProvider carrier when worse_query is unavailable. AirLift needs pairing + VPN and only reaches FeatureFlags/writable mobile paths.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Kernel & PoCs")
    }

    private func backendStatus(_ label: String, title: String, support: SupportLevel) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    SupportBadge(level: support)
                }
                if let why = support.reason {
                    Text(why)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Plug.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func pocRow(_ tag: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(color).frame(width: 7, height: 7).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(tag)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

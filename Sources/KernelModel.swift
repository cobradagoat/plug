import Foundation
import Combine

enum KEntry: Int, CaseIterable, Identifiable {
    case auto = 0
    case ave = 1
    case gpu = 2
    case isurface = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .auto: return "AUTO"
        case .ave: return "AVE HEVC"
        case .gpu: return "GPU · IOSURFACE"
        case .isurface: return "IOSURFACE"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "isurface chain first, then AVE, FSComp, Lograce"
        case .ave: return "CVE-2026-112466 / 112470 — AppleAVE2 HEVC"
        case .gpu: return "F1OOB KASLR + CVE-2026-112477 kread chain"
        case .isurface: return "CVE-2026-112477 IOSurface notify UAF chain"
        }
    }

    var support: SupportLevel {
        switch self {
        case .ave: return IOSRuntime.aveSupport
        default: return .available
        }
    }
}

enum KReadKind: Int, CaseIterable, Identifiable {
    case auto = 0
    case ave = 1
    case isurface = 2
    case fscomp = 3
    case lograce = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .auto: return "AUTO"
        case .ave: return "AVE VPS"
        case .isurface: return "ISURFACE CHAIN"
        case .fscomp: return "FSCOMPRESSION"
        case .lograce: return "LOGGING RACE"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "try each until one reads the Mach-O header at kbase"
        case .ave: return "CVE-2026-112466 VPS serialization OOB"
        case .isurface: return "CVE-2026-112477 vm_remap + CopyAllValues"
        case .fscomp: return "CVE-2026-65387 AppleFSCompression OOB"
        case .lograce: return "CVE-2026-132508 os_log shared buffer race"
        }
    }

    var support: SupportLevel {
        switch self {
        case .ave: return IOSRuntime.aveSupport
        case .fscomp: return IOSRuntime.fscompSupport
        case .lograce: return IOSRuntime.lograceSupport
        default: return .available
        }
    }
}

enum KWriteKind: Int, CaseIterable, Identifiable {
    case auto = 0
    case ave = 1
    case vmcopy = 2
    case igmp = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .auto: return "AUTO"
        case .ave: return "AVE LAYER-SET"
        case .vmcopy: return "VM_MAP_COPY"
        case .igmp: return "IGMP UAF"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "vm_map_copy first; IGMP only if v1/v2"
        case .ave: return "CVE-2026-112470 layer-set fill OOB"
        case .vmcopy: return "cpy_data reclaim in kalloc.256"
        case .igmp: return "CVE-2026-65350 — blocked on IGMP v3"
        }
    }

    var support: SupportLevel {
        switch self {
        case .ave: return IOSRuntime.aveSupport
        default: return .available
        }
    }
}

private func cString(_ pointer: UnsafePointer<CChar>?) -> String {
    guard let pointer else { return "" }
    return String(cString: pointer)
}

final class KernelModel: ObservableObject {
    static let shared = KernelModel()

    @Published var entry: KEntry = .auto
    @Published var kreadKind: KReadKind = .auto
    @Published var kwriteKind: KWriteKind = .auto

    @Published private(set) var running = false
    @Published private(set) var opened = false
    @Published private(set) var handle: UInt64 = 0
    @Published private(set) var kernelBase: UInt64 = 0
    @Published private(set) var kaslrSlide: UInt64 = 0
    @Published private(set) var kreadBackend = "—"
    @Published private(set) var kwriteBackend = "—"
    @Published private(set) var lastError = ""

    @Published var readAddress = "0xfffffff007004000"
    @Published var readResult = ""
    @Published var writeAddress = ""
    @Published var writeValue = ""


    private init() {}

    var baseHex: String {
        kernelBase == 0 ? "—" : String(format: "0x%016llX", kernelBase)
    }

    var slideHex: String {
        String(format: "0x%016llX", kaslrSlide)
    }

    var handleHex: String {
        handle == 0 ? "—" : String(format: "0x%llX", handle)
    }

    func open() {
        guard !running else { return }
        if !entry.support.isAvailable {
            lastError = "Blocked on \(IOSRuntime.versionLabel): \(entry.support.reason ?? "patched")"
            return
        }
        if !kreadKind.support.isAvailable {
            lastError = "Blocked on \(IOSRuntime.versionLabel): \(kreadKind.support.reason ?? "patched")"
            return
        }
        if !kwriteKind.support.isAvailable {
            lastError = "Blocked on \(IOSRuntime.versionLabel): \(kwriteKind.support.reason ?? "patched")"
            return
        }
        running = true
        lastError = ""
        let e = UInt64(entry.rawValue)
        let r = UInt64(kreadKind.rawValue)
        let w = UInt64(kwriteKind.rawValue)
        LogCenter.shared.append("[kfd] kopen(entry=\(entry.title), kread=\(kreadKind.title), kwrite=\(kwriteKind.title))")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let h = kopen(2048, e, r, w)
            let err = cString(kfd27_last_error())
            let base = kfd27_kernel_base()
            let slide = kfd27_kernel_slide()
            let kr = Int(kfd27_kread_backend())
            let kw = Int(kfd27_kwrite_backend())

            DispatchQueue.main.async {
                guard let self else { return }
                self.running = false
                self.handle = h
                self.opened = h != 0
                self.lastError = h == 0 ? err : ""
                if h != 0 {
                    self.kernelBase = base
                    self.kaslrSlide = slide
                    self.kreadBackend = self.label(kread: kr)
                    self.kwriteBackend = self.label(kwrite: kw)
                    LogCenter.shared.append(String(format: "[kfd] handle 0x%llX · kbase 0x%016llX · slide 0x%llX",
                                               h, base, slide))
                } else {
                    self.kernelBase = 0
                    self.kaslrSlide = 0
                    self.kreadBackend = "—"
                    self.kwriteBackend = "—"
                    LogCenter.shared.append("[kfd] kopen failed: \(err)")
                }
            }
        }
    }

    func close() {
        guard handle != 0 else { return }
        let h = handle
        kclose(h)
        handle = 0
        opened = false
        kernelBase = 0
        kaslrSlide = 0
        kreadBackend = "—"
        kwriteBackend = "—"
        lastError = ""
        readResult = ""
        LogCenter.shared.append("[kfd] kclose")
    }

    func read64() {
        guard opened, handle != 0 else { return }
        guard let addr = Self.parseHex(readAddress) else {
            lastError = "read address is not valid hex"
            return
        }
        let h = handle
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var value: UInt64 = 0
            let ok = kfd27_kread64(h, addr, &value)
            let err = cString(kfd27_last_error())
            DispatchQueue.main.async {
                guard let self else { return }
                if ok {
                    self.readResult = String(format: "0x%016llX · 0x%016llX", addr, value)
                    self.lastError = ""
                    LogCenter.shared.append(String(format: "[kfd] kread64 0x%llX = 0x%016llX", addr, value))
                } else {
                    self.readResult = "read failed"
                    self.lastError = err
                    LogCenter.shared.append("[kfd] kread64 failed: \(err)")
                }
            }
        }
    }

    func write64() {
        guard opened, handle != 0 else { return }
        guard let addr = Self.parseHex(writeAddress) else {
            lastError = "write address is not valid hex"
            return
        }
        guard let value = Self.parseHex(writeValue) else {
            lastError = "write value is not valid hex"
            return
        }
        let h = handle
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = kfd27_kwrite64(h, addr, value)
            let err = cString(kfd27_last_error())
            DispatchQueue.main.async {
                guard let self else { return }
                if ok {
                    self.lastError = ""
                    LogCenter.shared.append(String(format: "[kfd] kwrite64 0x%llX <- 0x%016llX", addr, value))
                } else {
                    self.lastError = err
                    LogCenter.shared.append("[kfd] kwrite64 failed: \(err)")
                }
            }
        }
    }

    static func parseHex(_ raw: String) -> UInt64? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(of: "_", with: "")
        if s.lowercased().hasPrefix("0x") { s.removeFirst(2) }
        guard !s.isEmpty else { return nil }
        return UInt64(s, radix: 16)
    }

    private func label(kread: Int) -> String {
        if kread < 0 { return "—" }
        return cString(kfd27_kread_name(Int32(kread))).uppercased()
    }

    private func label(kwrite: Int) -> String {
        if kwrite < 0 { return "—" }
        return cString(kfd27_kwrite_name(Int32(kwrite))).uppercased()
    }
}

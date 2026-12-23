import Foundation
import Darwin

/// Whether a mechanism is usable on this exact iOS version/build.
enum SupportLevel: Equatable {
    case available
    case patched(String)
    case unsupported(String)
    case untested(String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .available: return "LIVE"
        case .patched: return "PATCHED"
        case .unsupported: return "UNSUPPORTED"
        case .untested: return "UNTESTED"
        }
    }

    var reason: String? {
        switch self {
        case .available:
            return nil
        case .patched(let why), .unsupported(let why), .untested(let why):
            return why
        }
    }
}

struct IOSVersionInfo: Equatable {
    let major: Int
    let minor: Int
    let patch: Int
    let build: String
    let deviceModel: String

    var versionString: String {
        patch > 0 ? "\(major).\(minor).\(patch)" : "\(major).\(minor)"
    }

    var displayVersion: String { "iOS \(versionString)" }

    var displayVersionWithBuild: String {
        build.isEmpty ? displayVersion : "\(displayVersion) (\(build))"
    }

    func atLeast(_ major: Int, _ minor: Int, _ patch: Int = 0) -> Bool {
        if self.major != major { return self.major > major }
        if self.minor != minor { return self.minor > minor }
        return self.patch >= patch
    }

    /// Matches WQAccessSafety.h's WQWorseQueryPatchedBuild.
    /// Apple patched worse_query in iOS 27.3 beta 2 (24C5049d; beta 1 was
    /// 24C5037i and still works). Every later train and every later iOS is
    /// patched; in the 24C train only beta builds before 24C5049 work.
    var worseQueryPatched: Bool {
        let chars = Array(build)
        var i = 0
        var major = 0
        while i < chars.count, let d = chars[i].wholeNumberValue {
            major = major * 10 + d
            i += 1
        }
        guard i > 0, i < chars.count else { return false }
        let train = chars[i]
        guard train >= "A", train <= "Z" else { return false }
        i += 1
        var number = 0
        var digits = 0
        while i < chars.count, let d = chars[i].wholeNumberValue, digits < 6 {
            number = number * 10 + d
            digits += 1
            i += 1
        }
        guard digits > 0 else { return false }
        if major != 24 { return major > 24 }
        if train != "C" { return train > "C" }
        return !(number >= 5000 && number < 5049)
    }

    var isBetaBuild: Bool {
        let chars = Array(build)
        var i = 0
        var number = 0
        var digits = 0
        while i < chars.count, let d = chars[i].wholeNumberValue, digits < 6 {
            number = number * 10 + d
            digits += 1
            i += 1
        }
        return digits > 0 && number >= 5000
    }

    static var current: IOSVersionInfo {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return IOSVersionInfo(
            major: os.majorVersion,
            minor: os.minorVersion,
            patch: os.patchVersion,
            build: IOSRuntime.kernOSVersion(),
            deviceModel: IOSRuntime.hwMachine()
        )
    }
}

enum RuntimeMechanism: String, CaseIterable, Identifiable {
    case facetime
    case tcc
    case kamui
    case worseQuery
    case hotd0g
    case airlift

    var id: String { rawValue }

    var title: String {
        switch self {
        case .facetime: return "FaceTime race"
        case .tcc: return "TCC race"
        case .kamui: return "KAMUI class-7"
        case .worseQuery: return "worse_query"
        case .hotd0g: return "hotd0g"
        case .airlift: return "AirLift"
        }
    }

    var detail: String {
        switch self {
        case .facetime: return "CVE-2026-132466 · FaceTime OOB sandbox escape"
        case .tcc: return "CVE-2026-132413 · TCC TOCTOU race"
        case .kamui: return "MCM part-directory symlink extension"
        case .worseQuery: return "App Group Library/Caches containment token"
        case .hotd0g: return "siriactionsd bookmark + PhotosFileProvider"
        case .airlift: return "AirTraffic / ATAirlock FeatureFlags channel"
        }
    }

    var icon: String {
        switch self {
        case .facetime: return "video.fill"
        case .tcc: return "hand.raised.fill"
        case .kamui: return "point.3.connected.trianglepath.dotted"
        case .worseQuery: return "link"
        case .hotd0g: return "dog.fill"
        case .airlift: return "antenna.radiowaves.left.and.right"
        }
    }

    var support: SupportLevel { IOSRuntime.support(for: self) }
}

enum IOSRuntime {
    static let version = IOSVersionInfo.current

    static var versionLabel: String { version.displayVersion }
    static var versionBuildLabel: String { version.displayVersionWithBuild }

    static func kernOSVersion() -> String {
        var size = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size + 1)
        guard sysctlbyname("kern.osversion", &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }

    static func hwMachine() -> String {
        var size = 0
        guard sysctlbyname("hw.machine", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size + 1)
        guard sysctlbyname("hw.machine", &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }

    // MARK: - Escape / exploit version windows

    static var faceTimeSupport: SupportLevel {
        if version.atLeast(27, 2) {
            return .patched("Fixed in iOS 27.2 — skipped on \(versionLabel)")
        }
        return .available
    }

    static var tccSupport: SupportLevel {
        if version.atLeast(27, 1) {
            return .patched("Fixed in iOS 27.1 — skipped on \(versionLabel)")
        }
        return .available
    }

    static var kamuiSupport: SupportLevel {
        if version.major < 26 {
            return .unsupported("KAMUI class-7 targets iOS 26 and iOS 27")
        }
        return .available
    }

    static var worseQuerySupport: SupportLevel {
        if version.worseQueryPatched {
            return .patched("Patched in iOS 27.3 beta 2 (24C5049d+); this build is \(version.build.isEmpty ? versionLabel : version.build)")
        }
        return .available
    }

    static var hotdogSupport: SupportLevel {
        if version.major < 15 {
            return .unsupported("hotd0g supports iOS 15 and later")
        }
        if version.major > 27 || (version.major == 27 && version.minor > 3) {
            return .patched("hotd0g is verified through iOS 27.3 RC — blocked on \(versionLabel)")
        }
        return .available
    }

    static var airliftSupport: SupportLevel {
        if version.atLeast(27, 2) {
            return .patched("Fixed in iOS 27.2 beta 3 — blocked on \(versionLabel)")
        }
        if version.major < 27 {
            return .unsupported("AirLift targets iOS 27.0 – 27.2 beta 2")
        }
        return .available
    }

    static var autoEscapeSupport: SupportLevel {
        let chain = [faceTimeSupport, tccSupport, kamuiSupport]
        if chain.contains(where: { $0.isAvailable }) { return .available }
        return .unsupported("Every sandbox escape in the auto chain is unavailable on \(versionLabel)")
    }

    static var mdcLeaseAvailable: Bool {
        faceTimeSupport.isAvailable || tccSupport.isAvailable || kamuiSupport.isAvailable
    }

    static var skinWriteRequiresKAMUI: Bool {
        !faceTimeSupport.isAvailable && !tccSupport.isAvailable
    }

    static var airliftUsableWithPairing: Bool { airliftSupport.isAvailable }

    static func support(for mechanism: RuntimeMechanism) -> SupportLevel {
        switch mechanism {
        case .facetime: return faceTimeSupport
        case .tcc: return tccSupport
        case .kamui: return kamuiSupport
        case .worseQuery: return worseQuerySupport
        case .hotd0g: return hotdogSupport
        case .airlift: return airliftSupport
        }
    }

    // MARK: - Kernel primitive version windows

    static var kernelLayoutSupport: SupportLevel {
        version.atLeast(27, 1) ? .patched("Fixed in iOS 27.1") : .available
    }

    static var fscompSupport: SupportLevel {
        version.atLeast(27, 2) ? .patched("Fixed in iOS 27.2") : .available
    }

    static var lograceSupport: SupportLevel {
        version.atLeast(27, 2) ? .patched("Fixed in iOS 27.2") : .available
    }

    static var aveSupport: SupportLevel {
        if version.build.lowercased() == "24a5380h" { return .available }
        return .patched("Only live on iOS 27.0 beta 3 (24A5380h); fixed in later builds")
    }

    static var blockedMechanismSummary: [RuntimeMechanism] {
        RuntimeMechanism.allCases.filter { !$0.support.isAvailable }
    }
}

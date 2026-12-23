import Foundation
import Combine
import CoreFoundation
import Darwin

enum SolariumError: LocalizedError {
    case hotd0gUnavailable(code: Int64, status: String, identity: String?)
    case preferencesUnreadable(String)
    case preferencesUnwritable(String)
    case verificationFailed(String)

    var errorDescription: String? {
        switch self {
        case let .hotd0gUnavailable(_, status, identity):
            var text = "Path grant failed: \(status)"
            if let identity, !identity.isEmpty {
                text += "\n\(identity)"
            }
            return text
        case let .preferencesUnreadable(message):
            return "Could not read preferences: \(message)"
        case let .preferencesUnwritable(message):
            return "Could not write preferences: \(message)"
        case let .verificationFailed(message):
            return "Preferences write was not verified: \(message)"
        }
    }
}

/// Writes the iOS 27 Liquid Glass switches into the real preference files.
///
/// Two preference domains matter:
///  - `.GlobalPreferences` (all UIKit / SwiftUI / DesignLibrary keys, plus the
///    SB* keys through the NSGlobalDomain search chain)
///  - `com.apple.springboard` (the native home of SBHomeScreenDefaults keys such
///    as SBDisableSpecularEverywhere and SBDisableFolderSpecular; iOS 27 is
///    inconsistent about inheriting them from GlobalPreferences)
///
/// Both the mobile Library Preferences copy and the Managed Preferences copy are
/// written when reachable (Nugget/lara use Managed Preferences; v1.2.0/Facet use
/// the mobile Library copy, which is the one that works after respring on iOS 27).
///
/// Direct plist edits bypass cfprefsd, which caches shared domains in RAM and can
/// overwrite the file or serve stale values to a freshly-respawned SpringBoard.
/// Every read/write therefore flushes cfprefsd through
/// `_CFPreferencesFlushCachesForIdentifier` (the same XPC op Facet uses) and
/// re-asserts changed files over several rounds, like Samae's UIKit writer.
final class SolariumManager: ObservableObject {
    enum PreferenceDomain: String {
        case global = ".GlobalPreferences"
        case springboard = "com.apple.springboard"

        var plistName: String { rawValue + ".plist" }
    }

    struct Target: Identifiable, Hashable {
        let id: String
        let label: String
        let grantRoot: String
        let path: String
        let domain: PreferenceDomain
        let backupBaseName: String
    }

    static let targets: [Target] = [
        Target(
            id: "managed-global",
            label: "Managed · .GlobalPreferences",
            grantRoot: "/private/var/Managed Preferences/mobile",
            path: "/private/var/Managed Preferences/mobile/.GlobalPreferences.plist",
            domain: .global,
            backupBaseName: "ManagedGlobalPreferences"
        ),
        Target(
            id: "mobile-global",
            label: "mobile Library · .GlobalPreferences",
            grantRoot: "/private/var/mobile/Library",
            path: "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist",
            domain: .global,
            backupBaseName: "MobileGlobalPreferences"
        ),
        Target(
            id: "managed-springboard",
            label: "Managed · com.apple.springboard",
            grantRoot: "/private/var/Managed Preferences/mobile",
            path: "/private/var/Managed Preferences/mobile/com.apple.springboard.plist",
            domain: .springboard,
            backupBaseName: "ManagedSpringBoard"
        ),
        Target(
            id: "mobile-springboard",
            label: "mobile Library · com.apple.springboard",
            grantRoot: "/private/var/mobile/Library",
            path: "/private/var/mobile/Library/Preferences/com.apple.springboard.plist",
            domain: .springboard,
            backupBaseName: "MobileSpringBoard"
        )
    ]

    static let preferencesPath = "/private/var/Managed Preferences/mobile/.GlobalPreferences.plist"

    enum Category: String {
        case primary
        case borders
        case optional
    }

    struct ToggleSpec: Identifiable, Hashable {
        let id: String
        let title: String
        let detail: String
        let category: Category
        /// A double key whose "on" value is 0.0.
        var isNumericZero: Bool = false
        /// Boolean keys normally turn on by writing `true`; a few (SolariumAllowHDR)
        /// turn the feature off by writing `false`.
        var onBoolValue: Bool = true

        var isSpringBoardKey: Bool { id.hasPrefix("SB") }

        func applies(to domain: PreferenceDomain) -> Bool {
            if domain == .global { return true }
            return isSpringBoardKey
        }
    }

    static let disableGlassKeys = [
        "com.apple.SwiftUI.DisableSolarium",
        "SolariumForceFallback"
    ]

    static let toggles: [ToggleSpec] = [
        ToggleSpec(
            id: "com.apple.SwiftUI.DisableSolarium",
            title: "Disable Liquid Glass (SwiftUI)",
            detail: "System-wide SwiftUI opt-out. The original Nugget Disable Solarium switch.",
            category: .primary
        ),
        ToggleSpec(
            id: "SolariumForceFallback",
            title: "Solarium Force Fallback",
            detail: "Forces the pre-Liquid Glass rendering path. Paired with DisableSolarium; the two most reliable switches.",
            category: .primary
        ),
        ToggleSpec(
            id: "UISolariumFloatingContentViewUnfocusedBorderOpacity",
            title: "Zero unfocused border opacity",
            detail: "Writes 0.0. Removes the outline border on UIKit floating content views — the remaining Control Center tile borders.",
            category: .borders,
            isNumericZero: true
        ),
        ToggleSpec(
            id: "UISolariumFloatingContentViewUnfocusedBorderWidth",
            title: "Zero unfocused border width",
            detail: "Writes 0.0 (default is 1.0). Removes the border stroke itself, so no outline is left even where the opacity key is ignored.",
            category: .borders,
            isNumericZero: true
        ),
        ToggleSpec(
            id: "UISolariumFloatingContentViewSpecularHighlightOpacity",
            title: "Zero specular highlight opacity",
            detail: "Writes 0.0. Removes the bright specular highlight edge on Control Center / floating UI.",
            category: .borders,
            isNumericZero: true
        ),
        ToggleSpec(
            id: "SBDisableFolderSpecular",
            title: "Remove folder rim highlight",
            detail: "Strips the specular highlight border around Home Screen folders while keeping glass blur. Written to GlobalPreferences and com.apple.springboard.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBUseFlatIconsEverywhere",
            title: "Flat Home Screen icons",
            detail: "Disables layered glass sheen on app icons; targets the remaining icon edge borders. Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBDisableSpecularEverywhere",
            title: "Remove specular highlights everywhere",
            detail: "Suppresses Liquid Glass specular shine rims across all SpringBoard surfaces (CC, folders, icons, Dock, widgets). Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBDisableSpecularEverywhereUsingLSSAssertion",
            title: "Specular removal LSS assertion",
            detail: "Companion SpringBoard key Facet sets together with SBDisableSpecularEverywhere; also disables moving specular reflections.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBDisableDockSpecular",
            title: "Remove Dock rim highlight",
            detail: "Strips the bright specular border on the Home Screen Dock. Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBDisableWidgetSpecular",
            title: "Remove widget rim highlight",
            detail: "Strips the specular highlight rim around Home Screen widgets. Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBExcludeAllClearGlassShadows",
            title: "Remove clear glass drop shadows",
            detail: "Removes the dark drop shadows behind clear Liquid Glass elements. Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SBDisallowGlassButtons",
            title: "Disallow glass buttons",
            detail: "Stops SpringBoard buttons (including Control Center controls) from using the Liquid Glass material. Written to both domains.",
            category: .borders
        ),
        ToggleSpec(
            id: "SolariumDisableOuterRefraction",
            title: "Disable outer refraction rim",
            detail: "Removes the bright refraction/edge bending around Liquid Glass surfaces — the remaining shiny outline on folders, icons and panels.",
            category: .borders
        ),
        ToggleSpec(
            id: "SolariumAllowHDR",
            title: "Disable Solarium HDR shine",
            detail: "Writes false. Stops Liquid Glass surfaces from using extra-bright HDR specular highlights.",
            category: .borders,
            onBoolValue: false
        ),
        ToggleSpec(
            id: "SBDisableGlassDock",
            title: "Disable Liquid Glass Dock",
            detail: "Reverts the Home Screen Dock from Liquid Glass back to the classic frosted blur bar. Written to both domains.",
            category: .optional
        ),
        ToggleSpec(
            id: "SBDisallowGlassTime",
            title: "No Liquid Clock",
            detail: "Disallows the Liquid Glass lock-screen clock. Written to both domains.",
            category: .optional
        ),
        ToggleSpec(
            id: "SBDisallowGlassLockScreen",
            title: "No Liquid Glass Lock Screen",
            detail: "Turns off Liquid Glass treatment across Lock Screen controls. Written to both domains.",
            category: .optional
        ),
        ToggleSpec(
            id: "SBExcludeDockShadow",
            title: "Remove Dock shadow",
            detail: "Removes the dark shadow beneath the Home Screen Dock. Written to both domains.",
            category: .optional
        ),
        ToggleSpec(
            id: "SBExcludeSearchShadow",
            title: "Remove Search button shadow",
            detail: "Removes the dark shadow beneath the Home Screen Search button. Written to both domains.",
            category: .optional
        ),
        ToggleSpec(
            id: "UISolariumForceFallback",
            title: "UIKit Solarium Force Fallback",
            detail: "UIKit-side companion for SolariumForceFallback; frosted gray fallback material.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.SwiftUI.IgnoreSolariumLinkedOnCheck",
            title: "Ignore Solarium Linked-On Check",
            detail: "Lets older linked SDK paths pass the glass gate. Usually off when disabling Liquid Glass.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumEnableHomeScreenExteriorEffects",
            title: "Home Screen exterior effects",
            detail: "Solarium home-screen exterior lighting/effects key.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumNoBlurReducedFrost",
            title: "Less-frosted glass without blur",
            detail: "Uses the reduced-frost glass path without full blur.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumForceIntelligence",
            title: "Hidden glass option",
            detail: "Forces the Solarium intelligence glass rendering path.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumForceEnhancedSpeculars",
            title: "Stronger glass reflections",
            detail: "Forces enhanced specular highlights on Solarium surfaces.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.SwiftUI.IgnoreSolariumHardwareCheck",
            title: "Glass without hardware check",
            detail: "Bypasses the SwiftUI Solarium hardware gate.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.SwiftUI.IgnoreSolariumOptOut",
            title: "Glass in apps that opt out",
            detail: "Applies Solarium to apps that set the opt-out flag.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumIncreasedDiffusion",
            title: "Softer glass backgrounds",
            detail: "Increases diffusion behind Solarium glass surfaces.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumUseDisplayAngle",
            title: "Tilt-based glass lighting",
            detail: "Uses display angle for Solarium specular lighting.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumTintMask",
            title: "Glass tint layer",
            detail: "Toggles the Solarium tint mask layer.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumBackgroundFilter",
            title: "Glass background filter",
            detail: "Toggles the Solarium background filter.",
            category: .optional
        ),
        ToggleSpec(
            id: "SolariumHighlightWhite",
            title: "Glass highlight brightness",
            detail: "Toggles the white specular highlight layer.",
            category: .optional
        ),
        ToggleSpec(
            id: "EnableSolariumCompactChrome",
            title: "Compact Solarium chrome",
            detail: "Enables the compact Solarium chrome layout option.",
            category: .optional
        ),
        ToggleSpec(
            id: "DisableSolariumCompactChrome",
            title: "Disable compact Solarium chrome",
            detail: "Disables the compact Solarium chrome layout option.",
            category: .optional
        ),
        ToggleSpec(
            id: "ReduceHighlightingEffectsEnabled",
            title: "Reduce highlighting effects",
            detail: "Turns down the global highlighting effect pass.",
            category: .optional
        ),
        ToggleSpec(
            id: "SBDisableIconOutline",
            title: "Disable icon outline",
            detail: "Removes the extra SpringBoard icon outline layer.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.SwiftUI.FlexiGlassMacOS",
            title: "FlexiGlass macOS",
            detail: "SwiftUI FlexiGlass macOS-mode rendering flag.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.SwiftUI.FlexiGlassMacOSPointer",
            title: "FlexiGlass macOS pointer",
            detail: "SwiftUI FlexiGlass macOS pointer-mode rendering flag.",
            category: .optional
        ),
        ToggleSpec(
            id: "com.apple.UIKit.InvisibilitySuppressesGlass",
            title: "Invisibility suppresses glass",
            detail: "UIKit: hidden/invisible views suppress their glass material.",
            category: .optional
        ),
        ToggleSpec(
            id: "EnableGlassEffectBridgeLayers",
            title: "Enable glass effect bridge layers",
            detail: "Uses bridged CALayer backing for glass effects.",
            category: .optional
        ),
        ToggleSpec(
            id: "EnableGaussianGlassEffectBridgeLayers",
            title: "Enable Gaussian glass bridge layers",
            detail: "Uses Gaussian-filtered bridged layers for glass effects.",
            category: .optional
        ),
        ToggleSpec(
            id: "UnifiedSystemBackgroundColorsEnabled",
            title: "Unified system background colors",
            detail: "Uses the unified system background color pipeline.",
            category: .optional
        ),
        ToggleSpec(
            id: "UnaryGlassContainerEnabled",
            title: "Unary glass container",
            detail: "Uses the unary glass container path.",
            category: .optional
        ),
        ToggleSpec(
            id: "blurFillExperiment",
            title: "Blur fill experiment",
            detail: "Turns on the blur-fill glass experiment.",
            category: .optional
        ),
        ToggleSpec(
            id: "GlassVisualDebug",
            title: "Glass visual debug",
            detail: "Shows the Solarium glass debug overlay.",
            category: .optional
        ),
        ToggleSpec(
            id: "GlassVisualWarnings",
            title: "Glass visual warnings",
            detail: "Shows Solarium glass visual warnings.",
            category: .optional
        )
    ]

    static var borderKeys: [String] {
        toggles.filter { $0.category == .borders }.map { $0.id }
    }

    @Published private(set) var hasAccess = false
    @Published private(set) var mdcFallbackActive = false
    @Published private(set) var isReading = false
    @Published private(set) var isWriting = false
    @Published private(set) var carrierReady = false
    @Published private(set) var carrierStateText = "Unknown"
    @Published private(set) var appGroups: [String] = []
    @Published private(set) var hotd0gStatusText = "Not probed yet"
    @Published private(set) var identityProblem: String?
    @Published private(set) var preferencesExists = false
    @Published private(set) var pending: [String: Bool] = [:]
    @Published private(set) var loadedValues: [String: Bool] = [:]
    @Published private(set) var needsSyncKeys: Set<String> = []
    @Published private(set) var lastBackupName: String?
    @Published private(set) var targetStatusLines: [String] = []
    @Published private(set) var readableTargets: Set<String> = []
    @Published private(set) var cfprefsdFlushAvailable = false
    @Published var statusText = "Not connected to mobile preferences."
    @Published var errorText: String?

    private var grantHandles: [String: Int64] = [:]
    private var mdcFallbackRoots: Set<String> = []
    private let lock = NSLock()

    // MARK: - cfprefsd synchronization

    private typealias CFPreferencesFlushFn = @convention(c) (CFString, CFString) -> Void

    private static let cfPrefsFlushFn: CFPreferencesFlushFn? = {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let sym = dlsym(rtldDefault, "_CFPreferencesFlushCachesForIdentifier") else {
            return nil
        }
        return unsafeBitCast(sym, to: CFPreferencesFlushFn.self)
    }()

    /// Asks cfprefsd (`handleFlushSourceForDomainMessage:`, XPC op 4) to flush
    /// pending dirty values, drop its cached `_plist`/fd, and bump the shared
    /// memory generation counter so running processes (including a freshly
    /// respawned SpringBoard) reload from disk.
    /// Returns false when the private symbol is unavailable on this OS build.
    @discardableResult
    private static func flushPreferencesDaemon(domain: PreferenceDomain) -> Bool {
        guard let flush = cfPrefsFlushFn else { return false }
        if domain == .global {
            flush(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser)
            // Some iOS 27 builds key the global flush on the literal domain name.
            flush(".GlobalPreferences" as CFString, kCFPreferencesCurrentUser)
        } else {
            flush(domain.rawValue as CFString, kCFPreferencesCurrentUser)
        }
        return true
    }

    private static func probePreferenceDomain(domain: PreferenceDomain, key: String? = nil) {
        guard let key, !key.isEmpty else { return }
        if domain == .global {
            _ = CFPreferencesCopyValue(
                key as CFString,
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            )
        } else {
            _ = CFPreferencesCopyValue(
                key as CFString,
                domain.rawValue as CFString,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            )
        }
    }

    // MARK: - hotd0g state

    func refreshHotd0gState() {
        appGroups = fl_app_groups()
        cfprefsdFlushAvailable = Self.cfPrefsFlushFn != nil
        let state = wq_hotdog_carrier_state().rawValue
        switch state {
        case 2:
            carrierStateText = "Ready"
        case 1:
            carrierStateText = "Unchecked — will search on first grant"
        default:
            carrierStateText = "Missing — choose a folder under On My iPhone as carrier"
        }
        carrierReady = wq_hotdog_has_carrier()
        hotd0gStatusText = wq_hotdog_status()
        identityProblem = wq_hotdog_identity_problem()
        if appGroups.isEmpty && !identityProblem.isNullOrEmpty {
            errorText = identityProblem
        }
    }

    /// Supplies a FileProvider carrier bookmark from a folder the user picked
    /// under On My iPhone / iCloud Drive. The folder itself is not read.
    @discardableResult
    func setCarrierFolder(_ url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        let ok = wq_hotdog_set_carrier_url(url)
        refreshHotd0gState()
        if ok {
            errorText = nil
            statusText = "Carrier folder saved: \(url.lastPathComponent). Tap Read preferences."
            LogCenter.shared.append("[Solarium] hotd0g carrier saved: \(url.path)")
        } else {
            errorText = "hotd0g rejected that carrier folder. Choose a folder under On My iPhone in the Files app (or initialize iCloud Drive) and try again. \(wq_hotdog_status())"
        }
        return ok
    }

    private func releaseHandle(_ handle: Int64) {
        guard handle >= 0 else { return }
        typealias ReleaseFn = @convention(c) (Int64) -> Void
        let rtld = UnsafeMutableRawPointer(bitPattern: -2)
        if let sym = dlsym(rtld, "sandbox_extension_release") {
            let release = unsafeBitCast(sym, to: ReleaseFn.self)
            _ = release(handle)
        }
    }

    private func ensureGrant(for root: String) throws {
        lock.lock()
        let existing = grantHandles[root] ?? -1
        lock.unlock()
        if existing >= 0 { return }

        // hotd0g first for preference roots. With the synthetic own-container
        // carrier, PhotosFileProvider traversal grants /var/mobile/Library
        // read-write without the user picking a folder. worse_query's class-7
        // token does not reliably cover Library/Preferences or Managed
        // Preferences, and MDC/KAMUI is MCM-only, so both are fallbacks.
        var hdHandle: Int64 = -1
        var hdStatus = "skipped"
        var identity: String?
        if IOSRuntime.hotdogSupport.isAvailable {
            hdHandle = wq_hotdog_token(root)
            if hdHandle >= 0 && wq_hotdog_last_token_readwrite() {
                lock.lock()
                grantHandles[root] = hdHandle
                mdcFallbackRoots.remove(root)
                lock.unlock()
                LogCenter.shared.append("[Solarium] hotd0g RW granted \(root) (handle \(hdHandle))")
                return
            }
            if hdHandle >= 0 { releaseHandle(hdHandle) }
            hdStatus = wq_hotdog_status()
            identity = wq_hotdog_identity_problem()
        } else {
            hdStatus = IOSRuntime.hotdogSupport.reason ?? "unsupported on \(IOSRuntime.versionLabel)"
            LogCenter.shared.append("[Solarium] hotd0g skipped: \(hdStatus)")
        }
        let hdRW = hdHandle >= 0 ? wq_hotdog_last_token_readwrite() : false

        // worse_query: App Group token, no carrier. Keep as second route when live.
        var wqDetail = "skipped"
        if IOSRuntime.worseQuerySupport.isAvailable {
            let wqHandle = fl_worse_query_grant(root)
            if wqHandle >= 0 && fl_worse_query_last_readwrite() {
                lock.lock()
                grantHandles[root] = wqHandle
                mdcFallbackRoots.remove(root)
                lock.unlock()
                LogCenter.shared.append("[Solarium] worse_query RW granted \(root) (handle \(wqHandle))")
                return
            }
            if wqHandle >= 0 { releaseHandle(wqHandle) }
            wqDetail = fl_worse_query_status()
        } else {
            wqDetail = IOSRuntime.worseQuerySupport.reason ?? "patched on \(IOSRuntime.versionLabel)"
            LogCenter.shared.append("[Solarium] worse_query skipped: \(wqDetail)")
        }

        // AirLift AirTraffic channel: arbitrary path read/write when paired and not patched.
        let airliftReady = IOSRuntime.airliftSupport.isAvailable && airliftPairingPath() != nil
        let mdcOpen = mdc_status().active
        if airliftReady || mdcOpen {
            lock.lock()
            mdcFallbackRoots.insert(root)
            lock.unlock()
            let route = airliftReady ? "AirLift" : "KAMUI"
            LogCenter.shared.append("[Solarium] hotd0g (\(hdStatus), rw=\(hdRW)) and worse_query (\(wqDetail)) unavailable; using \(route) fallback for \(root)")
            return
        }

        let detail = "hotd0g: \(hdStatus) (rw=\(hdRW))\nworse_query: \(wqDetail)\nAirLift: no pairing file; escape fallback: not open (KAMUI is MCM-only and cannot reach Library/Preferences)"
        LogCenter.shared.append("[Solarium] grant failed for \(root): \(detail.replacingOccurrences(of: "\n", with: " | "))")
        throw SolariumError.hotd0gUnavailable(code: hdHandle, status: detail, identity: identity)
    }

    private func preferenceRoot(for path: String) -> String? {
        let managed = "/private/var/Managed Preferences/mobile"
        let mobile = "/private/var/mobile/Library"
        if path.hasPrefix(managed) { return managed }
        if path.hasPrefix(mobile) { return mobile }
        return nil
    }

    private func isMDCFallback(path: String) -> Bool {
        guard let root = preferenceRoot(for: path) else { return false }
        lock.lock()
        let value = mdcFallbackRoots.contains(root)
        lock.unlock()
        return value
    }

    private func airliftPairingPath() -> String? {
        let path = PairingController.pairingFilePath()
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        return size > 0 ? path : nil
    }

    private func readViaAirlift(path: String) -> Data? {
        guard IOSRuntime.airliftSupport.isAvailable else { return nil }
        guard let pairing = airliftPairingPath() else { return nil }
        do {
            let data = try AirliftClient.shared.readFile(pairingPath: pairing, iosPath: path, log: nil)
            LogCenter.shared.append("[Solarium] read \(path) via AirLift")
            return data
        } catch {
            LogCenter.shared.append("[Solarium] AirLift read failed for \(path): \(error.localizedDescription)")
            return nil
        }
    }

    private func writeViaAirlift(data: Data, to path: String) -> Bool {
        guard IOSRuntime.airliftSupport.isAvailable else { return false }
        guard let pairing = airliftPairingPath() else { return false }
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("plug-solarium-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: stage, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: stage) }
            let url = URL(fileURLWithPath: path)
            try data.write(to: stage.appendingPathComponent(url.lastPathComponent), options: .atomic)
            try AirliftClient.shared.writeDirectory(
                pairingPath: pairing,
                sourceDir: stage.path,
                targetDir: url.deletingLastPathComponent().path,
                log: nil
            )
            LogCenter.shared.append("[Solarium] wrote \(path) via AirLift")
            return true
        } catch {
            LogCenter.shared.append("[Solarium] AirLift write failed for \(path): \(error.localizedDescription)")
            return false
        }
    }

    private func markMDCFallback(path: String) {
        guard let root = preferenceRoot(for: path) else { return }
        lock.lock()
        mdcFallbackRoots.insert(root)
        lock.unlock()
    }

    private static func boolFrom(_ value: Any?) -> Bool? {
        guard let value else { return nil }
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue
        }
        if type(of: value) == Bool.self, let bool = value as? Bool {
            return bool
        }
        return nil
    }

    private static func isZeroNumber(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return false
        }
        return number.doubleValue == 0.0
    }

    private static func toggleValue(_ spec: ToggleSpec, in dict: [String: Any]) -> Bool {
        if spec.isNumericZero { return isZeroNumber(dict[spec.id]) }
        guard let value = boolFrom(dict[spec.id]) else { return false }
        return value == spec.onBoolValue
    }

    private func readPreferencesDict(at path: String, domain: PreferenceDomain, flush: Bool = true) throws -> (dict: [String: Any], data: Data?) {
        let url = URL(fileURLWithPath: path)
        if flush {
            Self.flushPreferencesDaemon(domain: domain)
        }
        let data: Data?
        if isMDCFallback(path: path) {
            if let mdcData = mdc_read_file(path) {
                data = mdcData
            } else if let airData = readViaAirlift(path: path) {
                data = airData
            } else {
                let mdcError = mdc_last_error()
                if mdcError.localizedCaseInsensitiveContains("No such file") ||
                    mdcError.localizedCaseInsensitiveContains("not found") {
                    return ([:], nil)
                }
                throw SolariumError.preferencesUnreadable("\(path): escape: \(mdcError); AirLift: \(airliftPairingPath() == nil ? "no pairing file" : "read failed")")
            }
        } else {
            do {
                data = try Data(contentsOf: url)
            } catch let error as NSError {
                if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
                    if let airData = readViaAirlift(path: path) {
                        data = airData
                    } else {
                        return ([:], nil)
                    }
                } else if let airData = readViaAirlift(path: path) {
                    data = airData
                } else {
                    throw SolariumError.preferencesUnreadable("\(path): \(error.localizedDescription)")
                }
            }
        }

        guard let data else { return ([:], nil) }
        guard !data.isEmpty else { return ([:], data) }

        do {
            let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            guard let dict = object as? [String: Any] else {
                throw SolariumError.preferencesUnreadable("\(path): root is not a dictionary")
            }
            return (dict, data)
        } catch let error as SolariumError {
            throw error
        } catch {
            throw SolariumError.preferencesUnreadable("\(path): \(error.localizedDescription)")
        }
    }

    /// In-place POSIX write: no temp file and no pre-truncate before bytes land.
    /// Foundation's atomic write needs directory create/rename rights the narrow
    /// hotd0g token does not grant, which produced "You don't have permission
    /// to save the file ... in the folder Preferences".
    private func writeDirectPOSIX(_ data: Data, to path: String) throws {
        let cpath = path
        var fd: Int32 = -1
        repeat { fd = open(cpath, O_WRONLY | O_CLOEXEC) } while fd < 0 && errno == EINTR
        if fd < 0 && errno == ENOENT {
            repeat { fd = open(cpath, O_CREAT | O_WRONLY | O_CLOEXEC, 0o644) } while fd < 0 && errno == EINTR
        }
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [
                NSLocalizedDescriptionKey: String(cString: strerror(errno))
            ])
        }
        defer { close(fd) }
        var ok = true
        var errCode: Int32 = 0
        data.withUnsafeBytes { raw in
            var remaining = raw.count
            var ptr = raw.baseAddress
            while remaining > 0 {
                guard let base = ptr else { break }
                let n = write(fd, base, remaining)
                if n < 0 && errno == EINTR { continue }
                if n <= 0 { errCode = n < 0 ? errno : EIO; ok = false; break }
                remaining -= n
                ptr = base.advanced(by: n)
            }
        }
        if !ok {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errCode), userInfo: [
                NSLocalizedDescriptionKey: "write: \(String(cString: strerror(errCode)))"
            ])
        }
        if ftruncate(fd, off_t(data.count)) != 0 {
            let e = errno
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(e), userInfo: [
                NSLocalizedDescriptionKey: "ftruncate: \(String(cString: strerror(e)))"
            ])
        }
        if fsync(fd) != 0 {
            let e = errno
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(e), userInfo: [
                NSLocalizedDescriptionKey: "fsync: \(String(cString: strerror(e)))"
            ])
        }
    }

    /// Direct in-place write through the granted directory, then fallbacks.
    private func writePreferencesData(_ data: Data, to path: String) throws {
        if isMDCFallback(path: path) {
            if mdc_write_file(path, data, true) { return }
            if writeViaAirlift(data: data, to: path) { return }
            throw SolariumError.preferencesUnwritable("\(path): escape: \(mdc_last_error()); AirLift: \(airliftPairingPath() == nil ? "no pairing file" : "write failed")")
        }
        do {
            try writeDirectPOSIX(data, to: path)
            return
        } catch let directError as NSError {
            // Fallback 1: AirLift AirTraffic write channel (reliable when paired).
            if writeViaAirlift(data: data, to: path) {
                markMDCFallback(path: path)
                LogCenter.shared.append("[Solarium] direct write denied for \(path); wrote through AirLift instead")
                return
            }
            // Fallback 2: MDC/KAMUI lease (kept for compatibility; MCM paths only).
            if mdc_status().active, mdc_write_file(path, data, true) {
                markMDCFallback(path: path)
                LogCenter.shared.append("[Solarium] direct write denied for \(path); wrote through the escape fallback instead")
                return
            }
            throw SolariumError.preferencesUnwritable("\(path): \(directError.localizedDescription); escape fallback: \(mdc_status().active ? mdc_last_error() : "escape not open"); AirLift: \(airliftPairingPath() == nil ? "no pairing file" : "write failed")")
        }
    }

    private struct TargetState {
        let target: Target
        let dict: [String: Any]
        let data: Data?
        let line: String
        let ok: Bool
    }

    private func computeLoadedState(from states: [TargetState]) -> (values: [String: Bool], needsSync: Set<String>) {
        let okStates = states.filter { $0.ok }
        var values: [String: Bool] = [:]
        var needsSync: Set<String> = []
        for spec in Self.toggles {
            // Compare only copies that actually exist. A missing domain file is
            // not a conflicting value; it simply inherits the system default.
            let applicable = okStates.filter { $0.target.domain.supports(spec) && $0.data != nil }
            guard !applicable.isEmpty else {
                values[spec.id] = false
                continue
            }
            let statesForSpec = applicable.map { Self.toggleValue(spec, in: $0.dict) }
            values[spec.id] = statesForSpec.contains(true)
            if Set(statesForSpec).count > 1 {
                needsSync.insert(spec.id)
            }
        }
        return (values, needsSync)
    }

    private func statusLine(for state: TargetState) -> String {
        let target = state.target
        let specs = Self.toggles.filter { target.domain.supports($0) }
        let active = specs.filter { Self.toggleValue($0, in: state.dict) }.count
        let fileName = URL(fileURLWithPath: target.path).lastPathComponent
        if let data = state.data {
            return "\(target.label): read \(fileName) (\(data.count) bytes, \(active)/\(specs.count) relevant keys true)"
        }
        return "\(target.label): \(fileName) does not exist yet (0/\(specs.count) keys)"
    }

    // MARK: - Read

    func readPreferences() {
        guard !isReading, !isWriting else { return }
        isReading = true
        errorText = nil
        statusText = "Reading .GlobalPreferences + com.apple.springboard copies…"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            var states: [TargetState] = []
            for target in Self.targets {
                do {
                    try self.ensureGrant(for: target.grantRoot)
                    let (dict, data) = try self.readPreferencesDict(at: target.path, domain: target.domain)
                    let state = TargetState(target: target, dict: dict, data: data, line: "", ok: true)
                    states.append(TargetState(target: target, dict: dict, data: data, line: self.statusLine(for: state), ok: true))
                } catch {
                    states.append(TargetState(
                        target: target,
                        dict: [:],
                        data: nil,
                        line: "\(target.label): FAILED — \(error.localizedDescription)",
                        ok: false
                    ))
                }
            }

            let (diskValues, needsSync) = self.computeLoadedState(from: states)
            let lines = states.map(\.line)
            let readable = Set(states.filter { $0.ok }.map { $0.target.id })
            let didReadAny = !readable.isEmpty

            DispatchQueue.main.async {
                self.isReading = false
                self.hasAccess = didReadAny
                self.lock.lock()
                self.mdcFallbackActive = !self.mdcFallbackRoots.isEmpty
                self.lock.unlock()
                self.readableTargets = readable
                self.preferencesExists = states.contains { $0.data != nil }
                self.loadedValues = diskValues
                self.pending = diskValues
                self.needsSyncKeys = needsSync
                self.targetStatusLines = lines
                self.refreshHotd0gState()

                if didReadAny {
                    let onCount = diskValues.values.filter { $0 }.count
                    let syncNote = needsSync.isEmpty ? "" : " \(needsSync.count) key(s) differ between copies — tap Apply to sync them."
                    self.statusText = "Read \(readable.count) of \(Self.targets.count) copies — \(onCount) of \(Self.toggles.count) known switches active.\(syncNote)"
                    self.errorText = lines.contains { $0.contains("FAILED") } ? lines.filter { $0.contains("FAILED") }.joined(separator: "\n") : nil
                } else {
                    self.statusText = "Reading preferences failed for every copy."
                    self.errorText = lines.joined(separator: "\n")
                }
                for line in lines {
                    LogCenter.shared.append("[Solarium] \(line)")
                }
            }
        }
    }

    // MARK: - Edit / apply

    func isPrimaryEnabled() -> Bool {
        Self.disableGlassKeys.allSatisfy { pending[$0] == true }
    }

    func setPrimaryEnabled(_ enabled: Bool) {
        for key in Self.disableGlassKeys {
            pending[key] = enabled
        }
        // Turning the main disable switch on also arms the border cleanup set;
        // individual border keys can still be toggled afterwards.
        if enabled {
            for key in Self.borderKeys {
                pending[key] = true
            }
        }
    }

    func isBorderCleanupEnabled() -> Bool {
        Self.borderKeys.allSatisfy { pending[$0] == true }
    }

    func setBorderCleanupEnabled(_ enabled: Bool) {
        for key in Self.borderKeys {
            pending[key] = enabled
        }
    }

    func setToggle(id: String, enabled: Bool) {
        pending[id] = enabled
    }

    func hasPendingChanges() -> Bool {
        guard hasAccess else { return false }
        if Self.toggles.contains(where: { (pending[$0.id] ?? false) != (loadedValues[$0.id] ?? false) }) {
            return true
        }
        // A key can be true in one copy but missing in another. Keep Apply
        // available until every readable copy agrees with the pending state.
        return !needsSyncKeys.isEmpty
    }

    private func writeVerified(
        _ data: Data,
        to target: Target,
        changedSpecs: [ToggleSpec],
        wanted: [String: Bool]
    ) throws -> Bool {
        var lastError: String?
        var stableRounds = 0
        let probeKey = changedSpecs.first?.id

        for round in 1...8 {
            Self.flushPreferencesDaemon(domain: target.domain)
            try writePreferencesData(data, to: target.path)
            Self.flushPreferencesDaemon(domain: target.domain)
            Self.probePreferenceDomain(domain: target.domain, key: probeKey)
            Thread.sleep(forTimeInterval: 0.3)

            let (check, _) = try readPreferencesDict(at: target.path, domain: target.domain, flush: false)
            let matches = changedSpecs.allSatisfy { spec in
                Self.toggleValue(spec, in: check) == (wanted[spec.id] ?? false)
            }
            if matches {
                stableRounds += 1
                if stableRounds >= 2 {
                    LogCenter.shared.append("[Solarium] \(target.label) write verified + cfprefsd synced (round \(round))")
                    return true
                }
            } else {
                stableRounds = 0
                lastError = "file read back without the written values (cfprefsd may have replaced it)"
            }
            if round < 8 { Thread.sleep(forTimeInterval: 0.3) }
        }

        // One last look in case the final re-assert landed after the loop check.
        if let finalPair = try? readPreferencesDict(at: target.path, domain: target.domain, flush: false) {
            if changedSpecs.allSatisfy({ Self.toggleValue($0, in: finalPair.dict) == (wanted[$0.id] ?? false) }) {
                return true
            }
        }
        throw SolariumError.verificationFailed("\(target.label): \(lastError ?? "file kept reverting — a running process may own this domain")")
    }

    func applyPending() {
        guard !isReading, !isWriting else { return }
        let wanted = pending
        isWriting = true
        errorText = nil
        statusText = "Writing .GlobalPreferences + com.apple.springboard copies and syncing cfprefsd…"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            struct WriteResult {
                let target: Target
                let ok: Bool
                let changed: Int
                let dict: [String: Any]
                let data: Data?
                let line: String
            }

            var results: [WriteResult] = []
            var lastBackup: String?

            for target in Self.targets {
                do {
                    try self.ensureGrant(for: target.grantRoot)
                    let (original, originalData) = try self.readPreferencesDict(at: target.path, domain: target.domain)

                    // Never create a partial Managed Preferences SpringBoard
                    // plist from scratch: that store is a whole-domain file and
                    // an incomplete copy could hide unrelated SpringBoard keys.
                    // The mobile Library SpringBoard plist (the live domain
                    // SpringBoard actually persists) is the authoritative one.
                    if target.id == "managed-springboard" && originalData == nil {
                        results.append(WriteResult(
                            target: target, ok: true, changed: 0, dict: original, data: nil,
                            line: "\(target.label): file absent (skipped; no partial Managed domain created)"
                        ))
                        continue
                    }

                    if let originalData {
                        let saved = try? BackupStore.shared.save(
                            data: originalData,
                            filename: target.backupBaseName,
                            label: "pre-write"
                        )
                        if let saved { lastBackup = saved.lastPathComponent }
                    }

                    let specs = Self.toggles.filter { target.domain.supports($0) }
                    var updated = original
                    var changedSpecs: [ToggleSpec] = []
                    for spec in specs {
                        let wasOn = Self.toggleValue(spec, in: original)
                        let wantOn = wanted[spec.id] ?? false
                        if wantOn == wasOn { continue }
                        if spec.isNumericZero {
                            if wantOn {
                                updated[spec.id] = 0.0
                            } else {
                                updated.removeValue(forKey: spec.id)
                            }
                        } else if spec.onBoolValue == false {
                            // Inverted key: enabled writes false, disabled removes
                            // the override so the system default applies again.
                            if wantOn {
                                updated[spec.id] = false
                            } else {
                                updated.removeValue(forKey: spec.id)
                            }
                        } else {
                            if wantOn {
                                updated[spec.id] = true
                            } else {
                                updated.removeValue(forKey: spec.id)
                            }
                        }
                        changedSpecs.append(spec)
                    }

                    if changedSpecs.isEmpty {
                        // The file may already contain the keys while cfprefsd still
                        // serves its stale in-memory cache. Flush and probe anyway so
                        // Apply always nudges the daemon and bumps the shmem generation.
                        Self.flushPreferencesDaemon(domain: target.domain)
                        Self.probePreferenceDomain(domain: target.domain, key: specs.first?.id)
                        results.append(WriteResult(
                            target: target, ok: true, changed: 0, dict: original, data: originalData,
                            line: "\(target.label): already up to date (cfprefsd flushed)"
                        ))
                        continue
                    }

                    let data: Data
                    do {
                        data = try PropertyListSerialization.data(fromPropertyList: updated, format: .binary, options: 0)
                    } catch {
                        throw SolariumError.preferencesUnwritable("serialize: \(error.localizedDescription)")
                    }

                    do {
                        _ = try self.writeVerified(data, to: target, changedSpecs: changedSpecs, wanted: wanted)
                        let (final, finalData) = try self.readPreferencesDict(at: target.path, domain: target.domain)
                        results.append(WriteResult(
                            target: target, ok: true, changed: changedSpecs.count, dict: final, data: finalData,
                            line: "\(target.label): wrote, verified and cfprefsd-synced \(changedSpecs.count) key change(s)"
                        ))
                    } catch {
                        results.append(WriteResult(
                            target: target, ok: false, changed: 0, dict: original, data: originalData,
                            line: "\(target.label): WRITE NOT VERIFIED — \(error.localizedDescription)"
                        ))
                    }
                } catch {
                    results.append(WriteResult(
                        target: target, ok: false, changed: 0, dict: [:], data: nil,
                        line: "\(target.label): FAILED — \(error.localizedDescription)"
                    ))
                }
            }

            // One final daemon sync for both domains regardless of per-target results.
            Self.flushPreferencesDaemon(domain: .global)
            Self.flushPreferencesDaemon(domain: .springboard)
            Self.probePreferenceDomain(domain: .global, key: SolariumManager.toggles.first?.id)
            Self.probePreferenceDomain(domain: .springboard, key: SolariumManager.toggles.first?.id)

            // Re-read all four copies after syncing so the displayed state and
            // "needs sync" markers reflect what is actually on disk.
            var finalStates: [TargetState] = []
            for target in Self.targets {
                if let result = results.first(where: { $0.target.id == target.id }), result.ok {
                    let state = TargetState(target: target, dict: result.dict, data: result.data, line: "", ok: true)
                    finalStates.append(TargetState(target: target, dict: result.dict, data: result.data, line: self.statusLine(for: state), ok: true))
                } else if let result = results.first(where: { $0.target.id == target.id }) {
                    finalStates.append(TargetState(target: target, dict: [:], data: nil, line: result.line, ok: false))
                }
            }
            let (diskValues, needsSync) = self.computeLoadedState(from: finalStates)
            let lines = results.map(\.line)
            let readable = Set(results.filter { $0.ok }.map { $0.target.id })
            let anyOK = results.contains { $0.ok && $0.changed > 0 }
            let failedLines = results.filter { !$0.ok }.map(\.line)

            DispatchQueue.main.async {
                self.isWriting = false
                self.hasAccess = !readable.isEmpty
                self.lock.lock()
                self.mdcFallbackActive = !self.mdcFallbackRoots.isEmpty
                self.lock.unlock()
                self.readableTargets = readable
                self.lastBackupName = lastBackup
                self.loadedValues = diskValues
                self.pending = diskValues
                self.needsSyncKeys = needsSync
                self.targetStatusLines = lines
                self.refreshHotd0gState()

                if anyOK {
                    let wrote = results.filter { $0.ok && $0.changed > 0 }.map(\.line).joined(separator: "; ")
                    self.statusText = "Saved, verified and cfprefsd-synced: \(wrote). Force-restart the device (hold Side + Volume Down) if respring does not reload Liquid Glass."
                    self.errorText = failedLines.isEmpty ? nil : failedLines.joined(separator: "\n")
                } else if results.allSatisfy({ $0.ok }) {
                    self.statusText = "All readable copies already match the pending switches; cfprefsd was flushed. Force-restart the device if the UI still shows glass."
                    self.errorText = nil
                } else {
                    self.statusText = "Applying preferences did not verify."
                    self.errorText = lines.joined(separator: "\n")
                }
                for line in lines {
                    LogCenter.shared.append("[Solarium] \(line)")
                }
            }
        }
    }
}

private extension SolariumManager.PreferenceDomain {
    func supports(_ spec: SolariumManager.ToggleSpec) -> Bool {
        spec.applies(to: self)
    }
}

private extension Optional where Wrapped == String {
    var isNullOrEmpty: Bool {
        guard let self else { return true }
        return self.isEmpty
    }
}

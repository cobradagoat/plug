import Foundation
import Combine

// MARK: - Definitions

enum PlugEscapeChoice: Int, CaseIterable, Identifiable {
    case auto = 0
    case facetime = 1
    case tcc = 2
    case kamui = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .auto: return "Auto"
        case .facetime: return "FaceTime race"
        case .tcc: return "TCC race"
        case .kamui: return "KAMUI class-7"
        }
    }

    var detail: String {
        switch self {
        case .auto: return PlugEscapeChoice.autoChainDescription
        case .facetime: return "CVE-2026-132466 path, KAMUI fallback"
        case .tcc: return "CVE-2026-132413 path, KAMUI fallback"
        case .kamui: return "MCM part-directory symlink extension"
        }
    }

    var support: SupportLevel {
        switch self {
        case .auto: return IOSRuntime.autoEscapeSupport
        case .facetime: return IOSRuntime.faceTimeSupport
        case .tcc: return IOSRuntime.tccSupport
        case .kamui: return IOSRuntime.kamuiSupport
        }
    }

    var isAvailableOnThisOS: Bool { support.isAvailable }

    static var autoChainDescription: String {
        var parts: [String] = []
        if IOSRuntime.faceTimeSupport.isAvailable { parts.append("FaceTime race") }
        if IOSRuntime.tccSupport.isAvailable { parts.append("TCC race") }
        if IOSRuntime.kamuiSupport.isAvailable { parts.append("KAMUI class-7 extension") }
        if parts.isEmpty { return "No escape is available on \(IOSRuntime.versionLabel)" }
        let skipped = IOSRuntime.blockedMechanismSummary.filter { $0 == .facetime || $0 == .tcc }
        let suffix = skipped.isEmpty ? "" : " · skipped: " + skipped.map { "\($0.title) (patched)" }.joined(separator: ", ")
        return parts.joined(separator: " → ") + suffix
    }
}

enum SpringboardTweak: String, CaseIterable, Identifiable {
    case dock
    case homeBar
    case folderBG
    case folderBlur
    case ccModuleBG
    case notifBG
    case switcherBlur
    case podBG

    var id: String { rawValue }
    var order: Int { SpringboardTweak.allCases.firstIndex(of: self) ?? 0 }

    var defaultsKey: String { "sb_\(rawValue)" }

    var title: String {
        switch self {
        case .dock: return "Dock"
        case .homeBar: return "Home Bar"
        case .folderBG: return "Folder Background"
        case .folderBlur: return "Folder Blur"
        case .ccModuleBG: return "CC Module Background"
        case .notifBG: return "Notification Background"
        case .switcherBlur: return "App Switcher Blur"
        case .podBG: return "Library Pod Background"
        }
    }

    var detail: String {
        switch self {
        case .dock: return "Corrupt dockLight / dockDark material recipes"
        case .homeBar: return "Corrupt MaterialKit Assets.car"
        case .folderBG: return "Corrupt folder material recipes"
        case .folderBlur: return "Corrupt folder expanded-background recipes"
        case .ccModuleBG: return "Corrupt Control Center module recipe"
        case .notifBG: return "Corrupt notification platter recipes"
        case .switcherBlur: return "Corrupt app switcher backdrop recipes"
        case .podBG: return "Corrupt App Library pod visual styles"
        }
    }

    var icon: String {
        switch self {
        case .dock: return "dock.rectangle"
        case .homeBar: return "iphone"
        case .folderBG: return "folder.fill"
        case .folderBlur: return "folder.circle"
        case .ccModuleBG: return "switch.2"
        case .notifBG: return "platter.filled.top.iphone"
        case .switcherBlur: return "apps.iphone"
        case .podBG: return "square.stack.3d.up.fill"
        }
    }

    /// Upper bound from lara's SpringBoard view: the old materialrecipe
    /// approach was capped at iOS 18.9 (Home Bar and App Switcher at 26.0).
    /// iOS 26's SBDockView draws the dock through SBHomeScreenMaterialView /
    /// Liquid Glass, so rewriting dockDark/dockLight no longer changes it.
    var maxSupportedVersion: (major: Int, minor: Int) {
        switch self {
        case .homeBar, .switcherBlur:
            return (26, 0)
        default:
            return (18, 9)
        }
    }

    var isSupportedOnThisOS: Bool {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let max = maxSupportedVersion
        if os.majorVersion != max.major { return os.majorVersion < max.major }
        return os.minorVersion <= max.minor
    }

    var unsupportedNote: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        switch self {
        case .dock:
            return "iOS \(os.majorVersion) draws the dock with Liquid Glass (SBHomeScreenMaterialView); dockDark/dockLight.materialrecipe are legacy (supported through iOS 18.9)"
        case .homeBar, .switcherBlur:
            return "legacy recipe supported through iOS 26.0; this is iOS \(os.majorVersion).\(os.minorVersion)"
        default:
            return "legacy recipe supported through iOS 18.9; this is iOS \(os.majorVersion).\(os.minorVersion)"
        }
    }

    var paths: [String] {
        let base = "/System/Library/PrivateFrameworks/"
        switch self {
        case .dock:
            return [base + "CoreMaterial.framework/dockDark.materialrecipe",
                    base + "CoreMaterial.framework/dockLight.materialrecipe"]
        case .homeBar:
            return [base + "MaterialKit.framework/Assets.car"]
        case .folderBG:
            return [base + "SpringBoardHome.framework/folderLight.materialrecipe",
                    base + "SpringBoardHome.framework/folderDark.materialrecipe",
                    base + "SpringBoardHome.framework/folderDarkSimplified.materialrecipe"]
        case .folderBlur:
            return [base + "SpringBoardHome.framework/folderExpandedBackgroundHome.materialrecipe",
                    base + "SpringBoardHome.framework/folderExpandedBackgroundHomeSimplified.materialrecipe"]
        case .ccModuleBG:
            return [base + "CoreMaterial.framework/modules.materialrecipe"]
        case .notifBG:
            return [base + "CoreMaterial.framework/plattersDark.materialrecipe",
                    base + "CoreMaterial.framework/platters.materialrecipe"]
        case .switcherBlur:
            return [base + "SpringBoard.framework/homeScreenBackdrop-application.materialrecipe",
                    base + "SpringBoard.framework/homeScreenBackdrop-switcher.materialrecipe"]
        case .podBG:
            return [base + "SpringBoardHome.framework/podBackgroundViewLight.visualstyleset",
                    base + "SpringBoardHome.framework/podBackgroundViewDark.visualstyleset"]
        }
    }
}

enum SpringboardPref: String, CaseIterable, Identifiable {
    case noLowPower = "SBHideLowPowerAlerts"
    case dontLockAfterRespring = "SBDontLockAfterCrash"
    case wifiRSSI = "SBShowRSSI"
    case cellularRSSI = "SBShowGSMRSSI"
    case noIconFlyIn = "SBDisableIconFlyInAnimation"
    case noSnapshots = "SBDisableSnapshots"
    case noParallax = "SBDisableParallax"
    case noChargingBanner = "SBHideACPower"
    case stayAwakeOnAC = "SBDontDimOrLockOnAC"
    case noBreadcrumb = "SBNeverBreadcrumb"
    case hideDynamicIsland = "SBSuppressDynamicIslandCompletely"

    var id: String { rawValue }
    var defaultsKey: String { "pref_\(rawValue)" }

    var usesGlobalDomain: Bool {
        switch self {
        case .noIconFlyIn, .noSnapshots, .noParallax: return true
        default: return false
        }
    }

    var path: String {
        usesGlobalDomain
            ? "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
            : "/var/mobile/Library/Preferences/com.apple.springboard.plist"
    }

    var title: String {
        switch self {
        case .noLowPower: return "No Low Power Alerts"
        case .dontLockAfterRespring: return "Don't Lock After Respring"
        case .wifiRSSI: return "Numeric Wi-Fi Strength"
        case .cellularRSSI: return "Numeric Cellular Strength"
        case .noIconFlyIn: return "Disable Icon Fly-In"
        case .noSnapshots: return "Disable Switcher Snapshots"
        case .noParallax: return "Disable Parallax"
        case .noChargingBanner: return "Hide Charging Banner"
        case .stayAwakeOnAC: return "Stay Awake While Charging"
        case .noBreadcrumb: return "Hide Back-to-App Breadcrumb"
        case .hideDynamicIsland: return "Hide Dynamic Island UI"
        }
    }

    var detail: String {
        switch self {
        case .noLowPower: return "Hide the 20% low-battery alert"
        case .dontLockAfterRespring: return "Stay unlocked after a respring"
        case .wifiRSSI: return "Show Wi-Fi RSSI instead of bars"
        case .cellularRSSI: return "Show cellular RSSI instead of bars"
        case .noIconFlyIn: return "Skip the Home Screen icon fly-in after unlocking"
        case .noSnapshots: return "Stop capturing App Switcher snapshots"
        case .noParallax: return "Turn off wallpaper and icon tilt parallax"
        case .noChargingBanner: return "Hide the on-screen charging notice"
        case .stayAwakeOnAC: return "Prevent auto-dim and lock while charging"
        case .noBreadcrumb: return "Remove the top-left back-to-app chip"
        case .hideDynamicIsland: return "Suppress the software Dynamic Island overlay"
        }
    }

    var icon: String {
        switch self {
        case .noLowPower: return "battery.25"
        case .dontLockAfterRespring: return "lock.open.fill"
        case .wifiRSSI: return "wifi"
        case .cellularRSSI: return "antenna.radiowaves.left.and.right"
        case .noIconFlyIn: return "arrow.down.right.circle"
        case .noSnapshots: return "rectangle.stack.badge.minus"
        case .noParallax: return "square.on.square"
        case .noChargingBanner: return "bolt.slash.fill"
        case .stayAwakeOnAC: return "sun.max.fill"
        case .noBreadcrumb: return "chevron.left.circle"
        case .hideDynamicIsland: return "capsule.fill"
        }
    }
}

enum GestaltTweak: String, CaseIterable, Identifiable {
    case dynamicIsland
    case alwaysOnDisplay
    case aodVibrancy
    case bootChime
    case chargeLimit
    case tapToWake
    case stageManager
    case applePencil
    case actionButton
    case collisionSOS
    case parallax

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dynamicIsland: return "Dynamic Island"
        case .alwaysOnDisplay: return "Always-On Display"
        case .aodVibrancy: return "AOD Vibrancy"
        case .bootChime: return "Boot Chime"
        case .chargeLimit: return "80% Charge Limit"
        case .tapToWake: return "Tap to Wake"
        case .stageManager: return "Stage Manager"
        case .applePencil: return "Apple Pencil"
        case .actionButton: return "Action Button"
        case .collisionSOS: return "Collision SOS"
        case .parallax: return "Disable Parallax"
        }
    }

    var detail: String {
        switch self {
        case .dynamicIsland: return "YlEt… = true and ArtworkDeviceSubType = 2556"
        case .alwaysOnDisplay: return "Two CacheExtra AOD keys"
        case .aodVibrancy: return "AOD vibrancy key"
        case .bootChime: return "Play the chime at boot"
        case .chargeLimit: return "Limit charging to 80%"
        case .tapToWake: return "Wake the display on tap"
        case .stageManager: return "Enable Stage Manager"
        case .applePencil: return "Enable Apple Pencil support"
        case .actionButton: return "Enable Action Button settings"
        case .collisionSOS: return "Enable Crash Detection SOS"
        case .parallax: return "Set UIParallaxCapability = false"
        }
    }

    var icon: String {
        switch self {
        case .dynamicIsland: return "capsule.fill"
        case .alwaysOnDisplay: return "moon.fill"
        case .aodVibrancy: return "sparkles"
        case .bootChime: return "bell.fill"
        case .chargeLimit: return "battery.75"
        case .tapToWake: return "hand.tap.fill"
        case .stageManager: return "rectangle.split.3x1.fill"
        case .applePencil: return "pencil.and.outline"
        case .actionButton: return "circle.circle.fill"
        case .collisionSOS: return "exclamationmark.triangle.fill"
        case .parallax: return "square.on.square"
        }
    }

    var enableActions: [(path: String, value: Any)] {
        switch self {
        case .dynamicIsland:
            return [("CacheExtra.YlEtTtHlNesRBMal1CqRaA", true),
                    ("CacheExtra.oPeik/9e8lQWMszEjbPzng.ArtworkDeviceSubType", 2556)]
        case .alwaysOnDisplay:
            return [("CacheExtra.2OOJf1VhaM7NxfRok3HbWQ", true),
                    ("CacheExtra.j8/Omm6s1lsmTDFsXjsBfA", true)]
        case .aodVibrancy:
            return [("CacheExtra.ykpu7qyhqFweVMKtxNylWA", true)]
        case .bootChime:
            return [("CacheExtra.QHxt+hGLaBPbQJbXiUJX3w", true)]
        case .chargeLimit:
            return [("CacheExtra.37NVydb//GP/GrhuTN+exg", true)]
        case .tapToWake:
            return [("CacheExtra.yZf3GTRMGTuwSV/lD7Cagw", true)]
        case .stageManager:
            return [("CacheExtra.qeaj75wk3HF4DwQ8qbIi7g", true)]
        case .applePencil:
            return [("CacheExtra.yhHcB0iH0d1XzPO/CFd3ow", true)]
        case .actionButton:
            return [("CacheExtra.cT44WE1EohiwRzhsZ8xEsw", true)]
        case .collisionSOS:
            return [("CacheExtra.HCzWusHQwZDea6nNhaKndw", true)]
        case .parallax:
            return [("CacheExtra.UIParallaxCapability", false)]
        }
    }

    var disableActions: [(path: String, value: Any?)] {
        if self == .parallax {
            return [("CacheExtra.UIParallaxCapability", true)]
        }
        return [(enableActions[0].path, nil)]
    }
}

struct PlugPreset: Identifiable {
    let id: String
    let title: String
    let tagline: String
    let icon: String
    let tintHex: UInt32
    let springboard: [SpringboardTweak: Bool]
    let prefs: [SpringboardPref: Bool]
    let gestalt: [GestaltTweak: Bool]
    let clearBlacklists: Bool
    let respring: Bool

    var bullets: [String] {
        var out: [String] = []
        out += springboard.filter { $0.value }.keys.sorted { $0.order < $1.order }.map {
            $0.isSupportedOnThisOS ? $0.title : "\($0.title) (legacy)"
        }
        out += prefs.filter { $0.value }.keys.sorted { $0.rawValue < $1.rawValue }.map { $0.title }
        let orderedGestalt = GestaltTweak.allCases.filter { gestalt[$0] == true }
        out += orderedGestalt.map { $0.title }
        if clearBlacklists { out.append("Certificate blacklists") }
        return out
    }

    static let builtIn: [PlugPreset] = [
        PlugPreset(
            id: "ghost-home",
            title: "Ghost Home",
            tagline: "Strip the Home Screen back to icons and wallpaper.",
            icon: "house.fill",
            tintHex: 0x5AC8FA,
            springboard: [.dock: true, .homeBar: true, .folderBG: true, .folderBlur: true,
                          .switcherBlur: true, .podBG: true],
            prefs: [.noLowPower: true],
            gestalt: [:],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "dynamic-island",
            title: "Dynamic Island+",
            tagline: "Island, always-on display, vibrancy and tap-to-wake.",
            icon: "capsule.fill",
            tintHex: 0xFF6FA8,
            springboard: [:],
            prefs: [:],
            gestalt: [.dynamicIsland: true, .alwaysOnDisplay: true,
                      .aodVibrancy: true, .tapToWake: true],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "chime-charge",
            title: "Chime & Charge",
            tagline: "Boot chime, 80% charge limit and Collision SOS.",
            icon: "bell.fill",
            tintHex: 0xFFB340,
            springboard: [:],
            prefs: [:],
            gestalt: [.bootChime: true, .chargeLimit: true, .collisionSOS: true],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "uncaged",
            title: "Uncaged",
            tagline: "Clear legacy certificate blacklists and quiet low-power alerts.",
            icon: "xmark.seal.fill",
            tintHex: 0x57E2A2,
            springboard: [:],
            prefs: [.noLowPower: true],
            gestalt: [:],
            clearBlacklists: true,
            respring: false
        ),
        PlugPreset(
            id: "power-user",
            title: "Power User",
            tagline: "Stage Manager, Apple Pencil, Action Button, no parallax.",
            icon: "bolt.fill",
            tintHex: 0xA995FF,
            springboard: [:],
            prefs: [:],
            gestalt: [.stageManager: true, .applePencil: true,
                      .actionButton: true, .parallax: true],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "minimal-home",
            title: "Minimal Home",
            tagline: "Strip every legacy SpringBoard surface and quiet low-power alerts.",
            icon: "rectangle.dashed",
            tintHex: 0x3B82F6,
            springboard: [.dock: true, .homeBar: true, .folderBG: true, .folderBlur: true,
                          .ccModuleBG: true, .notifBG: true, .switcherBlur: true, .podBG: true],
            prefs: [.noLowPower: true, .dontLockAfterRespring: true],
            gestalt: [:],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "always-on",
            title: "Always On",
            tagline: "Always-On Display, AOD vibrancy, tap-to-wake and parallax off.",
            icon: "moon.stars.fill",
            tintHex: 0x818CF8,
            springboard: [:],
            prefs: [:],
            gestalt: [.alwaysOnDisplay: true, .aodVibrancy: true, .tapToWake: true, .parallax: true],
            clearBlacklists: false,
            respring: true
        ),
        PlugPreset(
            id: "quiet-phone",
            title: "Quiet Phone",
            tagline: "No low-power alerts, no lock after respring, numeric radios.",
            icon: "bell.slash.fill",
            tintHex: 0x34D399,
            springboard: [:],
            prefs: [.noLowPower: true, .dontLockAfterRespring: true, .wifiRSSI: true, .cellularRSSI: true],
            gestalt: [:],
            clearBlacklists: false,
            respring: false
        ),
        PlugPreset(
            id: "full-unlock",
            title: "Full Unlock",
            tagline: "Every built-in MobileGestalt feature toggle in one pass.",
            icon: "lock.open.fill",
            tintHex: 0x22D3EE,
            springboard: [:],
            prefs: [:],
            gestalt: [.dynamicIsland: true, .alwaysOnDisplay: true, .aodVibrancy: true,
                      .bootChime: true, .chargeLimit: true, .tapToWake: true,
                      .stageManager: true, .applePencil: true, .actionButton: true,
                      .collisionSOS: true, .parallax: true],
            clearBlacklists: false,
            respring: true
        ),
    ]
}

struct PlugLogLine: Identifiable {
    let id = UUID()
    let time = Date()
    let text: String
}

struct PlugBlacklistFile: Identifiable {
    let id = UUID()
    let name: String
    let path: String
    let exists: Bool
    let empty: Bool
    let backup: Bool
    let size: Int
    let detail: String
}

struct PlugDeepLink: Identifiable {
    enum Kind { case iconTheme, passcodeTheme, liveWallpaper, themePack, unknown }
    let id = UUID()
    let url: URL
    let kind: Kind
}

enum StatusBarTweak: String, CaseIterable, Identifiable {
    case singleTapControlCenter = "SBStatusBarSingleTapOpensControlCenter"
    case showRSSI = "SBShowRSSI"
    case showBatteryPercentage = "SBShowBatteryPercentage"
    case showBuildVersion = "UIStatusBarShowBuildVersion"
    case freezeClockSecondHand = "SBDisableClockIconSecondsHand"
    case showClockSeconds = "AppleICUTimeFormatStrings"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singleTapControlCenter: return "Single-tap opens Control Center"
        case .showRSSI: return "Numeric signal strength"
        case .showBatteryPercentage: return "Battery percentage"
        case .showBuildVersion: return "Show build number"
        case .freezeClockSecondHand: return "Freeze Clock icon second hand"
        case .showClockSeconds: return "Show seconds in clock"
        }
    }

    var detail: String {
        switch self {
        case .singleTapControlCenter: return "Tap the status bar once to open Control Center."
        case .showRSSI: return "Show cellular RSSI in dBm instead of signal bars."
        case .showBatteryPercentage: return "Show the battery percentage in the status bar."
        case .showBuildVersion: return "Show the current iOS build number in the status bar clock area."
        case .freezeClockSecondHand: return "Stop the Clock app icon second hand from animating."
        case .showClockSeconds: return "Use HH:mm:ss for status bar time formats."
        }
    }

    var usesGlobalPreferences: Bool {
        switch self {
        case .showBuildVersion, .showClockSeconds: return true
        default: return false
        }
    }
}

// MARK: - Model

final class PlugModel: ObservableObject {
    static let shared = PlugModel()

    // MDC state
    @Published private(set) var escapeActive = false
    @Published private(set) var escapeBusy = false
    @Published private(set) var escapeProvider = "closed"
    @Published private(set) var faceTimeEscaped = false
    @Published private(set) var tccEscaped = false
    @Published private(set) var kamuiEscaped = false
    @Published private(set) var kamuiReady = false
    @Published private(set) var escapeError = ""

    // Work state
    @Published private(set) var busy = false
    @Published private(set) var lastMessage = "Toolbox is idle."
    @Published private(set) var log: [PlugLogLine] = []

    // Sheets & navigation
    @Published var showEscapeSheet = false
    @Published var showLog = false
    @Published var preferredEscape: PlugEscapeChoice = .auto
    @Published var showRespringPrompt = false
    @Published var deepLink: PlugDeepLink?
    @Published var routeTool: PlugTool?
    @Published var favorites: [String] = []

    // Panic / restore state
    @Published private(set) var panicBusy = false

    // Blacklists
    @Published private(set) var blacklistFiles: [PlugBlacklistFile] = []
    @Published private(set) var blacklistMessage = "Open the escape lease, then Check."
    @Published private(set) var blacklistBusy = false
    @Published private(set) var airliftPaired = false
    private var airliftBlacklistNote: String?

    static let blacklistPaths: [(name: String, path: String)] = [
        ("Rejections.plist", "/private/var/db/MobileIdentityData/Rejections.plist"),
        ("AuthListBannedUpps.plist", "/private/var/db/MobileIdentityData/AuthListBannedUpps.plist"),
        ("AuthListBannedCdHashes.plist", "/private/var/db/MobileIdentityData/AuthListBannedCdHashes.plist"),
    ]

    private static let blankBlacklistPlist: Data = {
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict/>\n</plist>\n"
        return Data(xml.utf8)
    }()

    var canEditBlacklists: Bool { escapeActive || (airliftPaired && IOSRuntime.airliftSupport.isAvailable) }

    private func pairingPathIfPresent() -> String? {
        guard IOSRuntime.airliftSupport.isAvailable else { return nil }
        let path = PairingController.pairingFilePath()
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        return size > 0 ? path : nil
    }

    private var observers: [NSObjectProtocol] = []
    private var didAutoOpen = false
    private let mgDirectory = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches"
    private let mgPath = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist"
    private let springboardPrefsPath = "/var/mobile/Library/Preferences/com.apple.springboard.plist"
    private var mgGrantHandle: Int64 = -1
    private var mgGrantRoute = ""
    private var mgLastError = ""

    private init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: Notification.Name("MDC27LogNotification"),
                                            object: nil, queue: .main) { [weak self] note in
            if let line = note.userInfo?["line"] as? String {
                self?.appendLog("[escape] \(line)")
            }
        })
        favorites = UserDefaults.standard.stringArray(forKey: "plug.favorites") ?? []
        let saved = UserDefaults.standard.integer(forKey: "plug.preferredEscape")
        let restored = PlugEscapeChoice(rawValue: saved) ?? .auto
        if restored.isAvailableOnThisOS {
            preferredEscape = restored
        } else {
            preferredEscape = .auto
            UserDefaults.standard.set(PlugEscapeChoice.auto.rawValue, forKey: "plug.preferredEscape")
            appendLog("[runtime] \(IOSRuntime.versionBuildLabel) · \(restored.title) is unavailable: \(restored.support.reason ?? "blocked")")
        }
        PlugTerminusConsumeCachedSandboxTokens()
        syncEscape()
    }

    // MARK: Logging

    func appendLog(_ text: String) {
        let work = { [weak self] in
            guard let self else { return }
            self.log.append(PlugLogLine(text: text))
            if self.log.count > 700 {
                self.log.removeFirst(self.log.count - 700)
            }
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    func clearLog() {
        log.removeAll()
    }

    // MARK: Escape lifecycle

    func autoOpenIfNeeded() {
        guard !didAutoOpen else { return }
        didAutoOpen = true
        if UserDefaults.standard.bool(forKey: "plug.safeModeNextLaunch") {
            UserDefaults.standard.set(false, forKey: "plug.safeModeNextLaunch")
            appendLog("[plug] Safe Mode armed — running full panic restore")
            performPanicRestore()
            return
        }
        if !escapeActive && !escapeBusy {
            openEscape(preferredEscape)
        }
        refreshBlacklistStatus()
    }

    func setPreferredEscape(_ choice: PlugEscapeChoice) {
        guard choice.isAvailableOnThisOS else {
            escapeError = "\(choice.title) blocked: \(choice.support.reason ?? "patched on \(IOSRuntime.versionLabel)")"
            appendLog("[runtime] blocked provider \(choice.title) on \(IOSRuntime.versionLabel)")
            return
        }
        preferredEscape = choice
        UserDefaults.standard.set(choice.rawValue, forKey: "plug.preferredEscape")
    }

    func openEscape(_ choice: PlugEscapeChoice? = nil) {
        let selected = choice ?? preferredEscape
        guard !escapeBusy else { return }
        guard selected.isAvailableOnThisOS else {
            let why = selected.support.reason ?? "patched on \(IOSRuntime.versionLabel)"
            escapeError = "\(selected.title) is blocked on \(IOSRuntime.versionLabel): \(why)"
            lastMessage = escapeError
            appendLog("[runtime] refused \(selected.title): \(why)")
            return
        }
        if selected != preferredEscape { setPreferredEscape(selected) }

        escapeBusy = true
        escapeError = ""
        lastMessage = "Opening escape via \(selected.title) on \(IOSRuntime.versionLabel)…"
        appendLog("[plug] escape_open(\(selected.title)) · \(IOSRuntime.versionBuildLabel)")

        let raw = MDCEscapeProvider(rawValue: selected.rawValue) ?? .auto
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = mdc_open(raw)
            let err = mdc_last_error()
            DispatchQueue.main.async {
                guard let self else { return }
                self.escapeBusy = false
                self.syncEscape()
                if ok {
                    self.escapeError = ""
                    self.lastMessage = "Escape active via \(self.escapeProvider)"
                    self.appendLog("[plug] Escape active via \(self.escapeProvider)")
                    self.refreshBlacklistStatus()
                } else {
                    self.escapeError = err
                    self.lastMessage = "Escape offline: \(err)"
                    self.appendLog("[plug] Escape offline: \(err)")
                }
            }
        }
    }

    func closeEscape() {
        guard !escapeBusy else { return }
        mdc_close()
        syncEscape()
        blacklistFiles = []
        blacklistMessage = "Open the escape lease, then Check."
        lastMessage = "Escape closed."
        appendLog("[plug] Escape closed")
    }

    private func syncEscape() {
        let s = mdc_status()
        let terminusAccess = PlugTerminusHasSandboxAccess()
        escapeActive = s.active || terminusAccess
        escapeProvider = s.active ? s.providerName : (terminusAccess ? "Terminus sandbox" : s.providerName)
        faceTimeEscaped = s.faceTimeEscaped
        tccEscaped = s.tccEscaped
        kamuiEscaped = s.kamuiEscaped
        kamuiReady = s.kamuiReady
    }

    /// Re-reads escape state after Terminus grants sandbox tokens.
    func refreshEscapeState() {
        syncEscape()
    }

    func respring() {
        mdc_respring()
        appendLog("[plug] respring requested")
    }

    // MARK: Favourites, links, respring prompt

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if let idx = favorites.firstIndex(of: id) {
            favorites.remove(at: idx)
        } else {
            favorites.append(id)
        }
        UserDefaults.standard.set(favorites, forKey: "plug.favorites")
        PlugHaptics.tap()
    }

    func handleOpenURL(_ url: URL) {
        if url.scheme?.lowercased() == "plug" {
            handlePlugURL(url)
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let inbox = docs.appendingPathComponent("Plug/Incoming", isDirectory: true)
        try? fm.createDirectory(at: inbox, withIntermediateDirectories: true)
        var name = url.lastPathComponent
        if name.isEmpty { name = "Imported-\(UUID().uuidString)" }
        let dest = inbox.appendingPathComponent(name)
        try? fm.removeItem(at: dest)
        do {
            try fm.copyItem(at: url, to: dest)
        } catch {
            if let data = try? Data(contentsOf: url) {
                try? data.write(to: dest, options: .atomic)
            }
        }
        guard fm.fileExists(atPath: dest.path) else {
            lastMessage = "Could not copy the shared file."
            return
        }
        let ext = dest.pathExtension.lowercased()
        let kind: PlugDeepLink.Kind
        switch ext {
        case "aicon", "zip": kind = .iconTheme
        case "passthm": kind = .passcodeTheme
        case "tendies": kind = .liveWallpaper
        case "plugtheme": kind = .themePack
        default: kind = .unknown
        }
        deepLink = PlugDeepLink(url: dest, kind: kind)
    }

    func handlePlugURL(_ url: URL) {
        let host = (url.host ?? "").lowercased()
        let path = url.pathComponents.filter { $0 != "/" }
        let route = ([host] + path).joined(separator: "/").lowercased()
        switch host {
        case "panic":
            performPanicRestore()
        case "preset":
            let id = path.first ?? ""
            if let preset = PlugPreset.builtIn.first(where: { $0.id == id }) {
                applyPreset(preset)
            } else {
                lastMessage = "Unknown preset: \(id)"
            }
        case "tool":
            if let raw = path.first, let tool = PlugTool(rawValue: raw) {
                routeTool = tool
            }
        case "theme":
            if path.first == "community" { selectionRequest = 1 }
            else { routeTool = .iconThemer }
        case "welcome", "widget":
            routeTool = .welcomeWidget
        case "statusbar":
            routeTool = .statusBar
        case "backup":
            routeTool = .backupCenter
        case "settings":
            routeTool = .settings
        case "respring":
            respring()
        case "install":
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let remote = comps.queryItems?.first(where: { $0.name == "url" })?.value,
               let remoteURL = URL(string: remote) {
                lastMessage = "Downloading theme pack…"
                appendLog("[plug] deep link install \(remote)")
                Task { [weak self] in
                    do {
                        var request = URLRequest(url: remoteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
                        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
                        let (data, response) = try await URLSession.shared.data(for: request)
                        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
                        var name = remoteURL.lastPathComponent
                        if !name.lowercased().hasSuffix(".plugtheme") { name = "Downloaded.plugtheme" }
                        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("install-\(UUID().uuidString)-\(name)")
                        try data.write(to: dest, options: .atomic)
                        await MainActor.run {
                            self?.handleOpenURL(dest)
                        }
                    } catch {
                        await MainActor.run {
                            self?.lastMessage = "Theme pack download failed: \(error.localizedDescription)"
                        }
                    }
                }
            } else {
                lastMessage = "Invalid plug://install link."
            }
        default:
            if let tool = PlugTool(rawValue: route) {
                routeTool = tool
            } else {
                lastMessage = "Unknown plug:// link: \(route)"
            }
        }
        appendLog("[plug] deep link \(route)")
    }

    @Published var selectionRequest: Int?

    func finishRespringFlow() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "promptBeforeRespring") == nil || defaults.bool(forKey: "promptBeforeRespring") {
            showRespringPrompt = true
        } else if defaults.object(forKey: "autoRespring") == nil || defaults.bool(forKey: "autoRespring") {
            respring()
        }
    }

    func acceptRespringPrompt() {
        showRespringPrompt = false
        respring()
    }

    func dismissRespringPrompt() {
        showRespringPrompt = false
    }

    // MARK: Panic restore

    /// Restores SpringBoard/MobileGestalt/blacklist backups, original icon
    /// layout, passcode keypad artwork and removes installed wallpapers, then
    /// resprings. Works even if the escape lease was closed (it reopens it).
    func performPanicRestore() {
        guard !panicBusy, !busy else { return }
        panicBusy = true
        busy = true
        showRespringPrompt = false
        lastMessage = "Panic restore running…"
        appendLog("[plug] panic restore started")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var lines: [String] = []
            if !mdc_status().active {
                let ok = mdc_open(.auto)
                lines.append(ok ? "Escape reopened for restore." : "Escape could not be reopened: \(mdc_last_error())")
            }
            // Restore all backed-up system files touched by Plug.
            var restoredPaths = 0
            let candidates = SpringboardTweak.allCases.flatMap { $0.paths } + [
                "/var/mobile/Library/Preferences/com.apple.springboard.plist",
                "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist",
                "/private/var/Managed Preferences/mobile/.GlobalPreferences.plist",
                "/private/var/Managed Preferences/mobile/com.apple.springboard.plist",
                "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
            ]
            for path in Set(candidates) where mdc_has_backup(path) {
                if mdc_restore_file(path) { restoredPaths += 1 }
            }
            if restoredPaths > 0 { lines.append("Restored \(restoredPaths) system backup(s).") }

            // Blacklist backups.
            let blacklistRows = mdc_blacklist_restore()
            let blacklistRestored = blacklistRows.filter { Self.boolValue($0["ok"]) }.count
            if blacklistRestored > 0 { lines.append("Restored \(blacklistRestored) certificate list backup(s).") }

            // Icons / layout.
            do {
                if IconThemeStore.shared.hasLayoutBackup {
                    try IconThemeStore.shared.restoreAll { lines.append($0) }
                    lines.append("Restored original Home Screen layout.")
                } else {
                    for record in try IconThemeStore.shared.readRecords() {
                        try? IconThemeStore.shared.restore(record) { lines.append($0) }
                    }
                }
            } catch {
                lines.append("Icon restore: \(error.localizedDescription)")
            }

            // Passcode keypad artwork.
            if KeypadThemeStore.shared.hasBackup {
                do {
                    let report = try KeypadThemeStore.shared.restore { _ in }
                    lines.append("Restored \(report.fileCount) original keypad image(s).")
                } catch {
                    lines.append("Passcode restore: \(error.localizedDescription)")
                }
            }

            // Remove installed PosterBoard wallpapers staged by Plug.
            do {
                try PosterStore.reset { _ in }
                lines.append("Removed installed custom wallpapers.")
            } catch {
                // Nothing installed / no container is fine during panic.
            }

            mdc_respring()
            lines.append("Respring requested.")

            DispatchQueue.main.async {
                guard let self else { return }
                self.syncEscape()
                self.panicBusy = false
                self.busy = false
                for line in lines { self.appendLog(line) }
                self.lastMessage = "Panic restore complete. Device is respringing."
                self.appendLog("[plug] panic restore complete")
                self.refreshBlacklistStatus()
            }
        }
    }

    // MARK: Unapply all tweaks

    /// Deletes/unapplies every tweak Plug has applied to the device:
    /// restores all MDC file backups, original icons/layout, passcode artwork,
    /// wallpapers, status bar overrides, fonts, blacklists, clears saved tweak
    /// toggles and resprings. Keeps imported IPAs, credentials and backups.
    func unapplyAllTweaks() {
        guard !panicBusy, !busy else { return }
        panicBusy = true
        busy = true
        showRespringPrompt = false
        lastMessage = "Unapplying all tweaks…"
        appendLog("[plug] unapply all tweaks started")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var lines: [String] = []
            if !mdc_status().active {
                let ok = mdc_open(.auto)
                lines.append(ok ? "Escape reopened for restore." : "Escape could not be reopened: \(mdc_last_error())")
            }

            // 1) Restore every file backup saved by mdc_set_plist_key/mdc_write_file/
            //    mdc_overwrite_file (preferences, SpringBoard, MobileGestalt, custom keys,
            //    animation prefs, fonts, Liquid Glass, System Extras, etc.).
            var restoredPaths = Set<String>()
            for path in mdc_list_backups() {
                if mdc_restore_file(path) {
                    restoredPaths.insert(path)
                } else {
                    lines.append("Restore failed: \(path) — \(mdc_last_error())")
                }
            }
            // Explicit known paths in case a backup was created by an older build.
            let knownPaths = SpringboardTweak.allCases.flatMap { $0.paths } + [
                "/var/mobile/Library/Preferences/com.apple.springboard.plist",
                "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist",
                "/private/var/mobile/Library/Preferences/com.apple.UIKit.plist",
                "/private/var/mobile/Library/Preferences/com.apple.coreanimation.plist",
                "/private/var/mobile/Library/Preferences/com.apple.Accessibility.plist",
                "/private/var/Managed Preferences/mobile/.GlobalPreferences.plist",
                "/private/var/Managed Preferences/mobile/com.apple.springboard.plist",
                "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
            ]
            for path in Set(knownPaths) where !restoredPaths.contains(path) && mdc_has_backup(path) {
                if mdc_restore_file(path) { restoredPaths.insert(path) }
            }
            lines.append("Restored \(restoredPaths.count) backed-up system file(s).")

            // 2) Certificate blacklists.
            let blacklistRows = mdc_blacklist_restore()
            let blacklistRestored = blacklistRows.filter { Self.boolValue($0["ok"]) }.count
            if blacklistRestored > 0 { lines.append("Restored \(blacklistRestored) certificate list backup(s).") }

            // 3) Icons and original Home Screen layout.
            do {
                if IconThemeStore.shared.hasLayoutBackup {
                    try IconThemeStore.shared.restoreAll { lines.append($0) }
                    lines.append("Restored original Home Screen layout.")
                } else {
                    for record in try IconThemeStore.shared.readRecords() {
                        try? IconThemeStore.shared.restore(record) { lines.append($0) }
                    }
                }
            } catch {
                lines.append("Icon restore: \(error.localizedDescription)")
            }

            // 4) Passcode keypad artwork.
            if KeypadThemeStore.shared.hasBackup {
                do {
                    let report = try KeypadThemeStore.shared.restore { _ in }
                    lines.append("Restored \(report.fileCount) original keypad image(s).")
                } catch {
                    lines.append("Passcode restore: \(error.localizedDescription)")
                }
            }

            // 5) Installed PosterBoard wallpapers.
            do {
                try PosterStore.reset { _ in }
                lines.append("Removed installed custom wallpapers.")
            } catch {
                // Nothing installed / no container is fine.
            }

            // 6) Status bar override archive (uses its own backup path).
            let fm = FileManager.default
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let archivePath = "/private/var/mobile/Library/SpringBoard/StatusBarOverrides.archive"
            let archiveBackup = docs.appendingPathComponent("PlugBackups/StatusBarOverrides.archive.orig")
            if let data = try? Data(contentsOf: archiveBackup) {
                try? Hotd0g.grant("/private/var/mobile/Library/SpringBoard")
                if (try? Hotd0g.writeCreating(archivePath, data)) != nil || mdc_write_file(archivePath, data, false) {
                    lines.append("Restored original StatusBarOverrides archive.")
                } else {
                    lines.append("StatusBarOverrides restore failed: \(mdc_last_error())")
                }
            }

            // 7) System fonts fallback from Plug's own font backups.
            var fontsRestored = 0
            for target in SystemFontTarget.allCases {
                let backupURL = FontStore.backupsDir.appendingPathComponent(target.fileName)
                guard let backup = try? Data(contentsOf: backupURL) else { continue }
                for path in target.targetPaths where mdc_read_file(path) != nil {
                    if mdc_overwrite_file(path, backup, false) { fontsRestored += 1 }
                }
            }
            if fontsRestored > 0 { lines.append("Restored \(fontsRestored) original system font(s).") }

            // 7b) Extra Facet/Samae stores with their own backups (Hotd0g direct writes).
            if let restoredBadges = try? BadgeStore.shared.restoreBackup(), restoredBadges {
                lines.append("Restored original app badge database.")
            }
            if CarPlayWallpaperStore.hasAnyBackup {
                let count = CarPlayWallpaperStore.restoreAll()
                if count > 0 { lines.append("Restored \(count) CarPlay wallpaper(s).") }
            }
            if ToneStore.shared.isLocked() {
                try? ToneStore.shared.setLocked(false) { _ in }
            }
            if ToneStore.shared.hasBackup {
                do {
                    try ToneStore.shared.restore { _ in }
                    lines.append("Restored original call recording tones.")
                } catch {
                    lines.append("Call tone restore: \(error.localizedDescription)")
                }
            }
            for file in ProfileFile.allCases where ProfileStore.hasBackup(file) {
                do {
                    try ProfileStore.restore(file) { _ in }
                    lines.append("Restored \(file.rawValue).")
                } catch {
                    lines.append("Restore \(file.rawValue): \(error.localizedDescription)")
                }
            }
            if ProfileStore.hasFootnoteBackup {
                do {
                    try ProfileStore.restoreFootnote { _ in }
                    lines.append("Restored original Lock Screen footnote.")
                } catch {
                    lines.append("Footnote restore: \(error.localizedDescription)")
                }
            }
            if ResolutionStore.hasBackup {
                do {
                    try ResolutionStore.restore { _ in }
                    lines.append("Restored original display resolution.")
                } catch {
                    lines.append("Resolution restore: \(error.localizedDescription)")
                }
            }
            if SystemActionsStore.hasAnyScreenTimeBackup() {
                do {
                    try SystemActionsStore.restoreScreenTime()
                    lines.append("Restored Screen Time Agent.")
                } catch {
                    lines.append("Screen Time restore: \(error.localizedDescription)")
                }
            }
            if SystemActionsStore.hasBackup("com.apple.NanoRegistry.plist") {
                do {
                    try SystemActionsStore.restoreWatchCompatibility()
                    lines.append("Restored NanoRegistry watch compatibility.")
                } catch {
                    lines.append("NanoRegistry restore: \(error.localizedDescription)")
                }
            }

            // 8) Clear saved tweak toggles/settings in Plug (keep app/account/backup prefs).
            let defaults = UserDefaults.standard
            let prefixes = ["gestalt_", "sb_", "pref_", "extra_", "statusbar_", "anim.", "plug.anim."]
            let exactKeys: Set<String> = ["plug.dylibs.load", "plug.dylibs.inject"]
            var clearedKeys = 0
            for (key, _) in defaults.dictionaryRepresentation() {
                if prefixes.contains(where: { key.hasPrefix($0) }) || exactKeys.contains(key) {
                    defaults.removeObject(forKey: key)
                    clearedKeys += 1
                }
            }
            lines.append("Cleared \(clearedKeys) saved tweak toggle(s).")

            // 9) Respring to load stock state.
            mdc_respring()
            lines.append("Respring requested.")

            DispatchQueue.main.async {
                guard let self else { return }
                self.syncEscape()
                self.panicBusy = false
                self.busy = false
                for line in lines { self.appendLog(line) }
                self.lastMessage = "All tweaks unapplied. Device is respringing."
                self.appendLog("[plug] unapply all tweaks complete")
                self.refreshBlacklistStatus()
            }
        }
    }

    // MARK: Automatic profile snapshots

    private func autoSnapshotProfile() {
        let defaults = UserDefaults.standard
        let prefixes = ["plug.", "gestalt_", "sb_", "pref_", "extra_", "autoRespring", "promptBeforeRespring", "statusbar_"]
        var values: [String: Any] = [:]
        for (key, value) in defaults.dictionaryRepresentation() {
            guard prefixes.contains(where: { key.hasPrefix($0) }) else { continue }
            if key == "Plug.sandboxTokens.v1" || key == "Plug.helperToken.v1" || key == "plug.safeModeNextLaunch" { continue }
            if JSONSerialization.isValidJSONObject([key: value]) { values[key] = value }
        }
        let payload: [String: Any] = [
            "format": "plugprofile", "version": 1,
            "createdAt": ISO8601DateFormatter().string(from: Date()),
            "ios": IOSRuntime.version.displayVersionWithBuild, "values": values
        ]
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else { return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Plug/Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("Auto-\(f.string(from: Date())).plugprofile")
        try? data.write(to: url, options: .atomic)
        // Keep the last five automatic snapshots.
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            let autos = files.filter { $0.lastPathComponent.hasPrefix("Auto-") && $0.pathExtension == "plugprofile" }
                .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()) }
            for old in autos.dropFirst(5) { try? FileManager.default.removeItem(at: old) }
        }
    }

    // MARK: Work runner

    private func runWork(_ start: String, respring: Bool = false,
                         after: (() -> Void)? = nil,
                         _ work: @escaping () -> [String]) {
        guard !busy else { return }
        guard escapeActive else {
            lastMessage = "The escape lease is not open. Enable it first."
            appendLog("[plug] \(lastMessage)")
            return
        }
        autoSnapshotProfile()
        busy = true
        lastMessage = start
        appendLog("[plug] \(start)")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let lines = work()
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                for line in lines { self.appendLog(line) }
                let failures = lines.filter {
                    $0.localizedCaseInsensitiveContains("FAIL") ||
                    $0.localizedCaseInsensitiveContains("error") ||
                    $0.localizedCaseInsensitiveContains("no backup") ||
                    $0.localizedCaseInsensitiveContains("UNSUPPORTED")
                }.count
                if failures > 0 {
                    self.lastMessage = "\(failures) issue(s) — tap the log to inspect."
                } else if let last = lines.last {
                    self.lastMessage = last
                } else {
                    self.lastMessage = "No changes."
                }
                after?()
                if failures == 0 && respring {
                    self.finishRespringFlow()
                }
            }
        }
    }

    // MARK: SpringBoard visual tweaks

    func applySpringboardTweaks(_ selections: [SpringboardTweak: Bool], respring: Bool) {
        guard !selections.isEmpty else {
            lastMessage = "No SpringBoard tweaks selected."
            return
        }
        runWork("Applying SpringBoard tweaks…", respring: respring) { [weak self] in
            guard let self else { return [] }
            return self.springboardTweaksSync(selections)
        }
    }

    private func springboardTweaksSync(_ selections: [SpringboardTweak: Bool]) -> [String] {
        var lines: [String] = []
        let garbage = Data("###".utf8)
        let ordered = selections.keys.sorted { $0.order < $1.order }

        for tweak in ordered {
            let want = selections[tweak] ?? false
            if !want {
                let anyBackup = tweak.paths.contains { mdc_has_backup($0) }
                if !anyBackup { continue }
            }

            if !tweak.isSupportedOnThisOS {
                if !want {
                    // Allow cleanup of an old experiment: restore any legacy
                    // backup even though new writes are disabled.
                    let backups = tweak.paths.filter { mdc_has_backup($0) }
                    if !backups.isEmpty {
                        var restored = 0
                        for path in backups where mdc_restore_file(path) { restored += 1 }
                        lines.append("SB \(tweak.title): restored \(restored)/\(backups.count) legacy backup(s)")
                    }
                    continue
                }
                let os = ProcessInfo.processInfo.operatingSystemVersion
                lines.append("SB \(tweak.title): UNSUPPORTED on iOS \(os.majorVersion).\(os.minorVersion) — \(tweak.unsupportedNote)")
                continue
            }

            var okCount = 0
            var firstError = ""
            for path in tweak.paths {
                if want {
                    var ok = mdc_overwrite_file(path, garbage, true)
                    if !ok {
                        ok = mdc_write_file(path, garbage, false)
                    }
                    if ok {
                        okCount += 1
                    } else if firstError.isEmpty {
                        firstError = mdc_last_error()
                    }
                } else {
                    let ok = mdc_restore_file(path)
                    if ok {
                        okCount += 1
                    } else if firstError.isEmpty {
                        firstError = mdc_last_error()
                    }
                }
            }

            let action = want ? "hidden" : "restored"
            if okCount == tweak.paths.count {
                lines.append("SB \(tweak.title): \(action) \(okCount)/\(tweak.paths.count)")
            } else {
                lines.append("SB \(tweak.title): FAIL \(okCount)/\(tweak.paths.count) \(action) — \(firstError)")
            }
        }
        return lines
    }

    // MARK: SpringBoard preferences

    func applySpringboardPrefs(_ selections: [SpringboardPref: Bool], respring: Bool) {
        guard !selections.isEmpty else {
            lastMessage = "No SpringBoard preferences selected."
            return
        }
        runWork("Writing SpringBoard preferences…", respring: respring) { [weak self] in
            guard let self else { return [] }
            return self.springboardPrefsSync(selections)
        }
    }

    private func springboardPrefsSync(_ selections: [SpringboardPref: Bool]) -> [String] {
        var lines: [String] = []
        for pref in SpringboardPref.allCases where selections[pref] != nil {
            let enabled = selections[pref] ?? false
            let ok = mdc_set_plist_key(pref.path, pref.rawValue, enabled, true)
            if ok {
                lines.append("PREF \(pref.title): \(enabled ? "on" : "off")")
            } else {
                lines.append("PREF \(pref.title): FAIL — \(mdc_last_error())")
            }
        }
        return lines
    }

    // MARK: MobileGestalt tweaks

    func applyGestalt(_ selections: [GestaltTweak: Bool], respring: Bool) {
        guard !selections.isEmpty else {
            lastMessage = "No MobileGestalt tweaks selected."
            return
        }
        runWork("Writing MobileGestalt CacheExtra…", respring: respring) { [weak self] in
            guard let self else { return [] }
            return self.gestaltSync(selections)
        }
    }

    /// Grants the MobileGestalt Caches directory using worse_query first and
    /// hotd0g second. The grant handle is kept for the process lifetime.
    private func ensureMobileGestaltAccess() -> String? {
        if mgGrantHandle >= 0 { return mgGrantRoute }

        var wqStatus = "skipped"
        if IOSRuntime.worseQuerySupport.isAvailable {
            let wq = fl_worse_query_grant(mgDirectory)
            if wq >= 0 {
                mgGrantHandle = wq
                mgGrantRoute = "worse_query"
                appendLog("[gestalt] grant via worse_query (handle \(wq))")
                return mgGrantRoute
            }
            wqStatus = fl_worse_query_status()
        } else {
            wqStatus = IOSRuntime.worseQuerySupport.reason ?? "patched on \(IOSRuntime.versionLabel)"
            appendLog("[gestalt] worse_query skipped: \(wqStatus)")
        }

        var hdStatus = "skipped"
        if IOSRuntime.hotdogSupport.isAvailable {
            let hd = wq_hotdog_token(mgDirectory)
            if hd >= 0 {
                mgGrantHandle = hd
                mgGrantRoute = "hotd0g"
                appendLog("[gestalt] grant via hotd0g (handle \(hd))")
                return mgGrantRoute
            }
            hdStatus = wq_hotdog_status()
        } else {
            hdStatus = IOSRuntime.hotdogSupport.reason ?? "unsupported on \(IOSRuntime.versionLabel)"
            appendLog("[gestalt] hotd0g skipped: \(hdStatus)")
        }
        mgLastError = "worse_query: \(wqStatus) · hotd0g: \(hdStatus)"
        appendLog("[gestalt] worse_query and hotd0g both refused: \(mgLastError)")
        return nil
    }

    /// Direct plist edit under a worse_query / hotd0g grant. No MDC lease is
    /// involved. Preserves the source plist format and verifies the read-back.
    private func writeGestaltDirect(keyPath: String, value: Any?) -> Bool {
        let url = URL(fileURLWithPath: mgPath)
        do {
            let old = try Data(contentsOf: url)
            var format = PropertyListSerialization.PropertyListFormat.binary
            guard let parsed = try PropertyListSerialization.propertyList(
                from: old,
                options: .mutableContainers,
                format: &format
            ) as? NSMutableDictionary else {
                mgLastError = "MobileGestalt root is not a dictionary"
                return false
            }

            let parts = keyPath.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard let leaf = parts.last, !leaf.isEmpty else {
                mgLastError = "empty MobileGestalt key path"
                return false
            }

            var cursor = parsed
            for segment in parts.dropLast() {
                if let next = cursor[segment] as? NSMutableDictionary {
                    cursor = next
                } else if let existing = cursor[segment] as? NSDictionary {
                    let copy = existing.mutableCopy() as? NSMutableDictionary ?? NSMutableDictionary()
                    cursor[segment] = copy
                    cursor = copy
                } else if cursor[segment] == nil {
                    let created = NSMutableDictionary()
                    cursor[segment] = created
                    cursor = created
                } else {
                    mgLastError = "\(segment) is not a dictionary in MobileGestalt"
                    return false
                }
            }

            if let value {
                cursor[leaf] = value
            } else {
                cursor.removeObject(forKey: leaf)
            }

            let updated = try PropertyListSerialization.data(
                fromPropertyList: parsed,
                format: format,
                options: 0
            )
            try? BackupStore.shared.saveOriginalIfNeeded(data: old, filename: "MobileGestalt.plist")
            _ = try? BackupStore.shared.save(data: old, filename: "MobileGestalt.plist", label: "pre-write")

            // Direct write through the granted directory. Read back and compare
            // bytes before reporting success.
            try updated.write(to: url)
            let check = try Data(contentsOf: url)
            guard check == updated else {
                mgLastError = "MobileGestalt read-back bytes differ"
                return false
            }
            return true
        } catch {
            mgLastError = error.localizedDescription
            return false
        }
    }

    private func gestaltSync(_ selections: [GestaltTweak: Bool]) -> [String] {
        var lines: [String] = []
        let directRoute = ensureMobileGestaltAccess()
        let route = directRoute ?? (escapeActive ? "escape (KAMUI fallback)" : nil)

        for tweak in GestaltTweak.allCases where selections[tweak] != nil {
            let enabled = selections[tweak] ?? false
            var okCount = 0
            var total = 0
            var firstError = ""

            guard let route else {
                let why = mgLastError.isEmpty ? "no sandbox grant" : mgLastError
                lines.append("GESTALT \(tweak.title): FAIL — no route (worse_query: \(why); escape not open)")
                continue
            }

            let actions: [(path: String, value: Any?)] = enabled
                ? tweak.enableActions.map { (path: $0.path, value: Optional($0.value)) }
                : tweak.disableActions
            total = actions.count

            for action in actions {
                let ok: Bool
                if directRoute != nil {
                    ok = writeGestaltDirect(keyPath: action.path, value: action.value)
                } else {
                    ok = mdc_set_plist_key(mgPath, action.path, action.value, true)
                }
                if ok {
                    okCount += 1
                } else if firstError.isEmpty {
                    firstError = directRoute != nil ? mgLastError : mdc_last_error()
                }
            }

            if okCount == total {
                lines.append("GESTALT \(tweak.title): \(enabled ? "on" : "off") via \(route)")
            } else {
                lines.append("GESTALT \(tweak.title): FAIL \(okCount)/\(total) — \(firstError)")
            }
        }
        return lines
    }

    // MARK: Custom keys (unlimited options)

    /// Writes or removes an arbitrary key in com.apple.springboard.plist or
    /// .GlobalPreferences.plist through the active escape lease. `value == nil` removes the key.
    func applyCustomPreference(key: String, value: Any?, globalDomain: Bool, respring: Bool) {
        let cleaned = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            lastMessage = "Enter a preference key name."
            return
        }
        runWork("Writing custom \(globalDomain ? ".GlobalPreferences" : "com.apple.springboard") key…", respring: respring) { [weak self] in
            guard let self else { return [] }
            let path = globalDomain
                ? "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
                : self.springboardPrefsPath
            var lines: [String] = []
            let ok = mdc_set_plist_key(path, cleaned, value, true)
            if ok {
                let action = value == nil ? "removed" : "set"
                lines.append("CUSTOM \(globalDomain ? "global" : "springboard").\(cleaned): \(action)")
            } else {
                lines.append("CUSTOM \(globalDomain ? "global" : "springboard").\(cleaned): FAIL — \(mdc_last_error())")
            }
            return lines
        }
    }

    /// Writes or removes an arbitrary CacheExtra key in MobileGestalt.
    /// Accepts either `CacheExtra.Key` or a bare key name.
    func applyCustomGestalt(key: String, value: Any?, respring: Bool) {
        let raw = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            lastMessage = "Enter a MobileGestalt key name."
            return
        }
        let keyPath = raw.hasPrefix("CacheExtra.") ? raw : "CacheExtra.\(raw)"
        runWork("Writing custom MobileGestalt key…", respring: respring) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            let directRoute = self.ensureMobileGestaltAccess()
            let route = directRoute ?? (self.escapeActive ? "escape (KAMUI fallback)" : nil)
            guard let route else {
                let why = self.mgLastError.isEmpty ? "no sandbox grant" : self.mgLastError
                return ["GESTALT CUSTOM \(keyPath): FAIL — no route (\(why))"]
            }
            let ok: Bool
            if directRoute != nil {
                ok = self.writeGestaltDirect(keyPath: keyPath, value: value)
            } else {
                ok = mdc_set_plist_key(self.mgPath, keyPath, value, true)
            }
            if ok {
                let action = value == nil ? "removed" : "set"
                lines.append("GESTALT CUSTOM \(keyPath): \(action) via \(route)")
            } else {
                let err = directRoute != nil ? self.mgLastError : mdc_last_error()
                lines.append("GESTALT CUSTOM \(keyPath): FAIL — \(err)")
            }
            return lines
        }
    }

    // MARK: Home combined apply

    func applyHomeTweaks(springboard: [SpringboardTweak: Bool],
                         prefs: [SpringboardPref: Bool],
                         respring: Bool) {
        runWork("Applying Home tweaks…", respring: respring) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            if !springboard.isEmpty {
                lines += self.springboardTweaksSync(springboard)
            }
            if !prefs.isEmpty {
                lines += self.springboardPrefsSync(prefs)
            }
            return lines
        }
    }

    // MARK: Explore presets

    func applyPreset(_ preset: PlugPreset) {
        runWork("Applying preset: \(preset.title)…", respring: preset.respring,
                after: { [weak self] in self?.refreshBlacklistStatus() }) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            if !preset.springboard.isEmpty {
                lines += self.springboardTweaksSync(preset.springboard)
            }
            if !preset.prefs.isEmpty {
                lines += self.springboardPrefsSync(preset.prefs)
            }
            if !preset.gestalt.isEmpty {
                lines += self.gestaltSync(preset.gestalt)
            }
            if preset.clearBlacklists {
                let rows = mdc_blacklist_clear()
                for row in rows {
                    let name = (row["name"] as? String) ?? "?"
                    let ok = Self.boolValue(row["ok"])
                    let status = (row["status"] as? String) ?? ""
                    lines.append("BLACKLIST \(name): \(ok ? "ok" : "FAIL") — \(status)")
                }
            }
            return lines
        }
    }

    // MARK: Status Bar tweaks

    func applyStatusBarTweaks(_ selections: [StatusBarTweak: Bool], respring: Bool) {
        guard !selections.isEmpty else {
            lastMessage = "No status bar tweaks selected."
            return
        }
        runWork("Writing status bar preferences…", respring: respring) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            let globalPath = "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
            for tweak in StatusBarTweak.allCases where selections[tweak] != nil {
                let enabled = selections[tweak] ?? false
                let path = tweak.usesGlobalPreferences ? globalPath : self.springboardPrefsPath
                let value: Any?
                if tweak == .showClockSeconds {
                    value = enabled ? ["1": "HH:mm:ss", "2": "HH:mm:ss"] : nil
                } else {
                    value = enabled
                }
                let ok = mdc_set_plist_key(path, tweak.rawValue, value, true)
                lines.append("STATUS \(tweak.title): \(ok ? (enabled ? "on" : "off") : "FAIL — " + mdc_last_error())")
                if tweak == .showRSSI {
                    _ = mdc_set_plist_key(self.springboardPrefsPath, tweak.rawValue, enabled, true)
                }
            }
            return lines
        }
    }

    // MARK: System Extras preferences

    func applySystemExtras(_ selections: [String: Bool], respring: Bool) {
        runWork("Writing system extras…", respring: respring) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            for tweak in SystemExtrasCatalog.all where selections[tweak.id] != nil {
                let enabled = selections[tweak.id] ?? false
                let value: Any? = enabled ? (tweak.onValue ?? true) : nil
                var okAll = true
                for key in [tweak.key] + tweak.companionKeys {
                    let ok = mdc_set_plist_key(tweak.domain.path, key, value, true)
                    if !ok {
                        okAll = false
                        lines.append("EXTRA \(tweak.title): FAIL — \(mdc_last_error())")
                        break
                    }
                }
                if okAll { lines.append("EXTRA \(tweak.title): \(enabled ? "on" : "off")") }
            }
            return lines
        }
    }

    // MARK: System animations & fonts

    private static let emptyPreferencePlist = Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" +
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n" +
        "<plist version=\"1.0\">\n<dict/>\n</plist>\n").utf8)

    /// Writes UIAnimationDragCoefficient and the selected SpringBoard animation switches.
    func applyAnimationTweaks(dragCoefficient: Double, selections: [AnimationTweak: Bool], respring: Bool) {
        let clamped = min(max(dragCoefficient, 0.05), 10.0)
        runWork("Writing animation preferences…", respring: respring) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            let globalPath = "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
            let uiKitPath = "/private/var/mobile/Library/Preferences/com.apple.UIKit.plist"

            func ensurePlist(_ path: String) {
                if mdc_read_file(path) == nil {
                    _ = mdc_write_file(path, PlugModel.emptyPreferencePlist, false)
                }
            }
            func writeKey(_ path: String, _ key: String, _ value: Any?, _ label: String) {
                ensurePlist(path)
                let ok = mdc_set_plist_key(path, key, value, true)
                if ok {
                    lines.append("ANIM \(label): \(value == nil ? "removed" : "set")")
                } else {
                    lines.append("ANIM \(label): FAIL — \(mdc_last_error())")
                }
            }

            let coefficient = NSNumber(value: clamped)
            writeKey(uiKitPath, "UIAnimationDragCoefficient", coefficient,
                     "com.apple.UIKit UIAnimationDragCoefficient = \(String(format: "%.2f", clamped))×")
            writeKey(globalPath, "UIAnimationDragCoefficient", coefficient,
                     ".GlobalPreferences UIAnimationDragCoefficient = \(String(format: "%.2f", clamped))×")

            for tweak in AnimationTweak.allCases where selections[tweak] != nil {
                let enabled = selections[tweak] ?? false
                let value: Any? = enabled ? true : nil
                writeKey(globalPath, tweak.rawValue, value, "\(tweak.rawValue) \(enabled ? "on" : "off")")
                writeKey(self.springboardPrefsPath, tweak.rawValue, value,
                         "\(tweak.rawValue) (SpringBoard) \(enabled ? "on" : "off")")
            }
            return lines
        }
    }

    /// Attempts to overwrite the sealed system font files with a custom font.
    /// The original is backed up first (both in MDCBackups and Documents/Plug/Fonts/Backups).
    func replaceSystemFont(data: Data, target: SystemFontTarget, respring: Bool, completion: @escaping (String) -> Void) {
        runWork("Replacing \(target.fileName)…", respring: respring, after: { [weak self] in
            completion(self?.lastMessage ?? "")
        }) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            let fm = FileManager.default
            try? fm.createDirectory(at: FontStore.backupsDir, withIntermediateDirectories: true)
            let backupURL = FontStore.backupsDir.appendingPathComponent(target.fileName)
            var foundAny = false
            for path in target.targetPaths {
                guard let original = mdc_read_file(path) else { continue }
                foundAny = true
                if !fm.fileExists(atPath: backupURL.path) {
                    try? original.write(to: backupURL, options: .atomic)
                }
                var ok = mdc_overwrite_file(path, data, true)
                var via = "overwrite"
                if !ok {
                    let firstError = mdc_last_error()
                    ok = mdc_write_file(path, data, true)
                    via = "write"
                    if !ok {
                        lines.append("FONT \(path): FAIL — \(firstError); fallback: \(mdc_last_error())")
                        continue
                    }
                }
                if let check = mdc_read_file(path), check.count >= data.count,
                   check.prefix(data.count) == data.prefix(data.count) {
                    lines.append("FONT \(path): replaced via \(via) (\(data.count) B) · backup saved")
                } else {
                    lines.append("FONT \(path): FAIL — read-back verification mismatch")
                }
            }
            if !foundAny {
                lines.append("FONT \(target.fileName): FAIL — target not found or unreadable (\(mdc_last_error()))")
            }
            return lines
        }
    }

    func restoreSystemFont(target: SystemFontTarget, respring: Bool, completion: @escaping (String) -> Void) {
        runWork("Restoring \(target.fileName)…", respring: respring, after: { [weak self] in
            completion(self?.lastMessage ?? "")
        }) { [weak self] in
            guard let self else { return [] }
            var lines: [String] = []
            var restored = 0
            for path in target.targetPaths where mdc_has_backup(path) {
                if mdc_restore_file(path) {
                    lines.append("FONT \(path): restored from MDC backup")
                    restored += 1
                } else {
                    lines.append("FONT \(path): FAIL — \(mdc_last_error())")
                }
            }
            if restored == 0 {
                let backupURL = FontStore.backupsDir.appendingPathComponent(target.fileName)
                if let backup = try? Data(contentsOf: backupURL) {
                    for path in target.targetPaths where mdc_read_file(path) != nil {
                        let ok = mdc_overwrite_file(path, backup, false) || mdc_write_file(path, backup, false)
                        if ok {
                            lines.append("FONT \(path): restored from Plug backup (\(backup.count) B)")
                            restored += 1
                        } else {
                            lines.append("FONT \(path): FAIL — \(mdc_last_error())")
                        }
                    }
                }
            }
            if restored == 0 && lines.isEmpty {
                lines.append("FONT \(target.fileName): FAIL — no backup found")
            }
            return lines
        }
    }

    // MARK: Certificate blacklists

    private func airliftWriteFiles(pairing: String, files: [(name: String, data: Data)]) throws {
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("plug-blacklist-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        for file in files {
            try file.data.write(to: stage.appendingPathComponent(file.name), options: .atomic)
        }
        try AirliftClient.shared.writeDirectory(
            pairingPath: pairing,
            sourceDir: stage.path,
            targetDir: "/private/var/db/MobileIdentityData",
            log: nil
        )
    }

    private func airliftReadFile(pairing: String, path: String) -> Data? {
        try? AirliftClient.shared.readFile(pairingPath: pairing, iosPath: path, log: nil)
    }

    func refreshBlacklistStatus() {
        guard !blacklistBusy else { return }
        blacklistBusy = true
        let pairing = pairingPathIfPresent()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let rows = mdc_blacklist_status()
            var files = Self.parseBlacklistRows(rows)
            // If MDC/hotd0g cannot stat the path but AirLift is paired, probe
            // existence through the AirTraffic read channel.
            if let pairing {
                for (index, file) in files.enumerated() where !file.exists {
                    if let data = self?.airliftReadFile(pairing: pairing, path: file.path) {
                        files[index] = PlugBlacklistFile(
                            name: file.name, path: file.path, exists: true,
                            empty: data.isEmpty || data.range(of: Data("<dict/>".utf8)) != nil,
                            backup: file.backup, size: data.count,
                            detail: "read via AirLift"
                        )
                    }
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.blacklistBusy = false
                self.airliftPaired = pairing != nil
                self.blacklistFiles = files
                if let note = self.airliftBlacklistNote, !note.isEmpty {
                    self.blacklistMessage = note
                } else if !self.canEditBlacklists {
                    self.blacklistMessage = "Open the escape lease or pair AirLift, then Check."
                } else if files.isEmpty {
                    self.blacklistMessage = "No MobileIdentityData rows."
                } else {
                    let present = files.filter { $0.exists }.count
                    let missing = files.filter { !$0.exists && $0.detail.localizedCaseInsensitiveContains("not present") }.count
                    let blocked = files.count - present - missing
                    var parts = ["\(present)/\(files.count) present"]
                    if missing > 0 { parts.append("\(missing) absent") }
                    if blocked > 0 { parts.append("\(blocked) no access") }
                    self.blacklistMessage = parts.joined(separator: " · ")
                }
            }
        }
    }

    func clearBlacklists() {
        let pairing = pairingPathIfPresent()
        guard escapeActive || pairing != nil else {
            blacklistMessage = "The escape lease is not open and no AirLift pairing file is present."
            lastMessage = "Open the escape lease or pair AirLift first."
            return
        }
        guard !blacklistBusy else { return }
        blacklistBusy = true
        blacklistMessage = "Clearing certificate blacklists…"
        airliftBlacklistNote = nil
        appendLog("[plug] clear certificate blacklists")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var resultRows = mdc_blacklist_clear()
            var lines = Self.blacklistLines(resultRows)

            var failedNames = Set<String>()
            for row in resultRows {
                if !Self.boolValue(row["ok"]), let name = row["name"] as? String { failedNames.insert(name) }
            }
            if let pairing, !failedNames.isEmpty {
                let files = Self.blacklistPaths.filter { failedNames.contains($0.name) }.map {
                    (name: $0.name, data: Self.blankBlacklistPlist)
                }
                do {
                    try self?.airliftWriteFiles(pairing: pairing, files: files)
                    let names = files.map { $0.name }.joined(separator: ", ")
                    lines.append("BLACKLIST AirLift: ok — created/wrote \(files.count) file(s): \(names)")
                    resultRows = resultRows.map { row in
                        let name = (row["name"] as? String) ?? ""
                        guard failedNames.contains(name) else { return row }
                        var copy = row
                        copy["ok"] = true
                        copy["status"] = "created/written via AirLift"
                        copy["via"] = "airlift"
                        return copy
                    }
                    failedNames.removeAll()
                } catch {
                    lines.append("BLACKLIST AirLift: FAIL — \(error.localizedDescription)")
                }
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.blacklistBusy = false
                for line in lines { self.appendLog(line) }
                let okCount = resultRows.filter { Self.boolValue($0["ok"]) }.count
                let allOK = failedNames.isEmpty && okCount > 0
                if allOK, let pairing {
                    let usedAirLift = resultRows.contains { ($0["via"] as? String) == "airlift" }
                    if usedAirLift {
                        self.airliftPaired = true
                        self.airliftBlacklistNote = "Cleared/written via AirLift — \(okCount)/\(resultRows.count) OK (pairing \((pairing as NSString).lastPathComponent))."
                        let previousFiles = self.blacklistFiles
                        self.blacklistFiles = Self.blacklistPaths.map { item in
                            let hadBackup = previousFiles.first(where: { $0.path == item.path })?.backup ?? false
                            return PlugBlacklistFile(name: item.name, path: item.path, exists: true, empty: true,
                                                     backup: hadBackup, size: Self.blankBlacklistPlist.count,
                                                     detail: "written via AirLift")
                        }
                    }
                }
                self.blacklistMessage = allOK
                    ? (self.airliftBlacklistNote ?? "Certificate blacklists cleared.")
                    : "\(failedNames.count) failure(s) — see log"
                self.lastMessage = self.blacklistMessage
                if !allOK { self.refreshBlacklistStatus() }
            }
        }
    }

    func restoreBlacklists() {
        let pairing = pairingPathIfPresent()
        guard escapeActive || pairing != nil else {
            blacklistMessage = "The escape lease is not open and no AirLift pairing file is present."
            lastMessage = "Open the escape lease or pair AirLift first."
            return
        }
        guard !blacklistBusy else { return }
        blacklistBusy = true
        blacklistMessage = "Restoring certificate blacklists…"
        airliftBlacklistNote = nil
        appendLog("[plug] restore certificate blacklists")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var resultRows = mdc_blacklist_restore()
            var lines = Self.blacklistLines(resultRows)

            var failedPaths = Set<String>()
            for row in resultRows {
                if !Self.boolValue(row["ok"]), let path = row["path"] as? String { failedPaths.insert(path) }
            }
            if let pairing, !failedPaths.isEmpty {
                var files: [(name: String, data: Data)] = []
                for path in failedPaths {
                    guard let bak = mdc_backup_path(path),
                          let data = try? Data(contentsOf: URL(fileURLWithPath: bak)) else { continue }
                    files.append((name: (path as NSString).lastPathComponent, data: data))
                }
                if !files.isEmpty {
                    do {
                        try self?.airliftWriteFiles(pairing: pairing, files: files)
                        let names = files.map { $0.name }
                        lines.append("BLACKLIST AirLift restore: ok — \(files.count) file(s): \(names.joined(separator: ", "))")
                        let restoredPaths = failedPaths.filter { names.contains(($0 as NSString).lastPathComponent) }
                        failedPaths.subtract(restoredPaths)
                        resultRows = resultRows.map { row in
                            let path = (row["path"] as? String) ?? ""
                            let name = (path as NSString).lastPathComponent
                            guard names.contains(name) else { return row }
                            var copy = row
                            copy["ok"] = true
                            copy["status"] = "restored via AirLift"
                            copy["via"] = "airlift"
                            return copy
                        }
                    } catch {
                        lines.append("BLACKLIST AirLift restore: FAIL — \(error.localizedDescription)")
                    }
                }
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.blacklistBusy = false
                for line in lines { self.appendLog(line) }
                let okCount = resultRows.filter { Self.boolValue($0["ok"]) }.count
                let allOK = failedPaths.isEmpty && okCount > 0
                self.blacklistMessage = allOK
                    ? "Restored \(okCount) backup(s)."
                    : "\(failedPaths.count) restore failure(s) — see log"
                self.lastMessage = self.blacklistMessage
                self.refreshBlacklistStatus()
            }
        }
    }

    private static func blacklistLines(_ rows: [[String: Any]]) -> [String] {
        rows.map { row in
            let name = (row["name"] as? String) ?? "?"
            let ok = boolValue(row["ok"])
            let status = (row["status"] as? String) ?? ""
            return "BLACKLIST \(name): \(ok ? "ok" : "FAIL") — \(status)"
        }
    }

    private static func boolValue(_ value: Any?) -> Bool {
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        return false
    }

    private static func parseBlacklistRows(_ rows: [[String: Any]]) -> [PlugBlacklistFile] {
        rows.compactMap { row in
            guard let name = row["name"] as? String, let path = row["path"] as? String else { return nil }
            return PlugBlacklistFile(
                name: name,
                path: path,
                exists: boolValue(row["exists"]),
                empty: boolValue(row["empty"]),
                backup: boolValue(row["backup"]),
                size: (row["size"] as? NSNumber)?.intValue ?? 0,
                detail: (row["detail"] as? String) ?? ""
            )
        }
    }
}

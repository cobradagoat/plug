import SwiftUI

enum ExtraDomain: String {
    case springboard = "com.apple.springboard"
    case global = ".GlobalPreferences"
    case camera = "com.apple.camera"
    case coreAnimation = "com.apple.coreanimation"
    case pasteboard = "com.apple.Pasteboard"
    case accessibility = "com.apple.Accessibility"
    case safari = "com.apple.mobilesafari"
    case coreMotion = "com.apple.coremotion"
    case chronod = "com.apple.chronod"

    var path: String {
        if self == .global {
            return "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
        }
        return "/var/mobile/Library/Preferences/\(rawValue).plist"
    }
}

struct SystemExtraTweak: Identifiable {
    let key: String
    let domain: ExtraDomain
    let group: String
    let title: String
    let detail: String
    var onValue: Any? = nil
    var companionKeys: [String] = []
    var minOS: Int? = nil
    var maxIPhoneMajor: Int? = nil

    var id: String { "\(domain.rawValue)|\(key)" }
}

enum SystemExtrasCatalog {
    static let groups: [String] = [
        "Dynamic Island", "Lock Screen", "Power", "Notifications",
        "Home Screen", "Display", "Safari", "Clipboard", "Accessibility",
        "Camera", "Camera Features", "Developer"
    ]

    static let all: [SystemExtraTweak] = [
        // Dynamic Island
        .init(key: "SBAlwaysShowSystemApertureInSnapshots", domain: .springboard, group: "Dynamic Island",
              title: "Show Dynamic Island in screenshots",
              detail: "Keep the Dynamic Island visible in screenshots with no active Live Activity."),
        .init(key: "SBSuppressDynamicIslandCompletely", domain: .springboard, group: "Dynamic Island",
              title: "Hide the Dynamic Island UI",
              detail: "Suppresses the software Dynamic Island; the physical cutout stays."),
        // Lock Screen
        .init(key: "SBShowAuthenticationEngineeringUI", domain: .springboard, group: "Lock Screen",
              title: "Show authentication debug lines",
              detail: "Draws the red/green engineering indicators during Lock Screen authentication."),
        .init(key: "SBNeverBreadcrumb", domain: .springboard, group: "Lock Screen",
              title: "Hide back-to-app breadcrumb",
              detail: "Removes the top-left “back to …” chip after following a link into another app."),
        .init(key: "SBShowSupervisionTextOnLockScreen", domain: .springboard, group: "Lock Screen",
              title: "Show supervision text on Lock Screen",
              detail: "Shows the device-supervision line on the Lock Screen."),
        .init(key: "SBDontLockAfterCrash", domain: .springboard, group: "Lock Screen",
              title: "Don’t lock after a crash",
              detail: "Keeps the device unlocked after a SpringBoard crash."),
        // Power
        .init(key: "SBHideACPower", domain: .springboard, group: "Power",
              title: "Hide the charging banner",
              detail: "Hides the on-screen charging notice."),
        .init(key: "SBDontDimOrLockOnAC", domain: .springboard, group: "Power",
              title: "Stay awake while charging",
              detail: "Prevents auto-dimming and locking while connected to power."),
        .init(key: "SBHideLowPowerAlerts", domain: .springboard, group: "Power",
              title: "Hide low power alerts",
              detail: "Hides low-battery prompts."),
        // Notifications
        .init(key: "SBSuppressNoSimAlert", domain: .global, group: "Notifications",
              title: "Suppress “No SIM Card Installed” alert",
              detail: "Hides the No SIM popup on SIM-free devices."),
        .init(key: "SBAllowNotificationsDuringScreenSharing", domain: .global, group: "Notifications",
              title: "Allow notifications while screen sharing",
              detail: "Shows notification banners during screen recording or AirPlay mirroring."),
        // Home Screen
        .init(key: "SBForceAllAppsToSupportLimitedResizing", domain: .global, group: "Home Screen",
              title: "Force window resizing support",
              detail: "Allows every app to be resized in windowed / foldable multitasking."),
        .init(key: "SBDisableIconFlyInAnimation", domain: .global, group: "Home Screen",
              title: "Skip unlock icon fly-in animation",
              detail: "Skips the Home Screen icon fly-in transition when unlocking."),
        .init(key: "SBDisableSnapshots", domain: .global, group: "Home Screen",
              title: "Disable App Switcher snapshots",
              detail: "Stops SpringBoard from capturing app preview snapshots."),
        .init(key: "SBDisableParallax", domain: .global, group: "Home Screen",
              title: "Disable wallpaper & icon parallax",
              detail: "Turns off the tilt parallax motion effect."),
        .init(key: "SBSuppressAppShortcutTruncation", domain: .global, group: "Home Screen",
              title: "Don’t truncate Quick Action titles",
              detail: "Shows full multi-word action titles when long-pressing app icons."),
        .init(key: "EnableWakeGestureHaptic", domain: .coreMotion, group: "Home Screen",
              title: "Haptic tap on Raise to Wake",
              detail: "Plays a subtle haptic tap whenever Raise to Wake turns on the screen."),
        // Display
        .init(key: "CAEnableExternalHighRefreshRateAndVRR", domain: .coreAnimation, group: "Display",
              title: "External display high refresh rate & VRR",
              detail: "Unlocks high refresh rate and VRR on external USB-C displays."),
        // Safari
        .init(key: "DebugUnlimitedTabsEnabled", domain: .safari, group: "Safari",
              title: "Unlimited Safari tabs",
              detail: "Removes Safari’s 500-tab limit."),
        .init(key: "WBSAutoDarkModeEnabled", domain: .safari, group: "Safari",
              title: "Safari automatic dark mode",
              detail: "Enables automatic dark appearance for light websites.", minOS: 27),
        // Clipboard
        .init(key: "UseContinuity", domain: .pasteboard, group: "Clipboard",
              title: "Disable Universal Clipboard only",
              detail: "Stops cross-device clipboard sync while keeping Handoff enabled.", onValue: false),
        .init(key: "AnnounceAllPastes", domain: .pasteboard, group: "Clipboard",
              title: "Announce all silent pastes",
              detail: "Forces the paste banner even for silently allowed background reads."),
        .init(key: "PlaySoundOnPaste", domain: .pasteboard, group: "Clipboard",
              title: "Play sound on paste",
              detail: "Plays a system alert sound when an app pastes from the clipboard."),
        // Accessibility
        .init(key: "AXSBackTapConfirmationBannerEnabled", domain: .accessibility, group: "Accessibility",
              title: "Hide Back Tap confirmation banner",
              detail: "Suppresses the top banner when triggering Back Tap.", onValue: false),
        .init(key: "AXSHapticMusicEnhancedPercussion", domain: .accessibility, group: "Accessibility",
              title: "Music Haptics enhanced percussion",
              detail: "Boosts drum and percussion tactile feedback."),
        .init(key: "AXSHapticMusicEnhancedVocals", domain: .accessibility, group: "Accessibility",
              title: "Music Haptics enhanced vocals",
              detail: "Boosts vocal tactile feedback."),
        .init(key: "AXSAssistiveTouchBubbleModeEnabled", domain: .accessibility, group: "Accessibility",
              title: "AssistiveTouch bubble mode",
              detail: "Enables the floating bubble interaction style."),
        // Camera
        .init(key: "CAMUserPreferenceEnableHistogram", domain: .camera, group: "Camera",
              title: "Live histogram", detail: "Shows a real-time histogram in the Camera viewfinder.",
              companionKeys: ["CAMFeatureDevelopmentEnableHistogram"]),
        .init(key: "CAMUserPreferenceEnableZoomPIP", domain: .camera, group: "Camera",
              title: "Telephoto zoom PIP", detail: "Shows a corner framing preview when zoomed in."),
        .init(key: "CAMUserPreferenceEnableCaptureIndicators", domain: .camera, group: "Camera",
              title: "Viewfinder pro indicators", detail: "Enables top-bar capture indicators.",
              companionKeys: ["CAMFeatureDevelopmentCaptureIndicatorsSupported"]),
        .init(key: "CAMUserPreferenceAlwaysShowExposureDurationIndicator", domain: .camera, group: "Camera",
              title: "Always show shutter speed", detail: "Keeps live exposure duration visible."),
        .init(key: "CAMUserPreferenceAlwaysShowWhiteBalanceIndicator", domain: .camera, group: "Camera",
              title: "Always show white balance", detail: "Keeps live white balance visible."),
        .init(key: "CAMUserPreferenceAlwaysShowLensApertureIndicator", domain: .camera, group: "Camera",
              title: "Always show lens aperture", detail: "Keeps live aperture readout visible."),
        .init(key: "CAMUserPreferenceAlwaysShowLensPositionIndicator", domain: .camera, group: "Camera",
              title: "Always show focus distance", detail: "Keeps live manual focus distance visible."),
        .init(key: "CAMUserPreferenceAlwaysShowFrontPIPIndicator", domain: .camera, group: "Camera",
              title: "Always show Dual Capture PIP indicator", detail: "Keeps front PIP status visible."),
        .init(key: "CAMUserPreferenceDisableBurstFromTimer", domain: .camera, group: "Camera",
              title: "Single shot on timer", detail: "Takes one photo instead of a 10-burst with the self-timer."),
        .init(key: "CAMUserPreferencePreserveAllSettings", domain: .camera, group: "Camera",
              title: "Preserve all Camera settings", detail: "Remembers all Camera modes and controls across launches."),
        .init(key: "CAMUserPreferenceStarburstMitigation", domain: .camera, group: "Camera",
              title: "Night starburst mitigation", detail: "Reduces starburst glare in night photos."),
        .init(key: "CAMUserPreferenceProvenanceCaptureEnabled", domain: .camera, group: "Camera",
              title: "C2PA provenance capture", detail: "Embeds C2PA authenticity metadata in photos."),
        .init(key: "CAMUserPreferenceSolCamShowOrientationOverlay", domain: .camera, group: "Camera",
              title: "Orientation guide overlay", detail: "Shows the Camera orientation guide."),
        .init(key: "CAMFeatureDevelopmentDisableAudio", domain: .camera, group: "Camera",
              title: "Mute video recording audio", detail: "Disables audio capture when recording video."),
        .init(key: "CAMFeatureDevelopmentUsePhoneAltLayout", domain: .camera, group: "Camera",
              title: "Alternate Camera UI layout", detail: "Uses the alternate iPhone layout in Camera."),
        .init(key: "CAMFeatureDevelopmentFrontRearSimultaneousVideo", domain: .camera, group: "Camera",
              title: "Dual front & rear video", detail: "Enables simultaneous front and rear video recording.",
              companionKeys: ["CAMUserPreferenceEnableFrontRearSimultaneousVideo",
                              "CAMUserPreferencePreserveFrontRearSimultaneousVideoEnabled"]),
        // Camera Features
        .init(key: "CAMFeatureDevelopmentAllowSuperWideTeleNightMode", domain: .camera, group: "Camera Features",
              title: "Ultra Wide & Telephoto Night mode", detail: "Enables Night mode on Ultra Wide/Tele lenses on older models.",
              maxIPhoneMajor: 12),
        .init(key: "CAMFeatureDevelopmentAllowCinematicAudio", domain: .camera, group: "Camera Features",
              title: "Cinematic audio mixing", detail: "Enables Cinematic audio capture on older models.", maxIPhoneMajor: 16),
        .init(key: "CAMFeatureDevelopmentAllowTrueVideo", domain: .camera, group: "Camera Features",
              title: "TrueVideo", detail: "Enables TrueVideo capture on older models.", maxIPhoneMajor: 16),
        .init(key: "CAMFeatureDevelopmentAllowSmartFraming", domain: .camera, group: "Camera Features",
              title: "Smart Framing", detail: "Enables Center Stage / Smart Framing on older models.",
              minOS: 26, maxIPhoneMajor: 17),
        .init(key: "CAMFeatureDevelopmentAllowAutoSmartFraming", domain: .camera, group: "Camera Features",
              title: "Auto Smart Framing", detail: "Enables automatic Smart Framing on older models.",
              minOS: 26, maxIPhoneMajor: 17),
        .init(key: "CAMFeatureDevelopmentPersonalPhotographerSupported", domain: .camera, group: "Camera Features",
              title: "Personal Photographer mode", detail: "Enables the guided capture mode.", onValue: 1,
              companionKeys: ["CAMFeatureDevelopmentPersonalPhotographerInVideoModeSupported",
                              "CAMFeatureDevelopmentAlwaysShowPersonalPhotographerCaptureButton"], minOS: 27),
        // Developer
        .init(key: "showInternalWidgets", domain: .chronod, group: "Developer",
              title: "Show hidden internal system widgets", detail: "Unlocks internal diagnostic widgets in the gallery."),
        .init(key: "MetalForceHudEnabled", domain: .global, group: "Developer",
              title: "Metal performance HUD", detail: "Forces the Metal performance overlay on Metal apps."),
        .init(key: "AccessoryDeveloperEnabled", domain: .global, group: "Developer",
              title: "Accessory developer mode", detail: "Enables accessory developer options."),
    ]

    static var visible: [SystemExtraTweak] {
        let osMajor = IOSRuntime.version.major
        let hw = iphoneMajor
        return all.filter { tweak in
            if let minOS = tweak.minOS, osMajor < minOS { return false }
            if let maxHW = tweak.maxIPhoneMajor, let hw, hw > maxHW { return false }
            return true
        }
    }

    static var iphoneMajor: Int? {
        let model = IOSRuntime.version.deviceModel
        guard model.hasPrefix("iPhone") else { return nil }
        let digits = model.dropFirst("iPhone".count).prefix { $0.isNumber }
        return Int(digits)
    }
}

struct ExtrasView: View {
    @EnvironmentObject private var model: PlugModel
    @AppStorage("autoRespring") private var autoRespring = true
    @State private var selections: [String: Bool] = [:]

    private var visible: [SystemExtraTweak] { SystemExtrasCatalog.visible }

    var body: some View {
        List {
            Section {
                Button {
                    applySelections()
                } label: {
                    Label("Apply Selected Extras", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.busy || !model.escapeActive || selectedCount == 0)

                Button(role: .destructive) {
                    resetSelections()
                } label: {
                    Label("Clear All Extras", systemImage: "arrow.uturn.backward")
                }
                .disabled(model.busy || selectedCount == 0)

                Toggle("Auto respring after apply", isOn: $autoRespring)
                    .tint(Plug.accent)
            } header: {
                Text("Apply")
            } footer: {
                Text("Writes preference keys into their app domains through the active escape lease. Every change is backed up. Camera/Safari changes may require relaunching the app; SpringBoard changes need a respring.")
            }

            ForEach(SystemExtrasCatalog.groups, id: \.self) { group in
                let items = visible.filter { $0.group == group }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { tweak in
                            Toggle(isOn: binding(tweak)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tweak.title)
                                    Text(tweak.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .tint(Plug.accent)
                        }
                    } header: {
                        Text(group)
                    }
                }
            }

            Section("Status") {
                HStack(alignment: .top, spacing: 10) {
                    if model.busy { ProgressView() }
                    Text(model.lastMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("System Extras")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
    }

    private var selectedCount: Int {
        visible.filter { selections[$0.id] == true }.count
    }

    private func load() {
        var out: [String: Bool] = [:]
        for tweak in SystemExtrasCatalog.all {
            out[tweak.id] = UserDefaults.standard.bool(forKey: "extra_\(tweak.id)")
        }
        selections = out
    }

    private func binding(_ tweak: SystemExtraTweak) -> Binding<Bool> {
        Binding(
            get: { selections[tweak.id] ?? false },
            set: { next in
                selections[tweak.id] = next
                UserDefaults.standard.set(next, forKey: "extra_\(tweak.id)")
            }
        )
    }

    private func applySelections() {
        var dict: [String: Bool] = [:]
        for tweak in SystemExtrasCatalog.all {
            dict[tweak.id] = selections[tweak.id] ?? false
        }
        model.applySystemExtras(dict, respring: autoRespring)
    }

    private func resetSelections() {
        var dict: [String: Bool] = [:]
        for tweak in SystemExtrasCatalog.all {
            dict[tweak.id] = false
            selections[tweak.id] = false
            UserDefaults.standard.set(false, forKey: "extra_\(tweak.id)")
        }
        model.applySystemExtras(dict, respring: autoRespring)
    }
}

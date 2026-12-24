import AppIntents
import WidgetKit
import SwiftUI

enum PlugPresetEntity: String, AppEnum {
    case ghostHome = "ghost-home"
    case dynamicIsland = "dynamic-island"
    case chimeCharge = "chime-charge"
    case uncaged = "uncaged"
    case powerUser = "power-user"
    case minimalHome = "minimal-home"
    case alwaysOn = "always-on"
    case quietPhone = "quiet-phone"
    case fullUnlock = "full-unlock"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Plug Preset"
    static var caseDisplayRepresentations: [PlugPresetEntity: DisplayRepresentation] = [
        .ghostHome: "Ghost Home",
        .dynamicIsland: "Dynamic Island+",
        .chimeCharge: "Chime & Charge",
        .uncaged: "Uncaged",
        .powerUser: "Power User",
        .minimalHome: "Minimal Home",
        .alwaysOn: "Always On",
        .quietPhone: "Quiet Phone",
        .fullUnlock: "Full Unlock"
    ]
}

struct ApplyPlugPresetIntent: AppIntent {
    static var title: LocalizedStringResource = "Apply Plug Preset"
    static var description = IntentDescription("Runs a built-in Plug preset after checking the active escape lease.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Preset")
    var preset: PlugPresetEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let applied = await MainActor.run { () -> Bool in
            guard let found = PlugPreset.builtIn.first(where: { $0.id == preset.rawValue }) else { return false }
            PlugModel.shared.applyPreset(found)
            return true
        }
        if applied {
            return .result(dialog: "Applying \(preset.rawValue) preset in Plug.")
        }
        return .result(dialog: "Preset not found.")
    }
}

struct PanicRestoreIntent: AppIntent {
    static var title: LocalizedStringResource = "Panic Restore"
    static var description = IntentDescription("Restores Plug backups, original icon layout, passcode artwork and removes custom wallpapers.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run { PlugModel.shared.performPanicRestore() }
        return .result(dialog: "Running Panic Restore in Plug.")
    }
}

struct SetWelcomeNameIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Welcome Widget Names"
    static var description = IntentDescription("Updates the names shown by the Plug Welcome widget. Separate multiple names with commas or new lines.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Names", description: "One or more names, separated by commas or new lines")
    var names: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let cleaned = names.components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let defaults = UserDefaults(suiteName: "group.com.c0br4.plug")
        defaults?.set(cleaned.joined(separator: "\n"), forKey: "welcomeWidgetNames")
        defaults?.set(cleaned.first ?? "Friend", forKey: "welcomeWidgetName")
        defaults?.synchronize()
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Updated Welcome widget names.")
    }
}


struct PlugShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PanicRestoreIntent(),
            phrases: ["Panic restore in \(.applicationName)"],
            shortTitle: "Panic Restore",
            systemImageName: "exclamationmark.triangle.fill"
        )
    }
}

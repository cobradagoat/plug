import SwiftUI

@main
struct PlugApp: App {
    @StateObject private var model = PlugModel.shared
    @AppStorage("plug.appearance") private var appearance = "dark"

    init() {
        UserDefaults.standard.register(defaults: [
            "autoRespring": true,
            "promptBeforeRespring": true,
            "plug.appearance": "dark",
            "plug.accent": "blue",
            "plug.haptics": true,
            "showHomeSupport": true,
            "showHomeActivity": true,
            PlugLocalization.languageKey: "system"
        ])
        // Route AirLift Rust/idevice tracing into the AirLift Log page.
        _ = al_log_init({ _, msg in
            guard let msg else { return }
            LogCenter.shared.append(String(cString: msg))
        }, nil)
        // Load any bundled tweak dylibs selected in Dylib Tweaks before UI builds.
        DylibTweakStore.shared.loadAtLaunch()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(appearance == "dark" ? .dark : (appearance == "light" ? .light : nil))
        }
    }
}

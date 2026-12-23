import SwiftUI

@main
struct PlugApp: App {
    @StateObject private var model = PlugModel.shared

    init() {
        // Route AirLift Rust/idevice tracing into the AirLift Log page.
        _ = al_log_init({ _, msg in
            guard let msg else { return }
            LogCenter.shared.append(String(cString: msg))
        }, nil)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}

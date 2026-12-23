import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: PlugModel
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

            ToolsView()
                .tabItem { Label("Tweak", systemImage: "slider.horizontal.3") }
                .tag(1)

            ExploreView()
                .tabItem { Label("Presets", systemImage: "wand.and.stars") }
                .tag(2)

            AirliftTabView()
                .tabItem { Label("AirLift", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(3)
        }
        .tint(Plug.accent)
        .task {
            model.autoOpenIfNeeded()
        }
        .sheet(isPresented: $model.showEscapeSheet) {
            EscapeSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showLog) {
            LogSheet()
                .environmentObject(model)
        }
    }
}

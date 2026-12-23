import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: PlugModel
    @StateObject private var iconTheme = IconThemeModel()
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

            ToolsView()
                .tabItem { Label("Tweak", systemImage: "wrench.and.screwdriver.fill") }
                .tag(1)

            ExploreView()
                .tabItem { Label("Presets", systemImage: "sparkles") }
                .tag(2)

            AirliftTabView()
                .tabItem { Label("AirLift", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(3)
        }
        .tint(Plug.accent)
        .environmentObject(iconTheme)
        .task {
            model.autoOpenIfNeeded()
        }
        .sheet(isPresented: $model.showEscapeSheet) {
            EscapeSheet()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $model.showLog) {
            LogSheet()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}

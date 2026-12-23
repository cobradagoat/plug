import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: PlugModel
    @StateObject private var iconTheme = IconThemeModel()
    @State private var selection = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selection {
                case 0:
                    HomeView()
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 84) }
                case 1:
                    ToolsView()
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 84) }
                case 2:
                    ExploreView()
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 84) }
                default:
                    AirliftTabView()
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 84) }
                }
            }
            .environmentObject(iconTheme)

            PlugTabBar(selection: $selection)
        }
        .tint(Plug.accent)
        .background(PlugBackground())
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

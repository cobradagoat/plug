import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: PlugModel
    @StateObject private var iconTheme = IconThemeModel()
    @AppStorage("plug.accent") private var accentID = "blue"
    @AppStorage("plug.onboarded") private var onboarded = false
    @State private var showOnboarding = false
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label(L("Home"), systemImage: "house.fill") }
                .tag(0)

            ToolsView()
                .tabItem { Label(L("Tweak"), systemImage: "wrench.and.screwdriver.fill") }
                .tag(1)

            ExploreView()
                .tabItem { Label(L("Presets"), systemImage: "sparkles") }
                .tag(2)

            AirliftTabView()
                .tabItem { Label("AirLift", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(3)
        }
        .tint(Plug.accent)
        .id(accentID)
        .environmentObject(iconTheme)
        .sheet(isPresented: $showOnboarding) {
            OnboardingView {
                onboarded = true
                showOnboarding = false
            }
            .environmentObject(model)
            .interactiveDismissDisabled()
        }
        .onAppear {
            if !onboarded { showOnboarding = true }
        }
        .task {
            model.autoOpenIfNeeded()
        }
        .onOpenURL { url in
            model.handleOpenURL(url)
        }
        .onChange(of: model.selectionRequest) { _, request in
            if let request {
                selection = request
                model.selectionRequest = nil
            }
        }
        .sheet(item: $model.routeTool) { tool in
            NavigationStack {
                tool.destination()
            }
            .environmentObject(model)
            .environmentObject(iconTheme)
        }
        .sheet(isPresented: $model.showEscapeSheet) {
            EscapeSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showLog) {
            LogSheet()
                .environmentObject(model)
        }
        .sheet(item: $model.deepLink) { link in
            deepLinkSheet(link)
                .environmentObject(model)
                .environmentObject(iconTheme)
        }
        .alert("Respring now?", isPresented: $model.showRespringPrompt) {
            Button("Respring Now") { model.acceptRespringPrompt() }
            Button("Later", role: .cancel) { model.dismissRespringPrompt() }
        } message: {
            Text("Changes are ready. Refresh SpringBoard now to see them?")
        }
    }

    @ViewBuilder
    private func deepLinkSheet(_ link: PlugDeepLink) -> some View {
        switch link.kind {
        case .iconTheme:
            NavigationStack {
                IconBatchView(initialURL: link.url)
                    .environmentObject(iconTheme)
            }
        case .passcodeTheme:
            NavigationStack {
                PasscodeThemeView(initialURL: link.url)
                    .environmentObject(model)
            }
        case .liveWallpaper:
            NavigationStack {
                LiveWallpaperView(initialURL: link.url)
                    .environmentObject(model)
            }
        case .themePack:
            ThemePackImportView(url: link.url)
                .environmentObject(model)
                .environmentObject(iconTheme)
        case .unknown:
            NavigationStack {
                List {
                    Section("Unsupported File") {
                        Text("Plug can open .aicon, .passthm and .tendies files. \(link.url.lastPathComponent) was saved to Plug/Incoming.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Import")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.deepLink = nil } } }
            }
        }
    }
}

import SwiftUI
import LocalAuthentication

struct ContentView: View {
    @EnvironmentObject private var model: PlugModel
    @StateObject private var iconTheme = IconThemeModel()
    @AppStorage("plug.accent") private var accentID = "blue"
    @AppStorage("plug.onboarded") private var onboarded = false
    @AppStorage("plug.requireAuth") private var requireAuth = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showOnboarding = false
    @State private var unlocked = false
    @State private var authMessage = ""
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
            if requireAuth && !unlocked { requestUnlock() }
        }
        .onChange(of: onboarded) { _, newValue in
            if !newValue { showOnboarding = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { unlocked = false }
            if phase == .active && requireAuth && !unlocked { requestUnlock() }
        }
        .overlay {
            if requireAuth && !unlocked {
                ZStack {
                    PlugBackground()
                    VStack(spacing: 16) {
                        Image("PlugMark").resizable().scaledToFill().frame(width: 78, height: 78)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        Text("Plug is Locked").font(.title3.weight(.bold))
                        Text("Authenticate with Face ID or your passcode to continue.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 40)
                        if !authMessage.isEmpty {
                            Text(authMessage).font(.caption).foregroundStyle(Plug.red)
                        }
                        Button {
                            requestUnlock()
                        } label: {
                            Label("Unlock Plug", systemImage: "faceid").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal, 50)
                    }
                }
                .ignoresSafeArea()
            }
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

    private func requestUnlock() {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            authMessage = error?.localizedDescription ?? "Authentication is unavailable."
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Plug") { success, error in
            DispatchQueue.main.async {
                if success {
                    unlocked = true
                    authMessage = ""
                } else if let error, (error as NSError).code != LAError.userCancel.rawValue {
                    authMessage = error.localizedDescription
                }
            }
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

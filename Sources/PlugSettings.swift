import SwiftUI
import UIKit

// MARK: - Lightweight localization

enum PlugLocalization {
    static let languageKey = "plug.language"

    static var languageCode: String {
        let selected = UserDefaults.standard.string(forKey: languageKey) ?? "system"
        if selected != "system" { return selected }
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh") { return "zh-Hans" }
        if preferred.hasPrefix("es") { return "es" }
        return "en"
    }

    private static let zhHans: [String: String] = [
        "Home": "主页", "Tweak": "调整", "Presets": "预设", "AirLift": "AirLift",
        "Plug": "Plug", "Device": "设备", "Escape": "逃逸", "Escape Active": "逃逸已启用",
        "Escape offline": "逃逸未启用", "Escape active": "逃逸已启用",
        "Escape Status": "逃逸状态", "Escape Chain": "逃逸链", "Provider": "提供方式",
        "Tools": "工具", "Activity": "活动", "View Log": "查看日志", "Log": "日志",
        "Appearance": "外观", "System Tweaks": "系统调整", "Security": "安全",
        "Icon Themer": "图标主题", "Passcode Theme": "密码键盘主题",
        "Live Wallpapers": "动态壁纸", "Status Bar": "状态栏",
        "Liquid Glass": "液态玻璃", "MobileGestalt": "MobileGestalt",
        "SpringBoard": "SpringBoard", "Custom Keys": "自定义键值",
        "Certificate Blacklists": "证书黑名单", "Backup & Restore": "备份与恢复",
        "Settings": "设置", "Search tweaks and settings": "搜索调整与设置",
        "Pinned": "已固定", "No results": "没有结果",
        "Panic Restore": "紧急恢复", "Apply": "应用", "Apply Preset": "应用预设",
        "Enable": "启用", "Manage": "管理", "Respring": "注销", "Respring SpringBoard": "注销 SpringBoard",
        "Relaunch SpringBoard": "注销 SpringBoard", "Respring Now": "立即注销", "Later": "稍后",
        "Cancel": "取消", "OK": "好", "Done": "完成", "Retry": "重试", "Remove": "移除",
        "Auto respring after applying": "应用后自动注销", "Ask before respringing": "注销前询问",
        "Language": "语言", "System": "跟随系统", "English": "英语", "Spanish": "西班牙语",
        "Chinese (Simplified)": "简体中文", "Interface language": "界面语言",
        "General": "通用", "About": "关于",
        "Backup Center": "备份中心", "Create Backup": "创建备份", "Restore All": "全部恢复",
        "Export Profile": "导出配置", "Import Profile": "导入配置",
        "Saved Profiles": "已保存的配置", "Restore Options": "恢复选项",
        "Panic Restore restores backups, original icons, passcode artwork and removes installed wallpapers, then resprings.": "紧急恢复会恢复备份、原始图标、密码键盘贴图并移除已安装壁纸，然后注销。",
        "Are you sure you want to run Panic Restore?": "确定要执行紧急恢复吗？",
        "Typical tweaks and settings on this device": "搜索本机的调整与设置",
        "iCloud Icon Library": "图标库",
    ]

    private static let spanish: [String: String] = [
        "Home": "Inicio", "Tweak": "Ajustes", "Presets": "Preajustes", "AirLift": "AirLift",
        "Device": "Dispositivo", "Escape": "Escape", "Escape active": "Escape activo",
        "Escape offline": "Escape inactivo", "Escape Status": "Estado del escape",
        "Escape Chain": "Cadena de escape", "Provider": "Proveedor", "Tools": "Herramientas",
        "Activity": "Actividad", "View Log": "Ver registro", "Log": "Registro",
        "Appearance": "Apariencia", "System Tweaks": "Ajustes del sistema", "Security": "Seguridad",
        "Icon Themer": "Temas de iconos", "Passcode Theme": "Tema de código",
        "Live Wallpapers": "Fondos animados", "Status Bar": "Barra de estado",
        "Liquid Glass": "Liquid Glass", "SpringBoard": "SpringBoard",
        "Custom Keys": "Claves personalizadas", "Certificate Blacklists": "Listas de certificados",
        "Backup & Restore": "Copia y restauración", "Settings": "Ajustes",
        "Search tweaks and settings": "Buscar ajustes", "Pinned": "Fijados",
        "No results": "Sin resultados", "Panic Restore": "Restauración de emergencia",
        "Apply": "Aplicar", "Apply Preset": "Aplicar preajuste", "Enable": "Activar",
        "Manage": "Gestionar", "Respring": "Reiniciar UI", "Respring SpringBoard": "Reiniciar SpringBoard",
        "Respring Now": "Reiniciar ahora", "Later": "Después", "Cancel": "Cancelar",
        "OK": "OK", "Done": "Listo", "Retry": "Reintentar", "Remove": "Eliminar",
        "Auto respring after applying": "Reiniciar UI automáticamente al aplicar",
        "Ask before respringing": "Preguntar antes de reiniciar", "Language": "Idioma",
        "System": "Sistema", "English": "Inglés", "Spanish": "Español",
        "Chinese (Simplified)": "Chino simplificado", "Interface language": "Idioma de la interfaz",
        "General": "General", "About": "Acerca de", "Backup Center": "Centro de copias",
        "Create Backup": "Crear copia", "Restore All": "Restaurar todo",
        "Export Profile": "Exportar perfil", "Import Profile": "Importar perfil",
        "Saved Profiles": "Perfiles guardados", "Restore Options": "Opciones de restauración",
        "Panic Restore restores backups, original icons, passcode artwork and removes installed wallpapers, then resprings.": "La restauración de emergencia recupera copias, iconos originales y el teclado del código, elimina fondos instalados y reinicia SpringBoard.",
        "Are you sure you want to run Panic Restore?": "¿Seguro que quieres ejecutar la restauración de emergencia?",
    ]

    static func string(_ value: String) -> String {
        switch languageCode {
        case "zh-Hans": return zhHans[value] ?? value
        case "es": return spanish[value] ?? value
        default: return value
        }
    }
}

// MARK: - Tool registry (search + favourites)

enum PlugTool: String, CaseIterable, Identifiable {
    case liquidGlass, iconThemer, passcodeTheme, liveWallpapers, welcomeWidget, statusBar
    case mobileGestalt, springboard, extras, customKeys, certificateLists
    case themePacks, homePreview, preflight, backupCenter, settings
    case sideload, multi, animationsFonts, dylibs
    case badges, callTones, carPlay, restrictions, cleaner, resolution, videoWallpapers, systemActions
    case terminus
    case remotecall

    var id: String { rawValue }

    var title: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .iconThemer: return "Icon Themer"
        case .passcodeTheme: return "Passcode Theme"
        case .liveWallpapers: return "Live Wallpapers"
        case .welcomeWidget: return "Welcome Widget"
        case .statusBar: return "Status Bar"
        case .mobileGestalt: return "MobileGestalt"
        case .springboard: return "SpringBoard"
        case .extras: return "System Extras"
        case .customKeys: return "Custom Keys"
        case .certificateLists: return "Certificate Blacklists"
        case .themePacks: return "Theme Packs"
        case .homePreview: return "Home Preview"
        case .preflight: return "Pre-flight Check"
        case .backupCenter: return "Backup & Restore"
        case .settings: return "Settings"
        case .sideload: return "Sideload"
        case .multi: return "Multi"
        case .animationsFonts: return "Animations & Fonts"
        case .dylibs: return "Dylib Tweaks"
        case .badges: return "App Badges"
        case .systemActions: return "System Actions"
        case .videoWallpapers: return "Video Wallpapers"
        case .resolution: return "Change Resolution"
        case .cleaner: return "Cleaner"
        case .restrictions: return "Restrictions"
        case .carPlay: return "CarPlay Wallpaper"
        case .callTones: return "Call Recording Tones"
        case .terminus: return "Terminus KRW"
        case .remotecall: return "RemoteCall & Tweaks"
        }
    }

    var subtitle: String {
        switch self {
        case .liquidGlass: return "Solarium preference keys"
        case .iconThemer: return "WebClips · .aicon · crop"
        case .passcodeTheme: return ".passthm keypad themes"
        case .liveWallpapers: return "PosterBoard · .tendies"
        case .welcomeWidget: return "Wallpaper photo + welcome text widget"
        case .statusBar: return "Clock, battery, RSSI, Control Center"
        case .mobileGestalt: return "CacheExtra presets"
        case .springboard: return "Recipes & preferences"
        case .extras: return "Lock screen, power, Safari, Camera, more"
        case .customKeys: return "Any key · any domain"
        case .certificateLists: return "MobileIdentityData presets"
        case .themePacks: return ".plugtheme bundles · share & import"
        case .homePreview: return "Mock Home Screen with icons + widget"
        case .preflight: return "Checks, diagnostics export"
        case .backupCenter: return "Profiles, backups, restore options"
        case .settings: return "Respring, language, safety"
        case .sideload: return "Sign & install IPAs · Apple ID or certificate"
        case .multi: return "LiveContainer-style app slots · up to 10 apps"
        case .animationsFonts: return "System animation speed · custom font replacement"
        case .dylibs: return "Bundled UI hook dylibs · Plug + signed IPAs"
        case .badges: return "Set number or text badges · clear all"
        case .systemActions: return "Screen Time, Watch pairing, OTA block"
        case .videoWallpapers: return "Video → PosterBoard live wallpaper"
        case .resolution: return "Display canvas width/height presets"
        case .cleaner: return "App caches, groups, extensions & logs"
        case .restrictions: return "UserSettings & supervision switches"
        case .carPlay: return "Replace Dark/Light .cpbitmap cache"
        case .callTones: return "Silence disclosure tones · backup/restore"
        case .terminus: return "ANE kernel R/W · automatic KPF profile"
        case .remotecall: return "SpringBoard RemoteCall · live tweaks"
        }
    }

    var icon: String {
        switch self {
        case .liquidGlass: return "sparkles"
        case .iconThemer: return "app.badge.fill"
        case .passcodeTheme: return "lock.rotation"
        case .liveWallpapers: return "photo.on.rectangle.angled"
        case .welcomeWidget: return "rectangle.3.group.fill"
        case .statusBar: return "battery.75percent"
        case .mobileGestalt: return "slider.horizontal.3"
        case .springboard: return "square.grid.2x2.fill"
        case .extras: return "slider.horizontal.3"
        case .customKeys: return "keyboard"
        case .certificateLists: return "checkmark.seal.fill"
        case .themePacks: return "shippingbox.fill"
        case .homePreview: return "iphone"
        case .preflight: return "checklist"
        case .backupCenter: return "externaldrive.fill.badge.timemachine"
        case .settings: return "gearshape.fill"
        case .sideload: return "arrow.down.app.fill"
        case .multi: return "square.stack.3d.up.fill"
        case .animationsFonts: return "textformat.size"
        case .dylibs: return "puzzlepiece.extension.fill"
        case .terminus: return "memorychip.fill"
        case .remotecall: return "wand.and.stars"
        case .badges: return "app.badge.fill"
        case .systemActions: return "wrench.and.screwdriver.fill"
        case .videoWallpapers: return "film.fill"
        case .resolution: return "rectangle.ratio.3.to.4"
        case .cleaner: return "trash.fill"
        case .restrictions: return "hand.raised.fill"
        case .carPlay: return "car.fill"
        case .callTones: return "speaker.slash.fill"
        }
    }

    var tint: Color {
        switch self {
        case .liquidGlass: return Plug.blue
        case .iconThemer: return Plug.accent
        case .passcodeTheme: return Plug.purple
        case .liveWallpapers: return Plug.orange
        case .welcomeWidget: return Plug.green
        case .statusBar: return Plug.cyan
        case .mobileGestalt: return Plug.purple
        case .springboard: return Plug.accent
        case .extras: return Plug.purple
        case .customKeys: return Plug.cyan
        case .certificateLists: return Plug.orange
        case .themePacks: return Plug.purple
        case .homePreview: return Plug.blue
        case .preflight: return Plug.green
        case .backupCenter: return Plug.green
        case .settings: return .gray
        case .sideload: return Plug.green
        case .multi: return Plug.purple
        case .animationsFonts: return Plug.cyan
        case .dylibs: return Plug.purple
        case .terminus: return Plug.accent
        case .remotecall: return Plug.orange
        case .badges: return Plug.red
        case .systemActions: return .gray
        case .videoWallpapers: return Color(hex: 0xFF375F)
        case .resolution: return Plug.purple
        case .cleaner: return Plug.green
        case .restrictions: return Plug.orange
        case .carPlay: return Plug.cyan
        case .callTones: return Plug.blue
        }
    }

    var keywords: String {
        "\(title) \(subtitle) \(rawValue)".lowercased()
    }

    @ViewBuilder
    func destination() -> some View {
        switch self {
        case .liquidGlass: LiquidGlassView()
        case .iconThemer: IconThemeTool()
        case .passcodeTheme: PasscodeThemeView()
        case .liveWallpapers: LiveWallpaperView()
        case .welcomeWidget: WelcomeWidgetView()
        case .statusBar: StatusBarView()
        case .mobileGestalt: GestaltView()
        case .springboard: SpringboardToolsView()
        case .extras: ExtrasView()
        case .customKeys: CustomKeysView()
        case .certificateLists: BlacklistView()
        case .themePacks: ThemePackView()
        case .homePreview: HomeScreenPreviewView()
        case .preflight: PreflightView()
        case .backupCenter: BackupCenterView()
        case .settings: PlugSettingsView()
        case .sideload: SideloadView()
        case .multi: MultiView()
        case .animationsFonts: AnimationsFontsView()
        case .dylibs: DylibTweaksView()
        case .terminus: TerminusKRWView()
        case .remotecall: RemoteCallView()
        case .badges: BadgeToolView()
        case .systemActions: SystemActionsView()
        case .videoWallpapers: VideoWallpaperView()
        case .resolution: ResolutionView()
        case .cleaner: CleanerView()
        case .restrictions: RestrictionsView()
        case .carPlay: CarPlayWallpaperView()
        case .callTones: CallTonesView()
        }
    }
}

// MARK: - Settings view

struct PlugSettingsView: View {
    @EnvironmentObject private var model: PlugModel
    @AppStorage("autoRespring") private var autoRespring = true
    @AppStorage("promptBeforeRespring") private var promptBeforeRespring = true
    @AppStorage(PlugLocalization.languageKey) private var language = "system"
    @AppStorage("plug.appearance") private var appearance = "dark"
    @AppStorage("plug.accent") private var accentID = "blue"
    @AppStorage("plug.haptics") private var haptics = true
    @AppStorage("showHomeSupport") private var showHomeSupport = true
    @AppStorage("showHomeActivity") private var showHomeActivity = true
    @AppStorage("plug.requireAuth") private var requireAuth = false
    @AppStorage("plug.onboarded") private var onboarded = true
    @State private var safeModeArmed = false
    @State private var confirmPanic = false
    @State private var confirmUnapply = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Dark").tag("dark")
                    Text("Light").tag("light")
                }
                HStack(spacing: 12) {
                    Text("Accent")
                    Spacer()
                    ForEach(Plug.accentOptions, id: \.id) { option in
                        Button {
                            accentID = option.id
                        } label: {
                            Circle()
                                .fill(Color(hex: option.hex))
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle().stroke(Color.white, lineWidth: accentID == option.id ? 2.5 : 0)
                                )
                                .overlay(
                                    Circle().stroke(Color.primary.opacity(0.15), lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.name)
                    }
                }
                Toggle("Haptic feedback", isOn: $haptics)
            } header: {
                Text("Appearance")
            }

            Section {
                Toggle("Show iOS Support matrix on Home", isOn: $showHomeSupport)
                Toggle("Show Activity on Home", isOn: $showHomeActivity)
                Button("Show Welcome Tutorial Again") {
                    onboarded = false
                }
            } header: {
                Text("Home Layout")
            }

            Section {
                Toggle("Require Face ID / Passcode", isOn: $requireAuth)
                Button {
                    UserDefaults.standard.set(true, forKey: "plug.safeModeNextLaunch")
                    safeModeArmed = true
                } label: {
                    Label(safeModeArmed ? "Safe Mode armed for next launch" : "Arm Safe Mode for Next Launch", systemImage: "shield.lefthalf.filled")
                }
                .disabled(safeModeArmed)
            } header: {
                Text("Privacy & Safe Mode")
            } footer: {
                Text("App Lock protects Plug with Face ID or the device passcode. Safe Mode runs the full Panic Restore when Plug next launches.")
            }

            Section {
                Toggle(L("Auto respring after applying"), isOn: $autoRespring)
                Toggle(L("Ask before respringing"), isOn: $promptBeforeRespring)
            } header: {
                Text(L("General"))
            } footer: {
                Text(L("Automatic respring uses the same prompt for every write action. Turn off auto respring to apply changes without asking; respring manually from the Home screen or Tweak tab."))
            }

            Section {
                Picker(L("Interface language"), selection: $language) {
                    Text(L("System")).tag("system")
                    Text("English").tag("en")
                    Text("简体中文").tag("zh-Hans")
                    Text("Español").tag("es")
                }
            } header: {
                Text(L("Language"))
            } footer: {
                Text("Translations apply to main navigation and newly opened screens. Some technical log text stays in English.")
            }

            Section {
                Button {
                    model.showEscapeSheet = true
                } label: {
                    LabeledIcon(icon: "lock.open.fill", title: L("Escape Chain"), tint: Plug.orange)
                }
                .buttonStyle(.plain)
                NavigationLink {
                    PreflightView()
                } label: {
                    LabeledIcon(icon: "checklist", title: "Pre-flight Check", tint: Plug.green)
                }
                NavigationLink {
                    BackupCenterView()
                } label: {
                    LabeledIcon(icon: "externaldrive.fill.badge.timemachine", title: L("Backup & Restore"), tint: Plug.green)
                }
            } header: {
                Text(L("Safety"))
            }

            Section {
                Button(role: .destructive) {
                    confirmUnapply = true
                } label: {
                    LabeledIcon(icon: "trash.fill", title: "Unapply All Tweaks", tint: Plug.red)
                }
                .buttonStyle(.plain)
                .disabled(model.busy || model.panicBusy)

                Button(role: .destructive) {
                    confirmPanic = true
                } label: {
                    LabeledIcon(icon: "exclamationmark.triangle.fill", title: L("Panic Restore"), tint: Plug.red)
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
            } header: {
                Text("Unapply & Panic Restore")
            } footer: {
                Text("Unapply All Tweaks restores every system backup, removes icons, keypad artwork, wallpapers and status bar overrides, restores original fonts, clears tweak toggles and resprings. Panic Restore restores backups, original icons, passcode artwork and removes installed wallpapers, then resprings.")
            }

            Section(L("About")) {
                LabeledContent("Plug", value: version)
                LabeledContent("iOS", value: IOSRuntime.version.displayVersionWithBuild)
                LabeledContent("Device", value: IOSRuntime.version.deviceModel.isEmpty ? "iPhone" : IOSRuntime.version.deviceModel)
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle(L("Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            safeModeArmed = UserDefaults.standard.bool(forKey: "plug.safeModeNextLaunch")
        }
        .confirmationDialog("Delete and unapply all tweaks from the device?", isPresented: $confirmUnapply, titleVisibility: .visible) {
            Button("Unapply All Tweaks", role: .destructive) { model.unapplyAllTweaks() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Restores every backup Plug made, removes custom icons, keypad artwork, wallpapers and status bar overrides, restores original fonts, clears tweak toggles and resprings. Imported IPAs, credentials and backups stay saved.")
        }
        .confirmationDialog(L("Are you sure you want to run Panic Restore?"), isPresented: $confirmPanic, titleVisibility: .visible) {
            Button(L("Panic Restore"), role: .destructive) { model.performPanicRestore() }
            Button(L("Cancel"), role: .cancel) {}
        }
    }
}

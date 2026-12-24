import WidgetKit
import SwiftUI
import UIKit
import AppIntents

private let appGroupID = "group.com.c0br4.plug"
private let wallpaperDir = "Library/Caches/WelcomeWidget"

struct WelcomeProfile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var names: [String]
    var showWelcome: Bool
    var style: String
    var scale: Double
    var offsetX: Double
    var offsetY: Double
    var imageFile: String
}

private func loadProfiles() -> [WelcomeProfile] {
    guard let data = UserDefaults(suiteName: appGroupID)?.data(forKey: "welcomeWidgetProfiles"),
          let list = try? JSONDecoder().decode([WelcomeProfile].self, from: data) else { return [] }
    return list
}

private func activeProfileID() -> String? {
    UserDefaults(suiteName: appGroupID)?.string(forKey: "welcomeWidgetActiveProfile")
}

private func profileImage(_ file: String) -> UIImage? {
    guard !file.isEmpty,
          let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return nil }
    return UIImage(contentsOfFile: container.appendingPathComponent(wallpaperDir).appendingPathComponent(file).path)
}

// MARK: - Welcome configuration entity

struct WelcomeProfileEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Welcome Profile"
    static var defaultQuery = WelcomeProfileQuery()

    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct WelcomeProfileQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WelcomeProfileEntity] {
        let profiles = loadProfiles()
        return identifiers.compactMap { id in
            guard let p = profiles.first(where: { $0.id == id }) else { return nil }
            return WelcomeProfileEntity(id: p.id, name: p.name)
        }
    }

    func suggestedEntities() async throws -> [WelcomeProfileEntity] {
        loadProfiles().map { WelcomeProfileEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> WelcomeProfileEntity? {
        let profiles = loadProfiles()
        let active = activeProfileID()
        if let p = profiles.first(where: { $0.id == active }) ?? profiles.first {
            return WelcomeProfileEntity(id: p.id, name: p.name)
        }
        return nil
    }
}

struct WelcomeWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Welcome Widget"
    static var description = IntentDescription("Choose which Welcome profile this widget shows.")

    @Parameter(title: "Profile")
    var profile: WelcomeProfileEntity?
}

// MARK: - Welcome timeline

private struct WelcomeEntry: TimelineEntry {
    let date: Date
    let name: String
    let showWelcome: Bool
    let style: String
    let image: UIImage?
    let scale: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat
}

private struct WelcomeProvider: AppIntentTimelineProvider {
    private func chosenProfile(_ configuration: WelcomeWidgetIntent) -> WelcomeProfile? {
        let profiles = loadProfiles()
        if let id = configuration.profile?.id, let p = profiles.first(where: { $0.id == id }) {
            return p
        }
        if let active = activeProfileID(), let p = profiles.first(where: { $0.id == active }) {
            return p
        }
        return profiles.first
    }

    private func legacyEntry() -> WelcomeEntry {
        let d = UserDefaults(suiteName: appGroupID)
        let names = (d?.string(forKey: "welcomeWidgetNames") ?? d?.string(forKey: "welcomeWidgetName") ?? "")
            .components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var image: UIImage?
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            image = UIImage(contentsOfFile: container.appendingPathComponent(wallpaperDir).appendingPathComponent("wallpaper.jpg").path)
        }
        return WelcomeEntry(date: Date(), name: names.first ?? "Friend",
                            showWelcome: d?.object(forKey: "welcomeWidgetShowWelcome") as? Bool ?? true,
                            style: d?.string(forKey: "welcomeWidgetStyle") ?? "glass",
                            image: image, scale: 1, offsetX: 0, offsetY: 0)
    }

    func placeholder(in context: Context) -> WelcomeEntry {
        WelcomeEntry(date: Date(), name: "Alex", showWelcome: true, style: "glass",
                     image: nil, scale: 1, offsetX: 0, offsetY: 0)
    }

    func snapshot(for configuration: WelcomeWidgetIntent, in context: Context) async -> WelcomeEntry {
        entry(for: configuration, date: Date(), nameIndex: 0)
    }

    func timeline(for configuration: WelcomeWidgetIntent, in context: Context) async -> Timeline<WelcomeEntry> {
        let p = chosenProfile(configuration)
        let names = (p?.names.isEmpty == false ? p!.names : ["Friend"])
        let now = Date()
        if names.count == 1 {
            return Timeline(entries: [entry(for: configuration, date: now, nameIndex: 0)], policy: .never)
        }
        let step: TimeInterval = 1800
        let offset = UserDefaults(suiteName: appGroupID)?.integer(forKey: "welcomeWidgetCycleOffset") ?? 0
        let entries = names.enumerated().map { idx, _ in
            entry(for: configuration, date: now.addingTimeInterval(Double(idx) * step), nameIndex: idx + offset)
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(Double(names.count) * step)))
    }

    private func entry(for configuration: WelcomeWidgetIntent, date: Date, nameIndex: Int) -> WelcomeEntry {
        guard let p = chosenProfile(configuration) else { return legacyEntry() }
        let names = p.names.isEmpty ? ["Friend"] : p.names
        let name = names[nameIndex % names.count]
        return WelcomeEntry(date: date, name: name, showWelcome: p.showWelcome, style: p.style,
                            image: profileImage(p.imageFile), scale: max(1, CGFloat(p.scale)),
                            offsetX: CGFloat(p.offsetX), offsetY: CGFloat(p.offsetY))
    }
}

private struct WelcomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WelcomeEntry

    private var isLarge: Bool { family == .systemLarge }
    private var isMedium: Bool { family == .systemMedium }
    private var isAccessory: Bool {
        family == .accessoryRectangular || family == .accessoryInline || family == .accessoryCircular
    }

    private var nameSize: CGFloat {
        if isAccessory { return 16 }
        if isLarge { return 46 }
        if isMedium { return 32 }
        return 24
    }

    private var welcomeSize: CGFloat {
        if isAccessory { return 11 }
        if isLarge { return 20 }
        if isMedium { return 16 }
        return 13
    }

    private var pad: CGFloat {
        if isAccessory { return 8 }
        if isLarge { return 22 }
        if isMedium { return 18 }
        return 14
    }

    var body: some View {
        Group {
            if family == .accessoryInline {
                Text("\(entry.showWelcome ? "Welcome back, " : "")\(entry.name)")
                    .lineLimit(1)
            } else {
                ZStack(alignment: .leading) {
                    if !isAccessory, let image = entry.image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .scaleEffect(entry.scale)
                            .offset(x: entry.offsetX, y: entry.offsetY)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    } else {
                        LinearGradient(colors: [Color(hex: 0x0A84FF), Color(hex: 0x5E5CE6), Color(hex: 0x0B1220)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }

                    switch entry.style {
                    case "minimal":
                        LinearGradient(colors: [Color.clear, Color.black.opacity(isAccessory ? 0.2 : 0.65)], startPoint: .center, endPoint: .bottom)
                    case "neon":
                        LinearGradient(colors: [Color.black.opacity(0.68), Color(hex: 0x12052A).opacity(0.45)],
                                       startPoint: .top, endPoint: .bottom)
                    default:
                        LinearGradient(colors: [Color.black.opacity(isAccessory ? 0.1 : 0.55), Color.black.opacity(0.05), Color.black.opacity(isAccessory ? 0.2 : 0.45)],
                                       startPoint: .top, endPoint: .bottom)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        if entry.showWelcome {
                            Text("Welcome back,")
                                .font(.system(size: welcomeSize, weight: entry.style == "neon" ? .heavy : .semibold,
                                              design: entry.style == "neon" ? .monospaced : .rounded))
                                .foregroundStyle(entry.style == "neon" ? Color(hex: 0x4DE3FF) : Color.white.opacity(0.88))
                                .lineLimit(1)
                        }
                        Text(entry.name)
                            .font(.system(size: nameSize, weight: entry.style == "minimal" ? .semibold : .bold,
                                          design: entry.style == "neon" ? .monospaced : .rounded))
                            .foregroundStyle(entry.style == "neon"
                                ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x4DE3FF), Color(hex: 0xFF5EDB)], startPoint: .leading, endPoint: .trailing))
                                : AnyShapeStyle(Color.white))
                            .minimumScaleFactor(0.5)
                            .lineLimit(isAccessory ? 2 : 3)
                    }
                    .padding(pad)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: entry.style == "minimal" ? .bottomLeading : .leading)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if family == .systemMedium || family == .systemLarge {
                Button(intent: CycleWelcomeIntent()) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(7)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
        .containerBackground(for: .widget) {
            if family == .accessoryInline || family == .accessoryCircular {
                Color.clear
            } else {
                Color.black
            }
        }
    }
}

// MARK: - Quote widget

private struct QuoteEntry: TimelineEntry {
    let date: Date
    let quote: String
    let author: String
}

private struct QuoteProvider: TimelineProvider {
    private let quotes: [(String, String)] = [
        ("Stay hungry. Stay foolish.", "Steve Jobs"),
        ("Simplicity is the ultimate sophistication.", "Leonardo da Vinci"),
        ("The best way to predict the future is to invent it.", "Alan Kay"),
        ("Design is not just what it looks like. Design is how it works.", "Steve Jobs"),
        ("Make it work, make it right, make it fast.", "Kent Beck"),
        ("Talk is cheap. Show me the code.", "Linus Torvalds"),
        ("The details are not the details. They make the design.", "Charles Eames"),
        ("First, solve the problem. Then, write the code.", "John Johnson")
    ]

    private func entry(at date: Date) -> QuoteEntry {
        let idx = Int(date.timeIntervalSince1970 / 1800) % quotes.count
        let q = quotes[abs(idx) % quotes.count]
        return QuoteEntry(date: date, quote: q.0, author: q.1)
    }

    func placeholder(in context: Context) -> QuoteEntry {
        QuoteEntry(date: Date(), quote: "Stay hungry. Stay foolish.", author: "Steve Jobs")
    }
    func getSnapshot(in context: Context, completion: @escaping (QuoteEntry) -> Void) { completion(entry(at: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuoteEntry>) -> Void) {
        let now = Date()
        let next = now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry(at: now), entry(at: next)], policy: .after(next.addingTimeInterval(1800))))
    }
}

private struct QuoteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuoteEntry

    var body: some View {
        if family == .accessoryInline {
            Text("\(entry.quote) — \(entry.author)").lineLimit(1)
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.quote).font(.system(size: 12, weight: .semibold)).lineLimit(3)
                Text("— \(entry.author)").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(hex: 0x4DE3FF))
                Text(entry.quote)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(5)
                Spacer(minLength: 0)
                Text("— \(entry.author)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private struct QuoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugQuoteWidget", provider: QuoteProvider()) { entry in
            QuoteWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    if familyIsAccessory { Color.clear } else {
                        LinearGradient(colors: [Color(hex: 0x0B1220), Color(hex: 0x1A1040)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
        }
        .configurationDisplayName("Daily Quote")
        .description("A rotating quote that changes every 30 minutes.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
    private var familyIsAccessory: Bool { false }
}

// MARK: - Clock widget

private struct ClockEntry: TimelineEntry { let date: Date }

private struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry { ClockEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) { completion(ClockEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let now = Date()
        let entries = (0..<2).map { ClockEntry(date: now.addingTimeInterval(Double($0) * 60)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(120))))
    }
}

private struct ClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClockEntry

    var body: some View {
        if family == .accessoryInline {
            Text(entry.date, style: .time)
        } else if family == .accessoryCircular {
            VStack(spacing: 0) {
                Text(entry.date, style: .time)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(entry.date, style: .date)
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.date, style: .time)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(entry.date, style: .date)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugClockWidget", provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(hex: 0x0A84FF), Color(hex: 0x5E5CE6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("Plug Clock")
        .description("A clean digital clock and date widget.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline])
    }
}

// MARK: - Battery & Calendar widgets

private struct BatteryEntry: TimelineEntry { let date: Date; let level: Double; let charging: Bool }

private struct BatteryProvider: TimelineProvider {
    func placeholder(in context: Context) -> BatteryEntry { BatteryEntry(date: Date(), level: 0.72, charging: false) }
    func getSnapshot(in context: Context, completion: @escaping (BatteryEntry) -> Void) { completion(current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BatteryEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [current()], policy: .after(now.addingTimeInterval(900))))
    }
    private func current() -> BatteryEntry {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        return BatteryEntry(date: Date(), level: level < 0 ? 0.72 : Double(level), charging: UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full)
    }
}

private struct BatteryWidgetView: View {
    let entry: BatteryEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: entry.charging ? "bolt.fill" : "battery.75percent")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(entry.charging ? Color.green : Color.white)
                Text("Battery").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            Text("\(Int((entry.level * 100).rounded()))%")
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            ProgressView(value: max(0, min(1, entry.level)))
                .tint(entry.level < 0.2 ? .red : (entry.charging ? .green : .white))
            Text(entry.charging ? "Charging" : "On battery")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugBatteryWidget", provider: BatteryProvider()) { entry in
            BatteryWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(hex: 0x0B1220), Color(hex: 0x113A2A)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("Plug Battery")
        .description("Battery level and charging state.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct CalendarEntry: TimelineEntry { let date: Date }

private struct CalendarProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalendarEntry { CalendarEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (CalendarEntry) -> Void) { completion(CalendarEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CalendarEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: [CalendarEntry(date: now), CalendarEntry(date: next)], policy: .after(next)))
    }
}

private struct CalendarWidgetView: View {
    let entry: CalendarEntry
    private let cal = Calendar.current
    private var monthTitle: String {
        let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f.string(from: entry.date)
    }
    private var days: [Int?] {
        let range = cal.range(of: .day, in: .month, for: entry.date) ?? 1..<2
        let first = cal.date(from: cal.dateComponents([.year, .month], from: entry.date)) ?? entry.date
        let weekday = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        return Array(repeating: nil, count: weekday) + range.map { Optional($0) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(monthTitle)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
            let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let isToday = cal.component(.day, from: entry.date) == day
                        Text("\(day)")
                            .font(.system(size: 9, weight: isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color.black : Color.white.opacity(0.8))
                            .frame(maxWidth: .infinity, minHeight: 14)
                            .background(isToday ? Color.white : Color.clear, in: Circle())
                    } else {
                        Text(" ").font(.system(size: 9)).frame(maxWidth: .infinity, minHeight: 14)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugCalendarWidget", provider: CalendarProvider()) { entry in
            CalendarWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(hex: 0x1E1B4B), Color(hex: 0x4C1D95)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("Plug Calendar")
        .description("A compact month calendar with today highlighted.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

struct CycleWelcomeIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Welcome Name"
    static var description = IntentDescription("Advance the Welcome widget to the next saved name.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        if let d = UserDefaults(suiteName: appGroupID) {
            let next = d.integer(forKey: "welcomeWidgetCycleOffset") + 1
            d.set(next, forKey: "welcomeWidgetCycleOffset")
            d.synchronize()
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct WelcomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PlugWelcomeWidget", intent: WelcomeWidgetIntent.self,
                               provider: WelcomeProvider()) { entry in
            WelcomeWidgetView(entry: entry)
        }
        .configurationDisplayName("Welcome Back")
        .description("Your wallpaper photo with a personal welcome message.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - Control Center controls (iOS 18+)

struct PanicControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.c0br4.plug.control.panic") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "plug://panic")!)) {
                Label("Panic Restore", systemImage: "exclamationmark.triangle.fill")
            }
        }
        .displayName("Panic Restore")
        .description("Restore Plug backups and original theme files.")
    }
}

struct WelcomeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.c0br4.plug.control.welcome") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "plug://welcome")!)) {
                Label("Welcome Widget", systemImage: "rectangle.3.group.fill")
            }
        }
        .displayName("Welcome Widget")
        .description("Open the Welcome widget editor in Plug.")
    }
}

struct BackupControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.c0br4.plug.control.backup") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "plug://backup")!)) {
                Label("Backups", systemImage: "externaldrive.fill.badge.timemachine")
            }
        }
        .displayName("Backups")
        .description("Open Plug's Backup & Restore Center.")
    }
}

@main
struct PlugWidgets: WidgetBundle {
    var body: some Widget {
        WelcomeWidget()
        QuoteWidget()
        ClockWidget()
        BatteryWidget()
        CalendarWidget()
        PanicControl()
        WelcomeControl()
        BackupControl()
    }
}

import WidgetKit
import SwiftUI
import UIKit

private let appGroupID = "group.com.c0br4.plug"
private let wallpaperRelativePath = "Library/Caches/WelcomeWidget/wallpaper.jpg"

private enum WelcomeStyle: String {
    case glass, minimal, neon
}

private struct WelcomeEntry: TimelineEntry {
    let date: Date
    let name: String
    let showWelcome: Bool
    let style: WelcomeStyle
    let image: UIImage?
    let scale: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat
}

private struct WelcomeProvider: TimelineProvider {
    private func base() -> (names: [String], show: Bool, style: WelcomeStyle, image: UIImage?, scale: CGFloat, ox: CGFloat, oy: CGFloat) {
        let defaults = UserDefaults(suiteName: appGroupID)
        let rawNames = defaults?.string(forKey: "welcomeWidgetNames") ?? defaults?.string(forKey: "welcomeWidgetName") ?? ""
        let names = rawNames.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let show = defaults?.object(forKey: "welcomeWidgetShowWelcome") as? Bool ?? true
        let style = WelcomeStyle(rawValue: defaults?.string(forKey: "welcomeWidgetStyle") ?? "glass") ?? .glass
        let scale = CGFloat(defaults?.double(forKey: "welcomeWidgetScale") ?? 1.0)
        let ox = CGFloat(defaults?.double(forKey: "welcomeWidgetOffsetX") ?? 0.0)
        let oy = CGFloat(defaults?.double(forKey: "welcomeWidgetOffsetY") ?? 0.0)
        var image: UIImage?
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let url = container.appendingPathComponent(wallpaperRelativePath)
            image = UIImage(contentsOfFile: url.path)
        }
        return (names, show, style, image, max(1, scale), ox, oy)
    }

    private func entry(date: Date = Date(), name: String? = nil) -> WelcomeEntry {
        let b = base()
        let chosen = name ?? b.names.first ?? "Friend"
        return WelcomeEntry(date: date, name: chosen, showWelcome: b.show, style: b.style,
                            image: b.image, scale: b.scale, offsetX: b.ox, offsetY: b.oy)
    }

    func placeholder(in context: Context) -> WelcomeEntry {
        WelcomeEntry(date: Date(), name: "Alex", showWelcome: true, style: .glass,
                     image: nil, scale: 1, offsetX: 0, offsetY: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (WelcomeEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WelcomeEntry>) -> Void) {
        let b = base()
        let names = b.names.isEmpty ? ["Friend"] : b.names
        let now = Date()
        if names.count == 1 {
            completion(Timeline(entries: [entry(date: now, name: names[0])], policy: .never))
            return
        }
        let step: TimeInterval = 1800
        let entries = names.enumerated().map { idx, name in
            entry(date: now.addingTimeInterval(Double(idx) * step), name: name)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Double(names.count) * step))))
    }
}

private struct WelcomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WelcomeEntry

    private var isLarge: Bool { family == .systemLarge }
    private var isMedium: Bool { family == .systemMedium }

    private var nameSize: CGFloat {
        if isLarge { return 46 }
        if isMedium { return 32 }
        return 24
    }

    private var welcomeSize: CGFloat {
        if isLarge { return 20 }
        if isMedium { return 16 }
        return 13
    }

    private var pad: CGFloat {
        if isLarge { return 22 }
        if isMedium { return 18 }
        return 14
    }

    var body: some View {
        ZStack(alignment: alignment) {
            if let image = entry.image {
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
            case .glass:
                LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.05), Color.black.opacity(0.45)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: welcomeSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    Text(entry.name)
                        .font(.system(size: nameSize, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                        .lineLimit(3)
                }
                .padding(pad)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            case .minimal:
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 1) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: welcomeSize - 1, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text(entry.name)
                        .font(.system(size: nameSize - 1, weight: .semibold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                        .lineLimit(3)
                }
                .padding(pad)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            case .neon:
                LinearGradient(colors: [Color.black.opacity(0.68), Color(hex: 0x12052A).opacity(0.45)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: welcomeSize, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x4DE3FF))
                    }
                    Text(entry.name)
                        .font(.system(size: nameSize, weight: .heavy, design: .monospaced))
                        .foregroundStyle(
                            LinearGradient(colors: [Color(hex: 0x4DE3FF), Color(hex: 0xFF5EDB)],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                        .minimumScaleFactor(0.5)
                        .lineLimit(3)
                }
                .padding(pad)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) { Color.black }
    }

    private var alignment: Alignment { .leading }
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

    func getSnapshot(in context: Context, completion: @escaping (QuoteEntry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuoteEntry>) -> Void) {
        let now = Date()
        let next = now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry(at: now), entry(at: next)], policy: .after(next.addingTimeInterval(1800))))
    }
}

private struct QuoteWidgetView: View {
    let entry: QuoteEntry

    var body: some View {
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
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(hex: 0x0B1220), Color(hex: 0x1A1040)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

private struct QuoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugQuoteWidget", provider: QuoteProvider()) { entry in
            QuoteWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Quote")
        .description("A rotating quote that changes every 30 minutes.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

// MARK: - Clock widget

private struct ClockEntry: TimelineEntry {
    let date: Date
}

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
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.date, style: .time)
                .font(.system(size: family == .systemSmall ? 34 : 48, weight: .bold, design: .rounded))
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
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(hex: 0x0A84FF), Color(hex: 0x5E5CE6)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

private struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugClockWidget", provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName("Plug Clock")
        .description("A clean digital clock and date widget.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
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

struct WelcomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PlugWelcomeWidget", provider: WelcomeProvider()) { entry in
            WelcomeWidgetView(entry: entry)
        }
        .configurationDisplayName("Welcome Back")
        .description("Your wallpaper photo with a personal welcome message.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct PlugWidgets: WidgetBundle {
    var body: some Widget {
        WelcomeWidget()
        QuoteWidget()
        ClockWidget()
    }
}

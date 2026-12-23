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
}

private struct WelcomeProvider: TimelineProvider {
    private func loadEntry() -> WelcomeEntry {
        let defaults = UserDefaults(suiteName: appGroupID)
        let name = (defaults?.string(forKey: "welcomeWidgetName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let show = defaults?.object(forKey: "welcomeWidgetShowWelcome") as? Bool ?? true
        let style = WelcomeStyle(rawValue: defaults?.string(forKey: "welcomeWidgetStyle") ?? "glass") ?? .glass
        var image: UIImage?
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let url = container.appendingPathComponent(wallpaperRelativePath)
            image = UIImage(contentsOfFile: url.path)
        }
        return WelcomeEntry(date: Date(), name: name, showWelcome: show, style: style, image: image)
    }

    func placeholder(in context: Context) -> WelcomeEntry {
        WelcomeEntry(date: Date(), name: "Alex", showWelcome: true, style: .glass, image: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WelcomeEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WelcomeEntry>) -> Void) {
        let entry = loadEntry()
        completion(Timeline(entries: [entry], policy: .never))
    }
}

private struct WelcomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WelcomeEntry

    private var isMedium: Bool { family == .systemMedium }

    private var nameText: String {
        entry.name.isEmpty ? "Friend" : entry.name
    }

    var body: some View {
        ZStack(alignment: alignment) {
            if let image = entry.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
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
                VStack(alignment: alignmentHorizontal, spacing: 2) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: isMedium ? 16 : 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    Text(nameText)
                        .font(.system(size: isMedium ? 32 : 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.55)
                        .lineLimit(2)
                }
                .padding(isMedium ? 18 : 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                .background(
                    LinearGradient(colors: [Color.white.opacity(0.10), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            case .minimal:
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: alignmentHorizontal, spacing: 1) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: isMedium ? 15 : 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text(nameText)
                        .font(.system(size: isMedium ? 30 : 23, weight: .semibold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.55)
                        .lineLimit(2)
                }
                .padding(isMedium ? 16 : 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            case .neon:
                LinearGradient(colors: [Color.black.opacity(0.68), Color(hex: 0x12052A).opacity(0.45)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: alignmentHorizontal, spacing: 2) {
                    if entry.showWelcome {
                        Text("Welcome back,")
                            .font(.system(size: isMedium ? 16 : 13, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x4DE3FF))
                    }
                    Text(nameText)
                        .font(.system(size: isMedium ? 32 : 24, weight: .heavy, design: .monospaced))
                        .foregroundStyle(
                            LinearGradient(colors: [Color(hex: 0x4DE3FF), Color(hex: 0xFF5EDB)],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                        .minimumScaleFactor(0.5)
                        .lineLimit(2)
                }
                .padding(isMedium ? 18 : 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            }
        }
        .containerBackground(for: .widget) {
            Color.black
        }
    }

    private var alignment: Alignment {
        switch entry.style {
        case .minimal: return .bottomLeading
        default: return .leading
        }
    }

    private var alignmentHorizontal: HorizontalAlignment {
        .leading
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
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

@main
struct PlugWidgets: WidgetBundle {
    var body: some Widget {
        WelcomeWidget()
    }
}

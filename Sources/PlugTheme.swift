import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

/// Native iOS palette. Kept deliberately restrained: system grouped surfaces,
/// system label colors and one blue accent.
enum Plug {
    static let accentOptions: [(id: String, name: String, hex: UInt32)] = [
        ("blue", "Blue", 0x0A84FF), ("purple", "Purple", 0x8B7CFF),
        ("green", "Green", 0x30D158), ("teal", "Teal", 0x32ADE6),
        ("orange", "Orange", 0xFF9500), ("pink", "Pink", 0xFF375F)
    ]

    static func accentColor(named id: String) -> Color {
        let hex = accentOptions.first(where: { $0.id == id })?.hex ?? 0x0A84FF
        return Color(hex: hex)
    }

    static var accent: Color {
        accentColor(named: UserDefaults.standard.string(forKey: "plug.accent") ?? "blue")
    }
    static var accentDeep: Color { accent.opacity(0.85) }
    static let cyan = Color(hex: 0x32ADE6)
    static let grass = Color(hex: 0x34C759)
    static let blue = Color(hex: 0x0A84FF)
    static let red = Color(hex: 0xFF3B30)
    static let orange = Color(hex: 0xFF9500)
    static let purple = Color(hex: 0xAF52DE)
    static let green = Color(hex: 0x30D158)
    static let gold = Color(hex: 0xFFCC00)

    static let ink = Color(uiColor: .systemBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let surfaceHigh = Color(uiColor: .tertiarySystemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let group = Color(uiColor: .systemGroupedBackground)
    static let label = Color(uiColor: .label)
    static let secondaryLabel = Color(uiColor: .secondaryLabel)
    static let border = Color(uiColor: .separator).opacity(0.5)
    static let borderBright = Color(uiColor: .separator).opacity(0.8)
}

struct PlugBackground: View {
    var body: some View {
        Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
    }
}

extension View {
    func plugScreenBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(PlugBackground())
    }
}

struct TintedButton: ButtonStyle {
    var color: Color = Plug.accent
    var fullwidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .padding(.vertical, 11)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullwidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.75 : 1))
            )
    }
}

struct PlugStatusDot: View {
    let on: Bool
    var body: some View {
        Circle()
            .fill(on ? Plug.green : Plug.red)
            .frame(width: 8, height: 8)
    }
}

struct PlugCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Plug.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Plug.border, lineWidth: 0.5)
            )
    }
}

struct PlugSectionHeader: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .textCase(nil)
    }
}

struct PlugChip: View {
    let text: String
    var color: Color = Plug.accent

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
    }
}

struct SupportBadge: View {
    let level: SupportLevel

    private var color: Color {
        switch level {
        case .available: return Plug.green
        case .patched: return Plug.red
        case .unsupported: return Plug.orange
        case .untested: return Plug.blue
        }
    }

    private var title: String {
        switch level {
        case .available: return "Live"
        case .patched: return "Patched"
        case .unsupported: return "Unsupported"
        case .untested: return "Untested"
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
        }
    }
}

struct PlugIconTile: View {
    let icon: String
    var tint: Color = Plug.accent
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct InfoButton: View {
    let title: String
    let message: String
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Plug.secondaryLabel)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .alert(title, isPresented: $showing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message)
        }
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(key.uppercased())
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

struct LabeledIcon: View {
    let icon: String
    let title: String
    var tint: Color = Plug.accent

    var body: some View {
        HStack(spacing: 12) {
            PlugIconTile(icon: icon, tint: tint, size: 30)
            Text(title)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(Plug.label)
        }
    }
}


enum PlugHaptics {
    static func tap() {
        guard UserDefaults.standard.object(forKey: "plug.haptics") as? Bool ?? true else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

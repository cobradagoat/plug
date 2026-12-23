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

enum Plug {
    // "Ultraviolet / Obsidian" palette
    static let accent = Color(hex: 0x8B7CFF)
    static let accentDeep = Color(hex: 0x5B46F5)
    static let cyan = Color(hex: 0x4DE3FF)
    static let grass = Color(hex: 0xC4FF4D)
    static let blue = Color(hex: 0x5BC8FF)
    static let red = Color(hex: 0xFF5D7A)
    static let orange = Color(hex: 0xFFB454)
    static let purple = Color(hex: 0xB49BFF)
    static let green = Color(hex: 0xB8FF5C)
    static let gold = Color(hex: 0xFFD166)

    static let ink = Color(hex: 0x05070C)
    static let surface = Color(hex: 0x0E131E)
    static let surfaceHigh = Color(hex: 0x151C2B)
    static let card = Color(hex: 0x101622)
    static let group = Color(hex: 0x06090F)
    static let label = Color.white
    static let secondaryLabel = Color(hex: 0x9AA6BC)
    static let border = Color.white.opacity(0.09)
    static let borderBright = Color.white.opacity(0.16)

    static let accentGradient = LinearGradient(
        colors: [Color(hex: 0xB49BFF), Color(hex: 0x6D5BFF), Color(hex: 0x36C9FF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let headerGradient = LinearGradient(
        colors: [Color(hex: 0x121A2B), Color(hex: 0x0A0E18)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct PlugBackground: View {
    var body: some View {
        ZStack {
            Plug.ink
            RadialGradient(colors: [Plug.accent.opacity(0.20), .clear],
                           center: .topLeading, startRadius: 8, endRadius: 430)
            RadialGradient(colors: [Plug.cyan.opacity(0.11), .clear],
                           center: .bottomTrailing, startRadius: 10, endRadius: 460)
            LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.35)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Applies the obsidian background to a grouped List/ScrollView screen.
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
            .padding(.vertical, 12)
            .padding(.horizontal, 15)
            .frame(maxWidth: fullwidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [color, color.opacity(0.72)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.16), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PlugStatusDot: View {
    let on: Bool
    var body: some View {
        Circle()
            .fill(on ? Plug.green : Plug.red)
            .frame(width: 8, height: 8)
            .overlay(Circle().stroke((on ? Plug.green : Plug.red).opacity(0.30), lineWidth: 3))
    }
}

struct PlugCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x131A29), Color(hex: 0x0C111B)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(LinearGradient(colors: [Color.white.opacity(0.15), Color.white.opacity(0.04)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 14, x: 0, y: 8)
    }
}

struct PlugSectionHeader: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .tracking(1.6)
                .foregroundStyle(Plug.secondaryLabel)
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Plug.accent.opacity(0.9))
            }
        }
    }
}

struct PlugChip: View {
    let text: String
    var color: Color = Plug.accent

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .heavy, design: .monospaced))
            .tracking(0.7)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.13), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.28), lineWidth: 1))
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

    var body: some View {
        Text(level.label)
            .font(.system(size: 9, weight: .heavy, design: .monospaced))
            .tracking(0.5)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.30), lineWidth: 1))
    }
}

struct PlugIconTile: View {
    let icon: String
    var tint: Color = Plug.accent
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.40, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                    .fill(tint.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                    .stroke(tint.opacity(0.26), lineWidth: 1)
            )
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
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Plug.border, lineWidth: 1))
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
            PlugIconTile(icon: icon, tint: tint, size: 32)
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Plug.label)
        }
    }
}

// MARK: - Floating tab bar

struct PlugTabBar: View {
    @Binding var selection: Int
    @Namespace private var pill

    private let items: [(icon: String, label: String)] = [
        ("square.grid.2x2.fill", "Home"),
        ("wrench.and.screwdriver.fill", "Tweak"),
        ("sparkles", "Presets"),
        ("antenna.radiowaves.left.and.right", "AirLift")
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                let selected = selection == index
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = index
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.label)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.4)
                    }
                    .foregroundStyle(selected ? Color.white : Plug.secondaryLabel)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Plug.accentGradient)
                                .matchedGeometryEffect(id: "tab-pill", in: pill)
                                .shadow(color: Plug.accent.opacity(0.40), radius: 10, x: 0, y: 4)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.label)
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(hex: 0x0A0E17).opacity(0.72))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.13), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 8)
        )
        .padding(.horizontal, 16)
    }
}

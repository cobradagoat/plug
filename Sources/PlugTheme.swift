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
    static let accent = Color(hex: 0x3B82F6)
    static let accentDeep = Color(hex: 0x2563EB)
    static let cyan = Color(hex: 0x22D3EE)
    static let grass = Color(hex: 0x34D399)
    static let blue = Color(hex: 0x38BDF8)
    static let red = Color(hex: 0xFF5D5D)
    static let orange = Color(hex: 0xFFB454)
    static let purple = Color(hex: 0x818CF8)
    static let green = Color(hex: 0x34D399)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let group = Color(uiColor: .systemGroupedBackground)
    static let label = Color(uiColor: .label)
    static let secondaryLabel = Color(uiColor: .secondaryLabel)
    static let border = Color.white.opacity(0.08)
    static let headerGradient = LinearGradient(
        colors: [Color(hex: 0x0B1220), Color(hex: 0x121B2C)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct TintedButton: ButtonStyle {
    var color: Color = Plug.accent
    var fullwidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullwidth ? .infinity : nil)
            .background(color.opacity(configuration.isPressed ? 0.72 : 1.0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct PlugStatusDot: View {
    let on: Bool
    var body: some View {
        Circle()
            .fill(on ? Plug.green : Plug.red)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke((on ? Plug.green : Plug.red).opacity(0.32), lineWidth: 3))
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
            .background(Plug.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Plug.border, lineWidth: 1))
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
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Plug.secondaryLabel)
                .frame(width: 42, height: 42)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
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
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Plug.label)
        }
    }
}

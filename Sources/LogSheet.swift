import SwiftUI

struct LogSheet: View {
    @EnvironmentObject private var model: PlugModel
    @Environment(\.dismiss) private var dismiss

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if model.log.isEmpty {
                    Spacer()
                    Text("The lamp is lit. No entries yet.")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 6) {
                                ForEach(model.log) { line in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(Self.formatter.string(from: line.time))
                                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                                            .foregroundColor(.secondary)
                                        Text(line.text)
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundColor(color(for: line.text))
                                            .textSelection(.enabled)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 0)
                                    }
                                    .id(line.id)
                                }
                            }
                            .padding(14)
                        }
                        .onChange(of: model.log.count) { _, _ in
                            if let last = model.log.last {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    proxy.scrollTo(last.id, anchor: .bottom)
                                }
                            }
                        }
                    }
                }
            }
            .background(Plug.group.ignoresSafeArea())
            .navigationTitle("MDC Log")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Clear") {
                        model.clearLog()
                    }
                    .foregroundColor(Plug.red)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(Plug.accent)
                }
            }
        }
        
    }

    private func color(for text: String) -> Color {
        let lower = text.lowercased()
        if lower.contains("fail") || lower.contains("error") || lower.contains("offline") {
            return Plug.red
        }
        if lower.contains("ok") || lower.contains("active") || lower.contains("requested") || lower.contains("on") {
            return Plug.green
        }
        return Plug.label
    }
}

import SwiftUI
import UIKit

struct HomeScreenPreviewView: View {
    @State private var records: [ThemedIconRecord] = []
    @State private var icons: [UUID: UIImage] = [:]
    @State private var wallpaper: UIImage?
    @State private var welcome = WelcomeWidgetStore.load()
    @State private var refreshTick = 0

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 4)

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ZStack {
                    if let wallpaper {
                        Image(uiImage: wallpaper).resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: [Plug.blue, Plug.purple, Plug.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    VStack(spacing: 16) {
                        welcomeWidget
                        if records.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "app.badge").font(.system(size: 32)).foregroundStyle(.white.opacity(0.7))
                                Text("No themed icons yet")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Apply an icon theme to preview your Home Screen here.")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .multilineTextAlignment(.center)
                            }
                            .padding(24)
                        } else {
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach(records.prefix(16)) { record in
                                    VStack(spacing: 4) {
                                        Group {
                                            if let img = icons[record.id] {
                                                Image(uiImage: img).resizable().scaledToFill()
                                            } else {
                                                RoundedRectangle(cornerRadius: 15).fill(Color.white.opacity(0.16))
                                                    .overlay(Image(systemName: "app").foregroundStyle(.white.opacity(0.7)))
                                            }
                                        }
                                        .frame(width: 54, height: 54)
                                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                                        Text(record.title)
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                            .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 150, height: 68)
                            .overlay(
                                HStack(spacing: 14) {
                                    ForEach(records.prefix(4)) { record in
                                        if let img = icons[record.id] {
                                            Image(uiImage: img).resizable().scaledToFill()
                                                .frame(width: 40, height: 40)
                                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                    }
                                }
                            )
                    }
                    .padding(16)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 600)
                .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 2))
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)

                Text("Preview uses your installed icons, Welcome widget config and saved wallpaper photo. Nothing is applied or written.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            .padding(16)
        }
        .background(PlugBackground())
        .navigationTitle("Home Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    reload()
                } label: { Image(systemName: "arrow.clockwise") }
            }
        }
        .onAppear(perform: reload)
    }

    private var welcomeWidget: some View {
        let first = welcome.names.first ?? "Friend"
        return ZStack(alignment: .leading) {
            if let wallpaper {
                Image(uiImage: wallpaper).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Plug.blue, Plug.purple], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [Color.black.opacity(0.5), Color.black.opacity(0.08), Color.black.opacity(0.4)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                if welcome.showWelcome {
                    Text("Welcome back,")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                }
                Text(first)
                    .font(.system(size: 20, weight: .bold, design: welcome.style == "neon" ? .monospaced : .rounded))
                    .foregroundStyle(welcome.style == "neon" ? Color.cyan : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(12)
        }
        .frame(height: 130)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
    }

    private func reload() {
        records = (try? IconThemeStore.shared.readRecords()) ?? []
        var map: [UUID: UIImage] = [:]
        for record in records {
            if let data = IconThemeStore.shared.thumbnailData(for: record), let img = UIImage(data: data) {
                map[record.id] = img
            }
        }
        icons = map
        welcome = WelcomeWidgetStore.load()
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WelcomeWidgetStore.appGroup)
        if let url = group?.appendingPathComponent("Library/Caches/WelcomeWidget/wallpaper.jpg") {
            wallpaper = UIImage(contentsOfFile: url.path)
        }
    }
}

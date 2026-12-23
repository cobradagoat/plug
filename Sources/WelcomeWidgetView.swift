import SwiftUI
import PhotosUI
import UIKit
import WidgetKit

struct WelcomeWidgetView: View {
    @State private var name = ""
    @State private var showWelcome = true
    @State private var style = "glass"
    @State private var previewImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var message = ""
    @State private var loadingImage = false
    @State private var mediumPreview = true

    private let appGroupIDCorrect = "group.com.c0br4.plug"
    private let styles: [(id: String, title: String)] = [
        ("glass", "Glass"), ("minimal", "Minimal"), ("neon", "Neon")
    ]

    private var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIDCorrect)
    }

    private var wallpaperURL: URL? {
        containerURL?.appendingPathComponent("Library/Caches/WelcomeWidget/wallpaper.jpg")
    }

    var body: some View {
        List {
            Section {
                preview
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
                Picker("Widget Size", selection: $mediumPreview) {
                    Text("Small").tag(false)
                    Text("Medium").tag(true)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Preview")
            } footer: {
                Text("This is exactly how the WidgetKit widget renders on your Home Screen. No SpringBoard injection is used.")
            }

            Section {
                TextField("Name shown on widget", text: $name)
                    .textInputAutocapitalization(.words)
                Toggle("Show \"Welcome back,\" line", isOn: $showWelcome)
                Picker("Style", selection: $style) {
                    ForEach(styles, id: \.id) { item in
                        Text(item.title).tag(item.id)
                    }
                }
            } header: {
                Text("Message")
            }

            Section {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    Label(previewImage == nil ? "Choose Wallpaper Photo" : "Change Wallpaper Photo", systemImage: "photo.on.rectangle.angled")
                }
                if loadingImage {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Loading photo…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if previewImage != nil {
                    Button("Remove Photo", role: .destructive) {
                        previewImage = nil
                        pickerItem = nil
                    }
                }
            } header: {
                Text("Wallpaper")
            } footer: {
                Text("Pick a photo or screenshot of your wallpaper from Photos. It stays on-device and is only shared with the Plug widget through the app group container.")
            }

            Section {
                Button {
                    saveWidget()
                } label: {
                    Label("Save & Refresh Widget", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || previewImage == nil)

                if !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Apply")
            } footer: {
                Text("After saving: long-press the Home Screen → tap + → search \"Plug\" → add the Welcome Back widget. Resize between Small and Medium freely.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Welcome Widget")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadSaved()
            loadImage()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            loadingImage = true
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        previewImage = image
                        loadingImage = false
                    }
                } else {
                    await MainActor.run {
                        loadingImage = false
                        message = "Could not load that photo."
                    }
                }
            }
        }
    }

    private var preview: some View {
        ZStack(alignment: .leading) {
            if let image = previewImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [Plug.blue, Plug.purple, Plug.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            switch style {
            case "minimal":
                LinearGradient(colors: [.clear, Color.black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
            case "neon":
                LinearGradient(colors: [Color.black.opacity(0.68), Color(hex: 0x12052A).opacity(0.45)], startPoint: .top, endPoint: .bottom)
            default:
                LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.05), Color.black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
            }
            VStack(alignment: .leading, spacing: 2) {
                if showWelcome {
                    Text("Welcome back,")
                        .font(.system(size: 13, weight: style == "neon" ? .heavy : .semibold, design: style == "neon" ? .monospaced : .rounded))
                        .foregroundStyle(style == "neon" ? Color(hex: 0x4DE3FF) : Color.white.opacity(0.88))
                }
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Friend" : name)
                    .font(.system(size: 24, weight: style == "minimal" ? .semibold : .bold, design: style == "neon" ? .monospaced : .rounded))
                    .foregroundStyle(style == "neon" ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x4DE3FF), Color(hex: 0xFF5EDB)], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.white))
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(CGFloat(mediumPreview ? 2 : 1), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
    }

    private func loadSaved() {
        let defaults = UserDefaults(suiteName: appGroupIDCorrect)
        if let savedName = defaults?.string(forKey: "welcomeWidgetName") { name = savedName }
        if let savedShow = defaults?.object(forKey: "welcomeWidgetShowWelcome") as? Bool { showWelcome = savedShow }
        if let savedStyle = defaults?.string(forKey: "welcomeWidgetStyle") { style = savedStyle }
    }

    private func loadImage() {
        guard let url = wallpaperURL, let image = UIImage(contentsOfFile: url.path) else { return }
        previewImage = image
    }

    private func saveWidget() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, let image = previewImage else {
            message = "Enter a name and choose a wallpaper photo first."
            return
        }
        guard let container = containerURL, let dest = wallpaperURL else {
            message = "App Group container is unavailable. Keep the group.com.c0br4.plug entitlement when signing this IPA."
            return
        }
        // Downscale to keep the app-group image compact and fast for WidgetKit.
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let data = resized.jpegData(compressionQuality: 0.88) else {
            message = "Could not encode the wallpaper image."
            return
        }
        do {
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
            let defaults = UserDefaults(suiteName: appGroupIDCorrect)
            defaults?.set(cleanName, forKey: "welcomeWidgetName")
            defaults?.set(showWelcome, forKey: "welcomeWidgetShowWelcome")
            defaults?.set(style, forKey: "welcomeWidgetStyle")
            defaults?.synchronize()
            WidgetCenter.shared.reloadAllTimelines()
            message = "Saved. Long-press the Home Screen → + → Plug → Welcome Back."
        } catch {
            message = "Save failed: \(error.localizedDescription)"
        }
    }
}

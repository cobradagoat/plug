import SwiftUI
import PhotosUI
import UIKit
import WidgetKit

struct WelcomeWidgetView: View {
    @State private var names = ""
    @State private var showWelcome = true
    @State private var style = "glass"
    @State private var previewImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var message = ""
    @State private var loadingImage = false
    @State private var mediumPreview = true
    @State private var largePreview = false
    @State private var scale: Double = 1.0
    @State private var offsetX: Double = 0.0
    @State private var offsetY: Double = 0.0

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
                Picker("Widget Size", selection: Binding(
                    get: { largePreview ? 2 : (mediumPreview ? 1 : 0) },
                    set: { value in
                        largePreview = value == 2
                        mediumPreview = value == 1
                    }
                )) {
                    Text("Small").tag(0)
                    Text("Medium").tag(1)
                    Text("Large").tag(2)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Preview")
            } footer: {
                Text("This is exactly how the WidgetKit widget renders on your Home Screen. No SpringBoard injection is used.")
            }

            Section {
                TextField("Names (one per line)", text: $names, axis: .vertical)
                    .textInputAutocapitalization(.words)
                    .lineLimit(1...4)
                Toggle("Show \"Welcome back,\" line", isOn: $showWelcome)
                Picker("Style", selection: $style) {
                    ForEach(styles, id: \.id) { item in
                        Text(item.title).tag(item.id)
                    }
                }
            } header: {
                Text("Message")
            } footer: {
                Text("Add multiple names on separate lines and the widget rotates through them every 30 minutes.")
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
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Crop & Position").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        HStack {
                            Text("Zoom").font(.caption)
                            Slider(value: $scale, in: 1...3)
                            Text(String(format: "%.1fx", scale)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).frame(width: 36)
                        }
                        HStack {
                            Text("X").font(.caption)
                            Slider(value: $offsetX, in: -80...80)
                        }
                        HStack {
                            Text("Y").font(.caption)
                            Slider(value: $offsetY, in: -80...80)
                        }
                    }
                    Button("Reset Crop") {
                        scale = 1; offsetX = 0; offsetY = 0
                    }
                    .font(.caption)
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
                .disabled(names.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || previewImage == nil)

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
                    .scaleEffect(CGFloat(scale))
                    .offset(x: CGFloat(offsetX) * 2, y: CGFloat(offsetY) * 2)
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
                Text(primaryName.isEmpty ? "Friend" : primaryName)
                    .font(.system(size: largePreview ? 36 : 24, weight: style == "minimal" ? .semibold : .bold, design: style == "neon" ? .monospaced : .rounded))
                    .foregroundStyle(style == "neon" ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x4DE3FF), Color(hex: 0xFF5EDB)], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.white))
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(CGFloat(largePreview ? 1 : (mediumPreview ? 2 : 1)), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
    }

    private var primaryName: String {
        names.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""
    }

    private func loadSaved() {
        let defaults = UserDefaults(suiteName: appGroupIDCorrect)
        if let savedNames = defaults?.string(forKey: "welcomeWidgetNames") {
            names = savedNames
        } else if let savedName = defaults?.string(forKey: "welcomeWidgetName") {
            names = savedName
        }
        if let savedShow = defaults?.object(forKey: "welcomeWidgetShowWelcome") as? Bool { showWelcome = savedShow }
        if let savedStyle = defaults?.string(forKey: "welcomeWidgetStyle") { style = savedStyle }
        if let savedScale = defaults?.object(forKey: "welcomeWidgetScale") as? Double { scale = max(1, savedScale) }
        if let savedX = defaults?.object(forKey: "welcomeWidgetOffsetX") as? Double { offsetX = savedX }
        if let savedY = defaults?.object(forKey: "welcomeWidgetOffsetY") as? Double { offsetY = savedY }
    }

    private func loadImage() {
        guard let url = wallpaperURL, let image = UIImage(contentsOfFile: url.path) else { return }
        previewImage = image
    }

    private func saveWidget() {
        let cleanNames = names.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = cleanNames.first, let image = previewImage else {
            message = "Enter a name and choose a wallpaper photo first."
            return
        }
        guard let container = containerURL, let dest = wallpaperURL else {
            message = "App Group container is unavailable. Keep the group.com.c0br4.plug entitlement when signing this IPA."
            return
        }
        // Downscale to keep the app-group image compact and fast for WidgetKit.
        let maxSide: CGFloat = 1600
        let factor = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * factor, height: image.size.height * factor)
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
            defaults?.set(first, forKey: "welcomeWidgetName")
            defaults?.set(cleanNames.joined(separator: "\n"), forKey: "welcomeWidgetNames")
            defaults?.set(showWelcome, forKey: "welcomeWidgetShowWelcome")
            defaults?.set(style, forKey: "welcomeWidgetStyle")
            defaults?.set(scale, forKey: "welcomeWidgetScale")
            defaults?.set(offsetX, forKey: "welcomeWidgetOffsetX")
            defaults?.set(offsetY, forKey: "welcomeWidgetOffsetY")
            defaults?.synchronize()
            WidgetCenter.shared.reloadAllTimelines()
            message = "Saved. Long-press the Home Screen → + → Plug → Welcome Back."
        } catch {
            message = "Save failed: \(error.localizedDescription)"
        }
    }
}

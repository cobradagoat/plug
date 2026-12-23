import SwiftUI
import PhotosUI
import UIKit
import WidgetKit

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

struct WelcomeWidgetView: View {
    @State private var profiles: [WelcomeProfile] = []
    @State private var selectedID = ""
    @State private var names = ""
    @State private var showWelcome = true
    @State private var style = "glass"
    @State private var scale: Double = 1.0
    @State private var offsetX: Double = 0.0
    @State private var offsetY: Double = 0.0
    @State private var previewImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var message = ""
    @State private var loadingImage = false
    @State private var mediumPreview = true
    @State private var largePreview = false
    @State private var didLoad = false

    private let appGroupID = "group.com.c0br4.plug"
    private let styles: [(id: String, title: String)] = [
        ("glass", "Glass"), ("minimal", "Minimal"), ("neon", "Neon")
    ]

    private var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    private var selectedProfile: WelcomeProfile? {
        profiles.first { $0.id == selectedID }
    }

    private var primaryName: String {
        names.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""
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
                Text("WidgetKit preview. Long-press a widget on the Home Screen and choose Edit Widget to assign a different saved profile per widget.")
            }

            Section {
                if profiles.isEmpty {
                    Text("Creating default profile…").foregroundStyle(.secondary)
                } else {
                    Picker("Active Profile", selection: $selectedID) {
                        ForEach(profiles) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    .onChange(of: selectedID) { _, newID in
                        loadFields(for: newID)
                    }
                    TextField("Profile name", text: Binding(
                        get: { selectedProfile?.name ?? "" },
                        set: { newValue in
                            guard let idx = profiles.firstIndex(where: { $0.id == selectedID }) else { return }
                            profiles[idx].name = newValue
                        }
                    ))
                    HStack {
                        Button {
                            addProfile()
                        } label: { Label("New Profile", systemImage: "plus") }
                        Spacer()
                        if profiles.count > 1 {
                            Button(role: .destructive) {
                                deleteSelected()
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                    .font(.footnote.weight(.semibold))
                }
            } header: {
                Text("Profiles")
            } footer: {
                Text("Each profile stores its own names, style, crop and wallpaper photo.")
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
                Text("Multiple names rotate every 30 minutes.")
            }

            Section {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    Label(previewImage == nil ? "Choose Wallpaper Photo" : "Change Wallpaper Photo", systemImage: "photo.on.rectangle.angled")
                }
                if loadingImage {
                    HStack(spacing: 8) { ProgressView(); Text("Loading photo…").font(.caption).foregroundStyle(.secondary) }
                }
                if previewImage != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Crop & Position").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        HStack {
                            Text("Zoom").font(.caption)
                            Slider(value: $scale, in: 1...3)
                            Text(String(format: "%.1fx", scale)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).frame(width: 36)
                        }
                        HStack { Text("X").font(.caption); Slider(value: $offsetX, in: -80...80) }
                        HStack { Text("Y").font(.caption); Slider(value: $offsetY, in: -80...80) }
                    }
                    Button("Reset Crop") { scale = 1; offsetX = 0; offsetY = 0 }.font(.caption)
                    Button("Remove Photo", role: .destructive) {
                        previewImage = nil
                        pickerItem = nil
                    }
                }
            } header: {
                Text("Wallpaper")
            } footer: {
                Text("Pick a photo or screenshot of your wallpaper from Photos. It stays on-device and is shared only with the Plug widget through the app group.")
            }

            Section {
                Button {
                    saveWidget()
                } label: {
                    Label("Save Profile & Refresh Widgets", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(names.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || previewImage == nil || profiles.isEmpty)

                if !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Apply")
            } footer: {
                Text("After saving: long-press Home Screen → + → Plug → Welcome Back. Long-press the widget → Edit Widget to pick a profile per widget instance.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Welcome Widget")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !didLoad { didLoad = true; loadAll() } }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            loadingImage = true
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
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
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    // MARK: - Data

    private func loadAll() {
        if let data = UserDefaults(suiteName: appGroupID)?.data(forKey: "welcomeWidgetProfiles"),
           let list = try? JSONDecoder().decode([WelcomeProfile].self, from: data), !list.isEmpty {
            profiles = list
        } else {
            let legacy = WelcomeWidgetStore.load()
            let id = UUID().uuidString
            profiles = [WelcomeProfile(id: id, name: "Default", names: legacy.names.isEmpty ? ["Friend"] : legacy.names,
                                       showWelcome: legacy.showWelcome, style: legacy.style, scale: legacy.scale,
                                       offsetX: legacy.offsetX, offsetY: legacy.offsetY, imageFile: "\(id).jpg")]
            migrateLegacyImage(to: "\(id).jpg")
            saveProfiles()
        }
        let active = UserDefaults(suiteName: appGroupID)?.string(forKey: "welcomeWidgetActiveProfile")
        selectedID = profiles.first(where: { $0.id == active })?.id ?? profiles.first?.id ?? ""
        loadFields(for: selectedID)
    }

    private func migrateLegacyImage(to fileName: String) {
        guard let container = containerURL else { return }
        let dir = container.appendingPathComponent("Library/Caches/WelcomeWidget")
        let old = dir.appendingPathComponent("wallpaper.jpg")
        let new = dir.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: old.path), !FileManager.default.fileExists(atPath: new.path) {
            try? FileManager.default.copyItem(at: old, to: new)
        }
    }

    private func loadFields(for id: String) {
        guard let p = profiles.first(where: { $0.id == id }) else { return }
        names = p.names.joined(separator: "\n")
        showWelcome = p.showWelcome
        style = p.style
        scale = max(1, p.scale)
        offsetX = p.offsetX
        offsetY = p.offsetY
        if let container = containerURL {
            let url = container.appendingPathComponent("Library/Caches/WelcomeWidget").appendingPathComponent(p.imageFile)
            previewImage = UIImage(contentsOfFile: url.path)
        } else {
            previewImage = nil
        }
    }

    private func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults(suiteName: appGroupID)?.set(data, forKey: "welcomeWidgetProfiles")
        }
        UserDefaults(suiteName: appGroupID)?.set(selectedID, forKey: "welcomeWidgetActiveProfile")
        UserDefaults(suiteName: appGroupID)?.synchronize()
    }

    private func addProfile() {
        saveCurrentFieldsToArrayOnly()
        let id = UUID().uuidString
        let p = WelcomeProfile(id: id, name: "Profile \(profiles.count + 1)", names: ["Friend"], showWelcome: true,
                               style: "glass", scale: 1, offsetX: 0, offsetY: 0, imageFile: "\(id).jpg")
        profiles.append(p)
        selectedID = id
        loadFields(for: id)
        message = "New profile created. Edit it and tap Save."
    }

    private func deleteSelected() {
        guard profiles.count > 1, let idx = profiles.firstIndex(where: { $0.id == selectedID }) else { return }
        let removed = profiles.remove(at: idx)
        if let container = containerURL {
            try? FileManager.default.removeItem(at: container.appendingPathComponent("Library/Caches/WelcomeWidget").appendingPathComponent(removed.imageFile))
        }
        selectedID = profiles.first?.id ?? ""
        loadFields(for: selectedID)
        saveProfiles()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func saveCurrentFieldsToArrayOnly() {
        guard let idx = profiles.firstIndex(where: { $0.id == selectedID }) else { return }
        let cleanNames = names.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        profiles[idx].names = cleanNames.isEmpty ? ["Friend"] : cleanNames
        profiles[idx].showWelcome = showWelcome
        profiles[idx].style = style
        profiles[idx].scale = scale
        profiles[idx].offsetX = offsetX
        profiles[idx].offsetY = offsetY
    }

    private func saveWidget() {
        saveCurrentFieldsToArrayOnly()
        guard let idx = profiles.firstIndex(where: { $0.id == selectedID }),
              let image = previewImage else {
            message = "Choose a wallpaper photo first."
            return
        }
        guard let container = containerURL else {
            message = "App Group container is unavailable. Keep group.com.c0br4.plug when signing."
            return
        }
        let dir = container.appendingPathComponent("Library/Caches/WelcomeWidget", isDirectory: true)
        let dest = dir.appendingPathComponent(profiles[idx].imageFile)
        let maxSide: CGFloat = 1600
        let factor = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * factor, height: image.size.height * factor)
        let resized = UIGraphicsImageRenderer(size: target).image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        guard let data = resized.jpegData(compressionQuality: 0.88) else {
            message = "Could not encode the wallpaper image."
            return
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
            saveProfiles()
            WidgetCenter.shared.reloadAllTimelines()
            message = "Saved profile \(profiles[idx].name). Long-press widget → Edit Widget to choose it per widget."
        } catch {
            message = "Save failed: \(error.localizedDescription)"
        }
    }
}

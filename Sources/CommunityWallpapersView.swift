import SwiftUI

struct TendiesItem: Identifiable, Hashable {
    let source: String
    let jsonID: Int
    let name: String
    let description: String?
    let url: String
    let preview: String
    let authors: String?
    let contest: String?
    let base: String

    var id: String { "\(source)#\(jsonID)" }
    var downloadURL: URL? { resolved(url) }
    var previewURL: URL? { resolved(preview) }
    private func resolved(_ path: String) -> URL? {
        if let direct = URL(string: path), direct.scheme != nil { return direct }
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return URL(string: base + encoded)
    }
    var fileName: String {
        let last = (url as NSString).lastPathComponent
        return last.isEmpty ? "\(name).tendies" : last
    }
}

struct CommunityWallpapersView: View {
    @State private var items: [TendiesItem] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var query = ""
    @State private var category = 0
    @State private var downloading: Set<String> = []
    @State private var downloaded: Set<String> = []
    @State private var statusMessage = ""

    private let customURL = "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/wallpapers-custom.json"
    private let appleURL = "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/wallpapers-apple.json"

    private var filtered: [TendiesItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            if category == 1 && item.source != "Community" { return false }
            if category == 2 && item.source != "Apple" { return false }
            if q.isEmpty { return true }
            return item.name.lowercased().contains(q)
                || (item.description ?? "").lowercased().contains(q)
                || (item.authors ?? "").lowercased().contains(q)
                || (item.contest ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Source", selection: $category) {
                    Text("All").tag(0)
                    Text("Community").tag(1)
                    Text("Apple").tag(2)
                }
                .pickerStyle(.segmented)

                if loading && items.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading cowabun.ga wallpapers…").foregroundStyle(.secondary)
                    }
                } else if let errorText, items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(errorText).font(.caption).foregroundStyle(Plug.red)
                        Button("Retry") { Task { await load() } }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                } else if filtered.isEmpty {
                    Text("No wallpapers match this filter.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filtered) { item in
                        row(item)
                    }
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                HStack {
                    Text("Community Wallpapers")
                    Spacer()
                    Button {
                        Task { await load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .disabled(loading)
                }
            } footer: {
                Text("Fetched from the Nugget-Wallpapers catalogue used by cowabun.ga/wallpapers. Downloading stages the .tendies file on the Live Wallpapers screen; return there and tap Apply Wallpapers.")
            }
        }
        .listStyle(.insetGrouped)
        .plugScreenBackground()
        .navigationTitle("Community Wallpapers")
        .searchable(text: $query, prompt: "Search wallpapers")
        .task { if items.isEmpty { await load() } }
        .refreshable { await load() }
    }

    private func row(_ item: TendiesItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                if let url = item.previewURL {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFill()
                        default: Image(systemName: "photo.on.rectangle.angled").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Image(systemName: "photo.on.rectangle.angled").foregroundStyle(.secondary)
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let author = item.authors, !author.isEmpty {
                    Text(author).font(.caption).foregroundStyle(.secondary)
                }
                if let desc = item.description, !desc.isEmpty {
                    Text(desc).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
                if let contest = item.contest, !contest.isEmpty {
                    Text(contest).font(.caption2).foregroundStyle(Plug.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if downloading.contains(item.id) {
                ProgressView().padding(.top, 8)
            } else if downloaded.contains(item.id) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Plug.green).padding(.top, 8)
            } else {
                Button("Get") {
                    Task { await download(item) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(downloading.count > 0)
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Link(destination: URL(string: "https://github.com/SerStars/Nugget-Wallpapers/issues/new?title=Broken%20wallpaper")!) {
                Label("Report Broken Wallpaper", systemImage: "exclamationmark.bubble")
            }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        errorText = nil
        do {
            let community = try await fetchManifest(customURL, source: "Community")
            let apple = try await fetchManifest(appleURL, source: "Apple")
            items = community + apple
        } catch {
            let cachedCustom = decodeManifest(cacheRead("wallpapers-custom.json"), base: "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/", source: "Community")
            let cachedApple = decodeManifest(cacheRead("wallpapers-apple.json"), base: "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/", source: "Apple")
            if !cachedCustom.isEmpty || !cachedApple.isEmpty {
                items = cachedCustom + cachedApple
                errorText = "Offline cache: \(error.localizedDescription)"
            } else {
                errorText = "Could not load wallpapers: \(error.localizedDescription)"
            }
        }
        loading = false
    }

    private func cacheDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Plug/Cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cacheWrite(_ name: String, data: Data) {
        try? data.write(to: cacheDirectory().appendingPathComponent(name), options: .atomic)
    }

    private func cacheRead(_ name: String) -> Data? {
        try? Data(contentsOf: cacheDirectory().appendingPathComponent(name))
    }

    private func decodeManifest(_ data: Data?, base: String, source: String) -> [TendiesItem] {
        guard let data,
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.enumerated().compactMap { idx, obj in
            guard let name = obj["name"] as? String, let file = obj["url"] as? String else { return nil }
            return TendiesItem(source: source, jsonID: (obj["id"] as? Int) ?? idx, name: name,
                               description: obj["description"] as? String, url: file,
                               preview: (obj["preview"] as? String) ?? "",
                               authors: obj["authors"] as? String, contest: obj["contest"] as? String, base: base)
        }
    }

    private func fetchManifest(_ urlString: String, source: String) async throws -> [TendiesItem] {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let base = url.deletingLastPathComponent().absoluteString
        cacheWrite(source == "Apple" ? "wallpapers-apple.json" : "wallpapers-custom.json", data: data)
        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }
        return arr.enumerated().compactMap { idx, obj in
            guard let name = obj["name"] as? String, let file = obj["url"] as? String else { return nil }
            return TendiesItem(
                source: source,
                jsonID: (obj["id"] as? Int) ?? idx,
                name: name,
                description: obj["description"] as? String,
                url: file,
                preview: (obj["preview"] as? String) ?? "",
                authors: obj["authors"] as? String,
                contest: obj["contest"] as? String,
                base: base
            )
        }
    }

    private func download(_ item: TendiesItem) async {
        guard let url = item.downloadURL else { return }
        downloading.insert(item.id)
        statusMessage = "Downloading \(item.name)…"
        defer { downloading.remove(item.id) }
        do {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            guard !data.isEmpty, TendiesStaging.shared.store(data: data, fileName: item.fileName) != nil else {
                throw URLError(.cannotWriteToFile)
            }
            downloaded.insert(item.id)
            statusMessage = "Added \(item.name) to Live Wallpapers. Open Live Wallpapers and tap Apply."
        } catch {
            statusMessage = "Download failed: \(error.localizedDescription)"
        }
    }
}

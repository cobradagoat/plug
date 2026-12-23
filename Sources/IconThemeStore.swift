// SPDX-License-Identifier: GPL-3.0-only
//
//  IconThemeStore.swift
//  Custom app icons via WebClips (`ApplicationBundleIdentifier`) + automatic
//  in-place swap in SpringBoard's `IconState.plist` so the original app icon
//  moves to the App Library automatically on NeoSpring respring.
//

import Foundation
import UIKit
import Darwin

enum IconThemeError: LocalizedError {
    case invalidInput(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .invalidInput(let s): return s
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

struct HomeScreenApp: Identifiable, Hashable {
    let bundleID: String
    let displayName: String

    var id: String { bundleID }
}

struct CommunityTheme: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let author: String?
    let description: String?
    let file: String
    let preview: String?
    let iconCount: Int?
    let updatedAt: String?
    let titles: [String: String]?
}

struct CommunityThemeLibrary: Codable {
    let updated: String?
    let themes: [CommunityTheme]
}

struct ThemedIconRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let bundleID: String
    let webclipID: String
    let title: String
    let hideOriginal: Bool
    let createdAt: Date
    // Older records only saved the requested mode, not what each layout contained.
    var replacedLayouts: [String]? = nil
}

final class IconThemeStore {
    static let shared = IconThemeStore()
    static let libraryBaseURL = URL(string: "https://jaycetheog081-ux.github.io/iconlibrary/")!

    static func libraryURL(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        return URL(string: path, relativeTo: libraryBaseURL)?.absoluteURL
    }

    private let fm = FileManager.default
    private let libraryRoot = "/private/var/mobile/Library"
    private let webClipsDir = "/private/var/mobile/Library/WebClips"
    private let iconStatePath = "/private/var/mobile/Library/SpringBoard/IconState.plist"
    private let desiredIconStatePath = "/private/var/mobile/Library/SpringBoard/DesiredIconState.plist"

    private let inPlaceBasePath = "/private/var/mobile/Library/SpringBoard/.plug-icontheme"

    private var legacyBaseDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Plug/IconTheme", isDirectory: true)
    }

    private var baseDir: URL {
        URL(fileURLWithPath: inPlaceBasePath, isDirectory: true)
    }

    private var backupsDir: URL {
        baseDir.appendingPathComponent("Backups", isDirectory: true)
    }

    private var thumbnailsDir: URL {
        baseDir.appendingPathComponent("Thumbnails", isDirectory: true)
    }

    private var recordsURL: URL {
        baseDir.appendingPathComponent("records.json")
    }

    private var iconStateBackupURL: URL {
        backupsDir.appendingPathComponent("IconState.plist")
    }

    private var desiredIconStateBackupURL: URL {
        backupsDir.appendingPathComponent("DesiredIconState.plist")
    }

    private func migrateLegacyIfNeeded() {
        guard fm.fileExists(atPath: legacyBaseDir.path) else { return }
        try? Hotd0g.grant(libraryRoot)
        try? Hotd0g.ensureDirectory(backupsDir.path)
        try? Hotd0g.ensureDirectory(thumbnailsDir.path)
        let pairs: [(URL, String)] = [
            (legacyBaseDir.appendingPathComponent("records.json"), recordsURL.path),
            (legacyBaseDir.appendingPathComponent("Backups/IconState.plist"), iconStateBackupURL.path),
            (legacyBaseDir.appendingPathComponent("Backups/DesiredIconState.plist"), desiredIconStateBackupURL.path),
        ]
        for (src, dst) in pairs where fm.fileExists(atPath: src.path) {
            if !Hotd0g.fileExists(dst), let data = try? Data(contentsOf: src) {
                try? Hotd0g.writeCreating(dst, data)
            }
            if Hotd0g.fileExists(dst) {
                try? fm.removeItem(at: src)
            }
        }
        let legacyThumbs = legacyBaseDir.appendingPathComponent("Thumbnails", isDirectory: true)
        if let items = try? fm.contentsOfDirectory(at: legacyThumbs, includingPropertiesForKeys: nil) {
            for item in items {
                let dst = thumbnailsDir.appendingPathComponent(item.lastPathComponent).path
                if !Hotd0g.fileExists(dst), let data = try? Data(contentsOf: item) {
                    try? Hotd0g.writeCreating(dst, data)
                }
                if Hotd0g.fileExists(dst) {
                    try? fm.removeItem(at: item)
                }
            }
        }
    }

    var hasLayoutBackup: Bool {
        migrateLegacyIfNeeded()
        return Hotd0g.fileExists(iconStateBackupURL.path)
    }

    var backupDate: Date? {
        migrateLegacyIfNeeded()
        return Hotd0g.modificationDate(iconStateBackupURL.path)
    }

    // MARK: - Records & Thumbnails

    func loadRecords() -> [ThemedIconRecord] {
        (try? readRecords()) ?? []
    }

    /// A failed read must never turn into an empty list during a mutation.
    func readRecords() throws -> [ThemedIconRecord] {
        migrateLegacyIfNeeded()
        guard let data = try Hotd0g.readOptional(recordsURL.path) else {
            return []
        }
        let list = try JSONDecoder().decode([ThemedIconRecord].self, from: data)
        guard list.allSatisfy({ !$0.webclipID.isEmpty && !$0.webclipID.contains("/") }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    private func saveRecords(_ records: [ThemedIconRecord]) throws {
        try Hotd0g.ensureDirectory(baseDir.path)
        let data = try JSONEncoder().encode(records)
        try Hotd0g.writeCreating(recordsURL.path, data)
    }

    func thumbnailData(for record: ThemedIconRecord) -> Data? {
        migrateLegacyIfNeeded()
        let url = thumbnailsDir.appendingPathComponent("\(record.webclipID).png")
        if let thumb = (try? Hotd0g.readOptional(url.path)) ?? nil {
            return thumb
        }
        let clipIcon = "\(webClipsDir)/\(record.webclipID).webclip/icon.png"
        return (try? Hotd0g.readOptional(clipIcon)) ?? nil
    }

    private func saveThumbnail(_ pngData: Data, webclipID: String) {
        try? Hotd0g.ensureDirectory(thumbnailsDir.path)
        let url = thumbnailsDir.appendingPathComponent("\(webclipID).png")
        try? Hotd0g.writeCreating(url.path, pngData)
    }

    private func removeThumbnail(webclipID: String) {
        let url = thumbnailsDir.appendingPathComponent("\(webclipID).png")
        try? Hotd0g.remove(url.path)
    }

    // MARK: - Scan Home Screen Apps from IconState.plist

    func scanHomeScreenApps() throws -> [HomeScreenApp] {
        try Hotd0g.grant(libraryRoot)
        guard let data = fm.contents(atPath: iconStatePath),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = obj as? [String: Any] else {
            throw IconThemeError.io("IconState.plist could not be read")
        }
        var found: [String] = []
        var seen = Set<String>()

        func collect(_ value: Any?) {
            if let str = value as? String {
                // Skip WebClip 32-hex IDs; keep standard reverse-DNS bundle IDs.
                if str.contains("."), seen.insert(str).inserted {
                    found.append(str)
                }
            } else if let arr = value as? [Any] {
                for item in arr { collect(item) }
            } else if let d = value as? [String: Any] {
                if let sub = d["iconLists"] { collect(sub) }
            }
        }

        collect(dict["buttonBar"])
        collect(dict["iconLists"])

        return found.map { id in
            HomeScreenApp(bundleID: id, displayName: Self.friendlyName(for: id))
        }
    }

    // MARK: - Apply Custom Icon

    func apply(bundleID: String, title: String, iconPNG: Data, hideOriginal: Bool,
               log: (String) -> Void) throws -> ThemedIconRecord {
        let cleanID = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanID.isEmpty, cleanID.contains(".") else {
            throw IconThemeError.invalidInput(L("Enter a valid Bundle ID (for example com.tencent.xin)."))
        }
        guard !cleanTitle.isEmpty else {
            throw IconThemeError.invalidInput(L("Enter a display name for the icon."))
        }

        try Hotd0g.grant(libraryRoot)
        try backupIconStateIfNeeded(log)

        // Reuse existing webclip if this bundleID was already themed.
        var records = try readRecords()
        let existingIndex = records.firstIndex { $0.bundleID == cleanID }
        let webclipID = existingIndex.map { records[$0].webclipID }
            ?? UUID().uuidString.replacingOccurrences(of: "-", with: "")

        // 1. Grant /private/var/mobile/Library/WebClips directly (if it exists) before mkdir
        try ensureDirectory(webClipsDir)
        do {
            try Hotd0g.grant(webClipsDir)
            log("granted \(webClipsDir)")
        } catch {
            log("direct WebClips grant failed (\(error.localizedDescription)), using Library lease")
        }
        let clipDir = "\(webClipsDir)/\(webclipID).webclip"
        let existed = Hotd0g.fileExists(clipDir)
        let iconPath = "\(clipDir)/icon.png"
        let infoPath = "\(clipDir)/Info.plist"
        let originalIcon = try Hotd0g.readOptional(iconPath)
        let originalInfo = try Hotd0g.readOptional(infoPath)
        do {
            try ensureDirectory(clipDir)
        } catch {
            var st = stat()
            if stat(webClipsDir, &st) == 0 {
                log(String(format: "WebClips stat: uid=%d gid=%d mode=%o flags=0x%x",
                           st.st_uid, st.st_gid, st.st_mode & 0o7777, st.st_flags))
            }
            throw error
        }

        // Each batch item commits independently. If a later step fails, undo
        // this item's assets without removing a previously installed theme.
        var committed = false
        defer {
            if !committed {
                do {
                    if existed {
                        for (path, original) in [(iconPath, originalIcon), (infoPath, originalInfo)] {
                            if let original {
                                try writeRawFile(path, data: original)
                            } else if Hotd0g.fileExists(path) {
                                try Hotd0g.remove(path)
                            }
                        }
                    } else {
                        try removeWebClipDirectory(clipDir)
                    }
                } catch {
                    log("WebClip rollback failed: \(error.localizedDescription)")
                }
            }
        }

        try writeRawFile(iconPath, data: iconPNG)
        log("wrote \(webclipID).webclip/icon.png (\(iconPNG.count)B)")

        // 3. Write Info.plist with ApplicationBundleIdentifier (direct app launch, no Safari)
        let info: [String: Any] = [
            "ApplicationBundleIdentifier": cleanID,
            "Title": cleanTitle,
            "FullScreen": true,
            "ClassicMode": false,
            "IconIsPrecomposed": true,
            "IconIsScreenShotBased": false,
            "RemovalDisallowed": false,
            "URL": "",
        ]
        guard let infoData = try? PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0) else {
            throw IconThemeError.io("could not encode WebClip Info.plist")
        }
        try writeRawFile(infoPath, data: infoData)
        log("wrote \(webclipID).webclip/Info.plist → \(cleanID)")

        let previous = existingIndex.map { records[$0] }
        var record = ThemedIconRecord(
            id: previous?.id ?? UUID(),
            bundleID: cleanID,
            webclipID: webclipID,
            title: cleanTitle,
            hideOriginal: hideOriginal,
            createdAt: Date()
        )
        try updateLayouts(bundle: cleanID, clip: webclipID, previous: previous, hide: hideOriginal) { replaced in
            record.replacedLayouts = replaced
            if let idx = existingIndex {
                records[idx] = record
            } else {
                records.insert(record, at: 0)
            }
            try saveRecords(records)
        }
        committed = true
        saveThumbnail(iconPNG, webclipID: webclipID)
        return record
    }

    // MARK: - Restore Single / All

    func restore(_ record: ThemedIconRecord, log: (String) -> Void) throws {
        try Hotd0g.grant(libraryRoot)
        let clipDir = "\(webClipsDir)/\(record.webclipID).webclip"
        var records = try readRecords()
        guard let current = records.first(where: { $0.id == record.id && $0.webclipID == record.webclipID }) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        try updateLayouts(bundle: current.bundleID, clip: current.webclipID,
                          previous: current, hide: nil)

        try removeWebClipDirectory(clipDir)
        log("removed \(record.webclipID).webclip")
        records.removeAll { $0.id == record.id }
        try saveRecords(records)
        removeThumbnail(webclipID: record.webclipID)
    }

    func restoreAll(log: (String) -> Void) throws {
        try Hotd0g.grant(libraryRoot)
        migrateLegacyIfNeeded()
        let records = try readRecords()
        // Validate both snapshots before deleting any clips or their recovery records.
        guard let primary = try Hotd0g.readOptional(iconStateBackupURL.path) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        let desired = try Hotd0g.readOptional(desiredIconStateBackupURL.path)
        _ = try StoredFile.dictionary(primary, at: iconStateBackupURL)
        if let desired {
            _ = try StoredFile.dictionary(desired, at: desiredIconStateBackupURL)
        }
        try writeRawFile(iconStatePath, data: primary)
        log("restored original IconState.plist")
        if let desired {
            try writeRawFile(desiredIconStatePath, data: desired)
            log("restored original DesiredIconState.plist")
        }

        for rec in records {
            try removeWebClipDirectory("\(webClipsDir)/\(rec.webclipID).webclip")
            removeThumbnail(webclipID: rec.webclipID)
        }
        log("removed \(records.count) WebClip(s)")
        try saveRecords([])
        try? Hotd0g.remove(iconStateBackupURL.path)
        try? Hotd0g.remove(desiredIconStateBackupURL.path)
    }

    // MARK: - IconState.plist Helpers

    private func backupIconStateIfNeeded(_ log: (String) -> Void) throws {
        migrateLegacyIfNeeded()
        try Hotd0g.ensureDirectory(backupsDir.path)
        for (path, data, _) in try layouts() {
            let url = path == iconStatePath ? iconStateBackupURL : desiredIconStateBackupURL
            if let saved = try Hotd0g.readOptional(url.path) {
                _ = try StoredFile.dictionary(saved, at: url)
                continue
            }
            try Hotd0g.writeCreating(url.path, data)
            log("backed up \(url.lastPathComponent) (\(data.count)B)")
        }
    }

    /// Only the secondary layout may be absent. Decode both before any edits.
    private func layouts() throws -> [(String, Data, [String: Any])] {
        var result: [(String, Data, [String: Any])] = []
        for path in [iconStatePath, desiredIconStatePath] {
            let url = URL(fileURLWithPath: path)
            guard let data = try Hotd0g.readOptional(path) else {
                if path == iconStatePath {
                    throw CocoaError(.fileReadNoSuchFile)
                }
                continue
            }
            result.append((path, data, try StoredFile.dictionary(data, at: url)))
        }
        return result
    }

    /// A nil mode removes only the managed clip, preserving later user edits.
    private func updateLayouts(
        bundle: String, clip: String, previous: ThemedIconRecord?, hide: Bool?,
        commit: ([String]) throws -> Void = { _ in }
    ) throws {
        var replaced: [String] = []
        var writes: [(path: String, original: Data, edited: Data)] = []
        for (path, original, layout) in try layouts() {
            let name = (path as NSString).lastPathComponent
            let displaced: Bool
            if let known = previous?.replacedLayouts {
                displaced = known.contains(name)
            } else if previous?.hideOriginal == true {
                // Infer legacy placement from the snapshot only if it exists.
                let url = backupsDir.appendingPathComponent(name)
                if let bytes = try Hotd0g.readOptional(url.path) {
                    displaced = IconLayout.contains(bundle, in: try StoredFile.dictionary(bytes, at: url))
                } else {
                    displaced = true
                }
            } else {
                displaced = false
            }
            var edited = layout
            if IconLayout.update(&edited, bundle: bundle, clip: clip,
                                 wasReplaced: displaced, hideOriginal: hide) {
                replaced.append(name)
            }
            let bytes = try PropertyListSerialization.data(fromPropertyList: edited, format: .binary, options: 0)
            guard bytes.starts(with: Data("bplist00".utf8)),
                  let verified = try? StoredFile.dictionary(bytes, at: URL(fileURLWithPath: path)),
                  let lists = verified["iconLists"] as? [Any], !lists.isEmpty else {
                throw IconThemeError.io("IconState preflight check rejected malformed layout")
            }
            writes.append((path, original, bytes))
        }
        // Keep both layouts recoverable until the record has also been saved.
        var attempted = 0
        do {
            for write in writes {
                attempted += 1
                try writeRawFile(write.path, data: write.edited)
            }
            try commit(replaced)
        } catch {
            for write in writes.prefix(attempted).reversed() {
                try? writeRawFile(write.path, data: write.original)
            }
            throw error
        }
    }

    // MARK: - Low-level File Helpers

    private func ensureDirectory(_ path: String) throws {
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue { return }
        if mkdir(path, 0o755) != 0, errno != EEXIST {
            throw IconThemeError.io("mkdir \(path): \(String(cString: strerror(errno)))")
        }
    }

    private func writeRawFile(_ path: String, data: Data) throws {
        do {
            try Hotd0g.writeVerified(path, data, creating: true)
        } catch {
            throw IconThemeError.io("\((path as NSString).lastPathComponent): \(error.localizedDescription)")
        }
    }

    private func removeWebClipDirectory(_ dir: String) throws {
        guard fm.fileExists(atPath: dir) else {
            // A prior attempt may have removed this clip before saving the records.
            return
        }
        // The WebClips directory lives under /var/mobile/Library, so deletion must go through
        // hotd0g (which grants the parent and unlinks); plain FileManager here is EPERM ("no access").
        try? Hotd0g.grant(webClipsDir)
        Hotd0g.removeDirectoryRecursive(dir)
        if fm.fileExists(atPath: dir) {
            throw IconThemeError.io("could not remove \((dir as NSString).lastPathComponent)")
        }
    }

    /// Builds an .aicon archive (ZIP of <bundleID>.png) from all current records.
    func exportAICON() throws -> URL {
        let records = try readRecords()
        var files: [String: Data] = [:]
        for rec in records {
            if let png = thumbnailData(for: rec), !png.isEmpty {
                files["\(rec.bundleID).png"] = png
            }
        }
        guard !files.isEmpty else {
            throw IconThemeError.io("No themed icons to export")
        }
        var err: NSString?
        guard let zip = plug_zip_store(files, &err) else {
            throw IconThemeError.io((err as String?) ?? "Could not create .aicon archive")
        }
        let url = fm.temporaryDirectory.appendingPathComponent("Plug-IconTheme.aicon")
        try zip.write(to: url, options: .atomic)
        return url
    }

    // MARK: - Friendly App Name Lookup

    static func friendlyName(for bundleID: String) -> String {
        let known: [String: String] = [
            "com.tencent.xin": "WeChat · 微信",
            "com.tencent.mqq": "QQ",
            "com.alipay.iphoneclient": "Alipay · 支付宝",
            "com.ss.iphone.ugc.Aweme": "Douyin · 抖音",
            "com.zhiliaoapp.musically": "TikTok",
            "com.xingin.discover": "Xiaohongshu · 小红书",
            "tv.danmaku.bilianime": "Bilibili · 哔哩哔哩",
            "com.taobao.taobao4iphone": "Taobao · 淘宝",
            "com.360buy.jdmobile": "JD · 京东",
            "com.sina.weibo": "Weibo · 微博",
            "com.netease.cloudmusic": "NetEase Music · 网易云音乐",
            "com.tencent.QQMusic": "QQ Music · QQ音乐",
            "com.autonavi.amap": "Amap · 高德地图",
            "com.baidu.map": "Baidu Maps · 百度地图",
            "ph.telegra.Telegraph": "Telegram",
            "com.atebits.Tweetie2": "X",
            "com.burbn.instagram": "Instagram",
            "com.google.ios.youtube": "YouTube",
            "com.apple.Preferences": "Settings · 设置",
            "com.apple.mobilephone": "Phone · 电话",
            "com.apple.MobileSMS": "Messages · 信息",
            "com.apple.mobilesafari": "Safari",
            "com.apple.mobileslideshow": "Photos · 照片",
            "com.apple.camera": "Camera · 相机",
            "com.apple.Music": "Music · 音乐",
            "com.apple.AppStore": "App Store",
            "com.apple.Passbook": "Wallet · 钱包",
            "com.apple.mobilemail": "Mail · 邮件",
            "com.apple.mobilenotes": "Notes · 备忘录",
            "com.apple.mobilecal": "Calendar · 日历",
            "com.apple.mobiletimer": "Clock · 时钟",
            "com.apple.weather": "Weather · 天气",
            "com.apple.Maps": "Maps · 地图",
            "com.apple.DocumentsApp": "Files · 文件",
            "com.apple.shortcuts": "Shortcuts · 快捷指令",
            "com.apple.calculator": "Calculator · 计算器",
            "com.apple.Health": "Health · 健康",
            "com.apple.facetime": "FaceTime",
        ]
        if let name = known[bundleID] { return name }
        let last = bundleID.split(separator: ".").last.map(String.init) ?? bundleID
        return last
    }
}

@MainActor
final class IconThemeModel: ObservableObject {
    @Published var records: [ThemedIconRecord] = []
    @Published var homeApps: [HomeScreenApp] = []
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var offerRespring = false
    @Published var pendingIcons: [IconImport] = []
    @Published var importReading = false
    @Published var importFailure: String?
    @Published var communityThemes: [CommunityTheme] = []
    @Published var communityLoading = false
    @Published var communityError: String?
    @Published var downloadingThemeID: String?
    private var importTask: Task<Void, Never>?
    private var importGeneration = 0
    private var communityTask: Task<Void, Never>?

    var hasLayoutBackup: Bool { IconThemeStore.shared.hasLayoutBackup }
    var backupDate: Date? { IconThemeStore.shared.backupDate }

    init() {
        records = IconThemeStore.shared.loadRecords()
    }

    func refreshApps() async {
        let apps: [HomeScreenApp] = await Task.detached(priority: .userInitiated) {
            (try? IconThemeStore.shared.scanHomeScreenApps()) ?? []
        }.value
        homeApps = apps
        records = IconThemeStore.shared.loadRecords()
    }

    /// Loads PNG / .aicon sources into model-owned state so the review list
    /// survives sheet re-creation and document-picker dismissal.
    func beginImport(urls: [URL]) {
        guard !urls.isEmpty else { return }
        importTask?.cancel()
        importGeneration += 1
        let generation = importGeneration
        importReading = true
        importFailure = nil
        pendingIcons = []
        let names = urls.map(\.lastPathComponent).joined(separator: ", ")
        log = log + ["Importing: \(names)"]
        var titles: [String: String] = [:]
        for record in records {
            titles[record.bundleID] = record.title
        }
        let existingTitles = titles
        importTask = Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try IconImport.readSources(urls, titles: existingTitles)
                }.value
                await MainActor.run {
                    guard generation == self.importGeneration else { return }
                    self.pendingIcons = loaded
                    self.importReading = false
                    self.importFailure = loaded.isEmpty ? "No icons found in archive" : nil
                    self.log = self.log + ["Imported \(loaded.count) icon(s) ready to review"]
                }
            } catch is CancellationError {
                return
            } catch {
                await MainActor.run {
                    guard generation == self.importGeneration else { return }
                    self.importFailure = error.localizedDescription
                    self.importReading = false
                    self.log = self.log + ["Import failed: \(error.localizedDescription)"]
                }
            }
        }
    }

    /// Fills empty bundle IDs in the review list by matching icon titles to
    /// installed Home Screen app names.
    func autoMatchPendingToInstalledApps() async {
        if homeApps.isEmpty { await refreshApps() }
        guard !homeApps.isEmpty else { return }
        for idx in pendingIcons.indices where !IconLayout.validBundleID(pendingIcons[idx].bundleID) {
            let title = pendingIcons[idx].title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let match = homeApps.first { app in
                let name = app.displayName.lowercased()
                return name == title || name.contains(title) || title.contains(name)
            }
            if let match {
                pendingIcons[idx].bundleID = match.bundleID
                pendingIcons[idx].title = match.displayName
            }
        }
    }

    func clearPendingImport() {
        importGeneration += 1
        importTask?.cancel()
        pendingIcons = []
        importFailure = nil
        importReading = false
    }

    // MARK: - Community themes (jaycetheog081-ux.github.io/iconlibrary)

    func refreshCommunityThemes() async {
        guard !communityLoading else { return }
        communityLoading = true
        communityError = nil
        defer { communityLoading = false }
        do {
            let url = IconThemeStore.libraryBaseURL.appendingPathComponent("themes.json")
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw IconThemeError.io("Theme library returned HTTP \(http.statusCode)")
            }
            // Tolerate trailing commas from mobile GitHub web manifest edits.
            var jsonData = data
            if let text = String(data: data, encoding: .utf8) {
                let sanitized = text.replacingOccurrences(of: ",\\s*([}\\]])", with: "$1", options: .regularExpression)
                if let fixed = sanitized.data(using: .utf8) { jsonData = fixed }
            }
            let library = try JSONDecoder().decode(CommunityThemeLibrary.self, from: jsonData)
            communityThemes = library.themes
            cacheWrite("icon-themes.json", data: jsonData)
        } catch {
            if let cached = cacheRead("icon-themes.json"),
               let library = try? JSONDecoder().decode(CommunityThemeLibrary.self, from: cached) {
                communityThemes = library.themes
                communityError = "Offline cache: \(error.localizedDescription)"
            } else {
                communityError = error.localizedDescription
            }
        }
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

    /// Downloads a community .aicon and loads it into the imported review list.
    @discardableResult
    func downloadCommunityTheme(_ theme: CommunityTheme) async -> Bool {
        guard downloadingThemeID == nil, !busy else { return false }
        downloadingThemeID = theme.id
        communityError = nil
        defer { downloadingThemeID = nil }
        do {
            guard let fileURL = IconThemeStore.libraryURL(theme.file) else {
                throw IconThemeError.invalidInput("Invalid theme file URL")
            }
            var request = URLRequest(url: fileURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw IconThemeError.io("Download failed (HTTP \(http.statusCode))")
            }
            guard !data.isEmpty else { throw IconThemeError.io("Downloaded theme is empty") }
            let safeID = theme.id.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression)
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("community-\(safeID).aicon")
            try data.write(to: tmp, options: .atomic)
            defer { try? FileManager.default.removeItem(at: tmp) }
            var titles: [String: String] = [:]
            for record in records { titles[record.bundleID] = record.title }
            if let extra = theme.titles {
                for (key, value) in extra { titles[key] = value }
            }
            let merged = titles
            let loaded = try await Task.detached(priority: .userInitiated) {
                try IconImport.readSources([tmp], titles: merged)
            }.value
            importGeneration += 1
            importTask?.cancel()
            pendingIcons = loaded
            importFailure = nil
            importReading = false
            return true
        } catch {
            communityError = "Download failed: \(error.localizedDescription)"
            return false
        }
    }

    func apply(bundleID: String, title: String, iconPNG: Data, hideOriginal: Bool) async {
        let icon = IconImport(bundleID: bundleID, title: title, png: iconPNG)
        await applyBatch([icon], hideOriginal: hideOriginal)
    }

    /// Serialize writes to the same layouts. Stop on failure and keep earlier records restorable.
    func applyBatch(_ icons: [IconImport], hideOriginal: Bool) async {
        guard !busy, !icons.isEmpty else { return }
        busy = true
        log = []
        offerRespring = false
        let collector = LineCollector(tag: "icons")
        var completed = 0
        for icon in icons {
            busyTitle = L("Applying custom icon…") + " \(completed + 1)/\(icons.count)"
            do {
                _ = try await Task.detached(priority: .userInitiated) {
                    try IconThemeStore.shared.apply(
                        bundleID: icon.bundleID, title: icon.title, iconPNG: icon.png,
                        hideOriginal: hideOriginal, log: { collector.add($0) }
                    )
                }.value
                completed += 1
            } catch {
                let message = L("Failed: ") + icon.bundleID + " · " + error.localizedDescription
                collector.add(message)
                alertMessage = "\(completed)/\(icons.count) · " + message
                break
            }
        }
        await refreshApps()
        busy = false
        log = collector.snapshot
        if completed == icons.count {
            offerRespring = true
            alertMessage = L("Custom icon applied. Refresh SpringBoard to see it on your Home Screen.")
        }
    }

    func restore(_ record: ThemedIconRecord) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "icons")
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                try IconThemeStore.shared.restore(record, log: { collector.add($0) })
                return .success(())
            } catch {
                collector.add("[Err] \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        records = IconThemeStore.shared.loadRecords()
        switch result {
        case .success:
            offerRespring = true
            alertMessage = L("Original app icon restored. Refresh SpringBoard to apply.")
        case .failure(let error):
            offerRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreAll(originalLayout: Bool = true) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "icons")
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                let store = IconThemeStore.shared
                if originalLayout {
                    try store.restoreAll(log: { collector.add($0) })
                } else {
                    for record in try store.readRecords() {
                        try store.restore(record, log: { collector.add($0) })
                    }
                }
                return .success(())
            } catch {
                collector.add("[Err] \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        records = IconThemeStore.shared.loadRecords()
        switch result {
        case .success:
            offerRespring = true
            if originalLayout {
                alertMessage = L("All custom icons removed and original layout restored. Refresh SpringBoard to apply.")
            } else {
                alertMessage = L("Custom icons removed. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            offerRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }
}


func L(_ value: String) -> String { PlugLocalization.string(value) }

final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private let tag: String

    init(tag: String = "plug") { self.tag = tag }

    func add(_ line: String) {
        lock.lock(); lines.append(line); lock.unlock()
        NSLog("[Plug] %@", line)
        LogCenter.shared.append("[\(tag)] \(line)")
    }

    var snapshot: [String] {
        lock.lock(); defer { lock.unlock() }
        return lines
    }
}

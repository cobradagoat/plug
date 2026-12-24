// Local OTA installer: serves a signed IPA + manifest and opens itms-services.
// HTTPS uses a bundled local certificate (Plug Local OTA CA); a small HTTP
// helper serves the CA trust profile and install redirect page.
import Foundation
import UIKit
import Network
import Security
import Combine

final class OTAInstaller: ObservableObject {
    static let shared = OTAInstaller()

    @Published var active = false
    @Published var status = ""
    @Published var lastError: String?
    @Published var helperURL: URL?
    @Published var helperRunning = false
    @Published var useHTTPS = true

    private let queue = DispatchQueue(label: "com.c0br4.plug.ota")
    private let fm = FileManager.default
    private let keepAlive = KeepAlive()
    private var mainListener: NWListener?
    private var helperListener: NWListener?
    private var mainPort: UInt16 = 0
    private var helperPort: UInt16 = 0
    private var mainScheme = "https"
    private var mainHost = "localhost"
    private var manifestHost = "localhost"
    private var appName = "App"
    private var bundleID = ""
    private var version = "1.0"
    private var ipaURL: URL?
    private var iconData: Data?
    private var fallbackIconData: Data?
    private var installURL: String = ""
    private var timeoutWork: DispatchWorkItem?
    private var caProfileData: Data?
    private var fontProfileData: Data?
    private var pendingFontOpen = false
    private var pendingCAOpen = false

    private init() {}

    // MARK: Start / stop

    func start(signedIPA: URL, appName: String, bundleID: String, version: String, iconData: Data?, useHTTPS: Bool) {
        stop(keepHelper: true)
        self.ipaURL = signedIPA
        self.appName = appName
        self.bundleID = bundleID
        self.version = version
        self.iconData = iconData
        self.useHTTPS = useHTTPS
        self.lastError = nil
        self.active = true
        self.fallbackIconData = Self.makeFallbackIcon()
        self.status = "Starting local installer…"
        startHelperIfNeeded()
        startMainListener(attempts: 0)
        keepAlive.startAudio()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.active else { return }
            self.status = "Install server timed out. Tap Install again."
            self.active = false
            self.keepAlive.stopAll()
            self.stopListeners()
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 600, execute: work)
    }

    func stop(keepHelper: Bool = false) {
        timeoutWork?.cancel()
        timeoutWork = nil
        keepAlive.stopAll()
        stopListeners()
        active = false
        status = ""
        if !keepHelper { stopHelper() }
    }

    private func stopListeners() {
        mainListener?.cancel()
        mainListener = nil
    }

    private func stopHelper() {
        helperListener?.cancel()
        helperListener = nil
        helperRunning = false
        helperURL = nil
    }

    // MARK: Trust profile

    func installTrustProfile() {
        pendingCAOpen = true
        pendingFontOpen = false
        startHelperIfNeeded()
        if helperRunning {
            openTrustProfile()
        } else {
            status = "Starting local profile server…"
        }
    }

    private func openTrustProfile() {
        pendingCAOpen = false
        guard helperRunning, let url = helperURL?.appendingPathComponent("ca.mobileconfig") else {
            status = "Could not start the local profile server."
            return
        }
        UIApplication.shared.open(url)
        status = "Safari opened the CA profile. In Settings › Profile Downloaded install it, then enable “Plug Local OTA CA” in Settings › General › About › Certificate Trust Settings."
    }

    func installFontProfile(_ data: Data) {
        fontProfileData = data
        pendingFontOpen = true
        pendingCAOpen = false
        status = "Starting local profile server…"
        startHelperIfNeeded()
        if helperRunning { openFontProfile() }
    }

    private func openFontProfile() {
        pendingFontOpen = false
        guard helperRunning, let url = helperURL?.appendingPathComponent("font.mobileconfig") else {
            status = "Could not start the local profile server."
            return
        }
        UIApplication.shared.open(url)
        status = "Safari opened the font profile. Install it from Settings › Profile Downloaded."
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) { [weak self] in
            guard let self, !self.active else { return }
            self.stopHelper()
        }
    }

    private func flushPendingProfileOpen() {
        if pendingFontOpen { openFontProfile() }
        else if pendingCAOpen { openTrustProfile() }
    }

    private func startHelperIfNeeded() {
        if helperListener != nil { return }
        startHelperListener(attempts: 0)
    }

    private func startHelperListener(attempts: Int) {
        guard attempts < 12 else {
            DispatchQueue.main.async { self.status = "Could not bind local helper port." }
            return
        }
        let port = UInt16.random(in: 41000...43000)
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!) else {
            startHelperListener(attempts: attempts + 1)
            return
        }
        helperListener = listener
        helperPort = port
        listener.newConnectionHandler = { [weak self] connection in
            self?.handleHelper(connection)
        }
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.helperRunning = true
                    self.helperURL = URL(string: "http://127.0.0.1:\(port)/")
                    self.flushPendingProfileOpen()
                }
            case .failed, .cancelled:
                DispatchQueue.main.async {
                    guard let self, self.helperListener === listener else { return }
                    self.helperListeningFailed(listener, attempts: attempts)
                }
            default:
                break
            }
        }
        listener.start(queue: queue)
    }

    private func helperListeningFailed(_ listener: NWListener, attempts: Int) {
        guard helperListener === listener else { return }
        helperListener = nil
        helperRunning = false
        helperURL = nil
        startHelperListener(attempts: attempts + 1)
    }

    // MARK: Main listener

    private func startMainListener(attempts: Int) {
        guard attempts < 12 else {
            lastError = "Could not bind a local port for installation."
            status = lastError ?? ""
            active = false
            return
        }
        let port = UInt16.random(in: 44000...60000)
        let params: NWParameters
        if useHTTPS {
            guard let identity = Self.loadServerIdentity() else {
                lastError = "Local TLS identity is missing from the app bundle."
                status = lastError ?? ""
                active = false
                return
            }
            let tls = NWProtocolTLS.Options()
            sec_protocol_options_set_local_identity(tls.securityProtocolOptions, identity)
            params = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        } else {
            params = NWParameters.tcp
        }
        params.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!) else {
            startMainListener(attempts: attempts + 1)
            return
        }
        mainListener = listener
        mainPort = port
        mainScheme = useHTTPS ? "https" : "http"
        mainHost = useHTTPS ? "localhost" : "127.0.0.1"
        manifestHost = mainHost
        listener.newConnectionHandler = { [weak self] connection in
            self?.handleMain(connection)
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.queue.async {
                    self.launchInstall()
                }
            case .failed, .cancelled:
                DispatchQueue.main.async {
                    guard self.mainListener === listener else { return }
                    self.mainListener = nil
                    if self.active {
                        self.startMainListener(attempts: attempts + 1)
                    }
                }
            default:
                break
            }
        }
        listener.start(queue: queue)
    }

    private func launchInstall() {
        let manifest = "\(mainScheme)://\(manifestHost):\(mainPort)/manifest.plist"
        let encoded = manifest.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? manifest
        installURL = "itms-services://?action=download-manifest&url=\(encoded)"
        DispatchQueue.main.async {
            guard let target = URL(string: self.installURL) else { return }
            self.status = "Tap Install when iOS asks. Keep Plug open while the IPA downloads."
            UIApplication.shared.open(target, options: [:]) { success in
                if !success, let base = self.helperURL?.absoluteString,
                   let helper = URL(string: "\(base)install?manifest=\(encoded)") {
                    UIApplication.shared.open(helper)
                }
            }
        }
    }

    // MARK: HTTP handling

    private func handleMain(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func handleHelper(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            let headerEnd = buf.range(of: Data("\r\n\r\n".utf8))
            if headerEnd != nil || isComplete || error != nil || buf.count > 64 * 1024 {
                let headerData = headerEnd.map { Data(buf[..<$0.lowerBound]) } ?? buf
                let text = String(data: headerData, encoding: .utf8) ?? ""
                let firstLine = text.components(separatedBy: "\r\n").first ?? ""
                let parts = firstLine.components(separatedBy: " ")
                let rawPath = parts.count > 1 ? parts[1] : "/"
                let path = rawPath.components(separatedBy: "?").first ?? rawPath
                self.route(connection, path: path, query: rawPath)
            } else {
                self.receive(connection, buffer: buf)
            }
        }
    }

    private func route(_ connection: NWConnection, path: String, query: String) {
        if path == "/manifest.plist" {
            guard let ipa = ipaURL, fm.fileExists(atPath: ipa.path) else {
                respond(connection, status: "404 Not Found", contentType: "text/plain", body: Data("No IPA".utf8))
                return
            }
            let manifest = makeManifest()
            respond(connection, status: "200 OK", contentType: "text/xml", body: manifest)
        } else if path == "/app.ipa" {
            guard let ipa = ipaURL else {
                respond(connection, status: "404 Not Found", contentType: "text/plain", body: Data())
                return
            }
            streamFile(connection, url: ipa)
        } else if path == "/icon57.png" || path == "/icon512.png" || path == "/icon.png" {
            respond(connection, status: "200 OK", contentType: "image/png", body: iconData ?? fallbackIconData ?? Data())
        } else if path == "/ca.mobileconfig" {
            respond(connection, status: "200 OK", contentType: "application/x-apple-aspen-config",
                    body: makeCAProfile(), extraHeaders: ["Content-Disposition": "attachment; filename=\"PlugOTA.mobileconfig\""])
        } else if path == "/font.mobileconfig" {
            respond(connection, status: "200 OK", contentType: "application/x-apple-aspen-config",
                    body: fontProfileData ?? Data(), extraHeaders: ["Content-Disposition": "attachment; filename=\"PlugFont.mobileconfig\""])
        } else if path == "/install" {
            let html = installPageHTML()
            respond(connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(html.utf8))
        } else {
            respond(connection, status: "404 Not Found", contentType: "text/plain", body: Data("Not found".utf8))
        }
    }

    private func respond(_ connection: NWConnection, status: String, contentType: String, body: Data, extraHeaders: [String: String] = [:]) {
        var headers = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\n"
        for (k, v) in extraHeaders { headers += "\(k): \(v)\r\n" }
        headers += "\r\n"
        connection.send(content: Data(headers.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
    }

    private func streamFile(_ connection: NWConnection, url: URL) {
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let size = (attrs[.size] as? NSNumber)?.int64Value,
              let handle = try? FileHandle(forReadingFrom: url) else {
            respond(connection, status: "404 Not Found", contentType: "text/plain", body: Data())
            return
        }
        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: \(size)\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n"
        connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else { try? handle.close(); connection.cancel(); return }
            self.streamChunk(connection, handle: handle)
        })
    }

    private func streamChunk(_ connection: NWConnection, handle: FileHandle) {
        let chunk: Data
        do {
            guard let data = try handle.read(upToCount: 128 * 1024) else {
                try? handle.close()
                connection.cancel()
                return
            }
            if data.isEmpty {
                try? handle.close()
                connection.cancel()
                return
            }
            chunk = data
        } catch {
            try? handle.close()
            connection.cancel()
            return
        }
        connection.send(content: chunk, completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else { try? handle.close(); connection.cancel(); return }
            self.queue.async { self.streamChunk(connection, handle: handle) }
        })
    }

    private func makeManifest() -> Data {
        let base = "\(mainScheme)://\(manifestHost):\(mainPort)"
        let dict: [String: Any] = [
            "items": [[
                "assets": [
                    ["kind": "software-package", "url": "\(base)/app.ipa"],
                    ["kind": "display-image", "url": "\(base)/icon57.png"],
                    ["kind": "full-size-image", "url": "\(base)/icon512.png"],
                ],
                "metadata": [
                    "bundle-identifier": bundleID,
                    "bundle-version": version,
                    "kind": "software",
                    "title": appName,
                ],
            ]],
        ]
        return (try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)) ?? Data()
    }

    private func installPageHTML() -> String {
        let link = installURL.replacingOccurrences(of: "\"", with: "\\\"")
        return """
        <!doctype html><html><head><meta name="viewport" content="width=device-width"><title>Install \(appName)</title></head>
        <body style="font-family:-apple-system;padding:32px;text-align:center;background:#000;color:#fff">
        <h2>\(appName)</h2><p>Opening the installer…</p>
        <p><a style="color:#0a84ff" href="\(link)">Tap here if nothing happens</a></p>
        <script>window.location.href = "\(link)";</script></body></html>
        """
    }

    private func makeCAProfile() -> Data {
        if let cached = caProfileData { return cached }
        guard let caURL = Bundle.main.url(forResource: "ota-ca", withExtension: "cer"),
              let caData = try? Data(contentsOf: caURL) else { return Data() }
        let certUUID = UUID().uuidString
        let profileUUID = UUID().uuidString
        let payload: [String: Any] = [
            "PayloadCertificateFileName": "PlugLocalOTA.cer",
            "PayloadContent": caData,
            "PayloadDescription": "Installs the Plug Local OTA root certificate used for local sideload installation.",
            "PayloadDisplayName": "Plug Local OTA CA",
            "PayloadIdentifier": "com.c0br4.plug.otaca.cert",
            "PayloadType": "com.apple.security.root",
            "PayloadUUID": certUUID,
            "PayloadVersion": 1,
        ]
        let profile: [String: Any] = [
            "PayloadContent": [payload],
            "PayloadDescription": "Local code-signing/OTA trust certificate for Plug sideloading.",
            "PayloadDisplayName": "Plug Local OTA CA",
            "PayloadIdentifier": "com.c0br4.plug.otaca",
            "PayloadOrganization": "Plug",
            "PayloadRemovalDisallowed": false,
            "PayloadType": "Configuration",
            "PayloadUUID": profileUUID,
            "PayloadVersion": 1,
        ]
        let data = (try? PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)) ?? Data()
        caProfileData = data
        return data
    }

    private static func loadServerIdentity() -> sec_identity_t? {
        guard let url = Bundle.main.url(forResource: "ota-server", withExtension: "p12"),
              let data = try? Data(contentsOf: url) else { return nil }
        var items: CFArray?
        let options: [String: Any] = [kSecImportExportPassphrase as String: "plugota"]
        guard SecPKCS12Import(data as CFData, options as CFDictionary, &items) == errSecSuccess,
              let array = items as? [[String: Any]],
              let first = array.first,
              let identity = first[kSecImportItemIdentity as String] else { return nil }
        return sec_identity_create(identity as! SecIdentity)
    }

    private static func makeFallbackIcon() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512))
        let image = renderer.image { ctx in
            UIColor(red: 0.04, green: 0.52, blue: 1.0, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            let text = "P" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 300, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            let size = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (512 - size.width) / 2, y: (512 - size.height) / 2), withAttributes: attrs)
        }
        return image.pngData() ?? Data()
    }
}

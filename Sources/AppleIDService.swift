// Built-in Apple ID sign-in (GSA SRP + Apple Developer Services) for sideloading.
// Credentials are only stored in the Keychain; the Apple ID password is kept in
// memory for the duration of a 2FA sign-in and never written to disk.
import Foundation
import UIKit
import Darwin
import Security
import RorkSign

struct AppleAnisette: Codable, Equatable {
    var machineID: String
    var oneTimePassword: String
    var localUserID: String
    var routingInfo: String
    var deviceUniqueIdentifier: String
    var deviceSerialNumber: String
    var deviceDescription: String
    var clientTime: String
    var locale: String
    var timeZone: String
}

struct AppleIDSession: Codable, Equatable {
    var appleID: String
    var dsid: String
    var authToken: String
    var anisette: AppleAnisette
    var xcodeVersion: String
    var teamID: String
    var teamName: String
    var personName: String
    var isFreeTeam: Bool
    var createdAt: Date
}

enum AppleIDAuthOutcome {
    case signedIn(AppleIDSession)
    case twoFactorRequired(method: String)
}

enum AppleIDError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

final class AppleIDService {
    static let shared = AppleIDService()
    static let defaultAnisetteServer = "https://ani.sidestore.io/"
    private static let sessionAccount = "apple.session"
    private static let appName = "com.apple.gs.xcode.auth"
    private static let clientID = "XABBG36SBA"
    private static let protocolVersion = "QH65B2"
    private static let xcodeVersion = "16.0"
    private static let baseURL = URL(string: "https://developerservices2.apple.com/services/\(AppleIDService.protocolVersion)/")!
    private static let servicesBaseURL = URL(string: "https://developerservices2.apple.com/services/v1/")!

    private var pendingAppleID: String?
    private var pendingPassword: String?
    private var pendingServer: String?
    private var pendingDSID: String?
    private var pendingIDMSToken: String?
    private var pendingMethod: String?
    private let lock = NSLock()

    private init() {}

    // MARK: Session persistence

    func savedSession() -> AppleIDSession? {
        guard let data = SideloadKeychain.get(Self.sessionAccount) else { return nil }
        return try? JSONDecoder().decode(AppleIDSession.self, from: data)
    }

    private func saveSession(_ session: AppleIDSession) {
        if let data = try? JSONEncoder().encode(session) {
            SideloadKeychain.set(data, account: Self.sessionAccount)
        }
    }

    func signOut() {
        SideloadKeychain.delete(Self.sessionAccount)
        clearPending()
    }

    private func clearPending() {
        lock.lock()
        pendingAppleID = nil
        pendingPassword = nil
        pendingServer = nil
        pendingDSID = nil
        pendingIDMSToken = nil
        pendingMethod = nil
        lock.unlock()
    }

    // MARK: Anisette

    func fetchAnisette(server: String = AppleIDService.defaultAnisetteServer) async throws -> AppleAnisette {
        let trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed.isEmpty ? Self.defaultAnisetteServer : trimmed) else {
            throw AppleIDError.message("Invalid anisette server URL.")
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("SideStore/0.6.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppleIDError.message("Anisette server returned HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0).")
        }
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppleIDError.message("Anisette server returned an unreadable response.")
        }
        guard let machineID = dict["X-Apple-I-MD-M"] as? String,
              let otp = dict["X-Apple-I-MD"] as? String,
              let localUser = dict["X-Apple-I-MD-LU"] as? String,
              let routing = dict["X-Apple-I-MD-RINFO"] as? String,
              let deviceID = dict["X-Mme-Device-Id"] as? String,
              let clientTime = dict["X-Apple-I-Client-Time"] as? String else {
            throw AppleIDError.message("Anisette server response is missing GSA fields.")
        }
        return AppleAnisette(
            machineID: machineID, oneTimePassword: otp, localUserID: localUser,
            routingInfo: routing, deviceUniqueIdentifier: deviceID,
            deviceSerialNumber: dict["X-Apple-I-SRL-NO"] as? String ?? "0",
            deviceDescription: dict["X-MMe-Client-Info"] as? String ?? "<iPhone> <iOS;27.0> <com.apple.AuthKit/1 (com.apple.akd/1.0)>",
            clientTime: clientTime,
            locale: (dict["X-Apple-Locale"] as? String ?? "en_US").components(separatedBy: "@").first ?? "en_US",
            timeZone: dict["X-Apple-I-TimeZone"] as? String ?? "GMT"
        )
    }

    // MARK: GSA request plumbing

    private func clientDictionary(_ a: AppleAnisette) -> [String: Any] {
        [
            "bootstrap": true,
            "icscrec": true,
            "pbe": false,
            "prkgen": true,
            "svct": "iCloud",
            "loc": a.locale,
            "X-Apple-Locale": a.locale,
            "X-Apple-I-MD": a.oneTimePassword,
            "X-Apple-I-MD-M": a.machineID,
            "X-Mme-Device-Id": a.deviceUniqueIdentifier,
            "X-Apple-I-MD-LU": a.localUserID,
            "X-Apple-I-MD-RINFO": a.routingInfo,
            "X-Apple-I-SRL-NO": a.deviceSerialNumber,
            "X-Apple-I-Client-Time": ISO8601DateFormatter().string(from: Date()),
            "X-Apple-I-TimeZone": a.timeZone,
        ]
    }

    private func gsaRequest(request: [String: Any], anisette: AppleAnisette) async throws -> [String: Any] {
        let payload: [String: Any] = ["Header": ["Version": "1.0.1"], "Request": request]
        let body = try PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0)
        var urlRequest = URLRequest(url: URL(string: "https://gsa.apple.com/grandslam/GsService2")!, timeoutInterval: 30)
        urlRequest.httpMethod = "POST"
        urlRequest.httpBody = body
        urlRequest.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(anisette.deviceDescription, forHTTPHeaderField: "X-MMe-Client-Info")
        urlRequest.setValue("*/*", forHTTPHeaderField: "Accept")
        urlRequest.setValue("AuthKit/1 (Macintosh; OS X 26.5.2) (com.apple.dt.Xcode/26.0)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppleIDError.message("Apple ID service returned HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0).")
        }
        guard let root = parsePlistOrJSON(data) else {
            throw AppleIDError.message("Apple ID service returned an unreadable response.")
        }
        let inner = (root["Response"] as? [String: Any]) ?? (root["response"] as? [String: Any]) ?? root
        let status = (inner["Status"] as? [String: Any]) ?? (root["Status"] as? [String: Any]) ?? [:]
        let code = (status["ec"] as? NSNumber)?.intValue ?? (status["ec"] as? Int) ?? 0
        if code != 0 {
            let message = status["em"] as? String ?? "Apple ID error (\(code))"
            switch code {
            case -20101, -22406: throw AppleIDError.message("Incorrect Apple ID or password.")
            case -22421: throw AppleIDError.message("Anisette validation failed. Try another anisette server.")
            default: throw AppleIDError.message("\(message) (\(code))")
            }
        }
        return inner
    }

    // MARK: Sign in + 2FA

    func signIn(appleID: String, password: String, anisetteServer: String) async throws -> AppleIDAuthOutcome {
        clearPending()
        let sanitized = appleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !sanitized.isEmpty, !password.isEmpty else {
            throw AppleIDError.message("Enter your Apple ID and password.")
        }
        let anisette = try await fetchAnisette(server: anisetteServer)
        let srp = AppleSRP.start(username: sanitized)
        let cpd = clientDictionary(anisette)

        let initParams: [String: Any] = [
            "A2k": srp.AData, "cpd": cpd, "ps": ["s2k", "s2k_fo"], "o": "init", "u": sanitized,
        ]
        let initResp = try await gsaRequest(request: initParams, anisette: anisette)
        guard let c = initResp["c"] as? String,
              let salt = initResp["s"] as? Data,
              let serverB = initResp["B"] as? Data else {
            throw AppleIDError.message("Apple ID handshake failed (missing server challenge).")
        }
        let iterations = (initResp["i"] as? NSNumber)?.intValue ?? (initResp["i"] as? Int) ?? 0
        guard iterations > 0 else { throw AppleIDError.message("Apple ID handshake returned invalid iteration count.") }
        let sp = initResp["sp"] as? String
        let challenge = try AppleSRP.processChallenge(
            state: srp, password: password, salt: salt, iterations: iterations,
            isHex: sp == "s2k_fo", serverPublicKey: serverB
        )

        let completeParams: [String: Any] = [
            "c": c, "cpd": cpd, "M1": challenge.m1, "o": "complete", "u": sanitized,
        ]
        let completeResp = try await gsaRequest(request: completeParams, anisette: anisette)
        guard let serverM2 = completeResp["M2"] as? Data,
              let spd = completeResp["spd"] as? Data,
              let status = completeResp["Status"] as? [String: Any] else {
            throw AppleIDError.message("Apple ID handshake failed (missing server proof).")
        }
        guard constantTimeEqual(serverM2, challenge.m2) else {
            throw AppleIDError.message("Apple server proof could not be verified.")
        }

        let cbcKey = SideloadCrypto.hmacSHA256(key: challenge.sessionKey, strings: ["extra data key:"])
        let cbcIV = SideloadCrypto.hmacSHA256(key: challenge.sessionKey, strings: ["extra data iv:"])
        guard let decrypted = SideloadCrypto.aesCBCDecrypt(key: cbcKey, iv: cbcIV, ciphertext: spd),
              let decryptedDict = parsePlistOrJSON(decrypted) else {
            throw AppleIDError.message("Could not decrypt Apple ID response.")
        }
        guard let dsid = stringValue(decryptedDict["adsid"]) ?? stringValue(decryptedDict["dsid"]),
              let idmsToken = (decryptedDict["GsIdmsToken"] as? String) ?? (decryptedDict["idmsToken"] as? String) else {
            throw AppleIDError.message("Apple ID response is missing account tokens.")
        }

        let authType = status["au"] as? String
        if authType == "trustedDeviceSecondaryAuth" || authType == "secondaryAuth" {
            lock.lock()
            pendingAppleID = sanitized
            pendingPassword = password
            pendingServer = anisetteServer
            pendingDSID = dsid
            pendingIDMSToken = idmsToken
            pendingMethod = authType == "secondaryAuth" ? "sms" : "trustedDevice"
            lock.unlock()
            try await requestTwoFactorCode(dsid: dsid, idmsToken: idmsToken, anisette: anisette, method: authType == "secondaryAuth" ? "sms" : "trustedDevice")
            return .twoFactorRequired(method: authType == "secondaryAuth" ? "sms" : "trustedDevice")
        }

        guard let sessionKeyData = decryptedDict["sk"] as? Data,
              let tokenC = decryptedDict["c"] as? Data else {
            throw AppleIDError.message("Apple ID response is missing the app token seed.")
        }
        let checksum = SideloadCrypto.hmacSHA256(key: challenge.sessionKey, strings: ["apptokens", dsid, Self.appName])
        let tokenParams: [String: Any] = [
            "app": [Self.appName], "c": tokenC, "checksum": checksum, "cpd": cpd,
            "o": "apptokens", "t": idmsToken, "u": dsid,
        ]
        let tokenResp = try await gsaRequest(request: tokenParams, anisette: anisette)
        guard let et = tokenResp["et"] as? Data,
              let tokenData = SideloadCrypto.aesGCMDecryptApple(key: sessionKeyData, payload: et),
              let tokenDict = parsePlistOrJSON(tokenData),
              let appTokens = tokenDict["t"] as? [String: Any],
              let appToken = appTokens[Self.appName] as? [String: Any],
              let authToken = appToken["token"] as? String else {
            throw AppleIDError.message("Could not obtain an Xcode developer token for this Apple ID.")
        }

        var session = AppleIDSession(
            appleID: sanitized, dsid: dsid, authToken: authToken, anisette: anisette,
            xcodeVersion: Self.xcodeVersion, teamID: "", teamName: "", personName: "",
            isFreeTeam: false, createdAt: Date()
        )
        session = try await loadAccountAndTeam(session: session)
        saveSession(session)
        clearPending()
        return .signedIn(session)
    }

    func verifyTwoFactor(code: String) async throws -> AppleIDAuthOutcome {
        lock.lock()
        let appleID = pendingAppleID
        let password = pendingPassword
        let server = pendingServer
        let dsid = pendingDSID
        let idmsToken = pendingIDMSToken
        let method = pendingMethod
        lock.unlock()
        guard let appleID, let password, let server, let dsid, let idmsToken, let method else {
            throw AppleIDError.message("No two-factor sign-in is pending. Start again.")
        }
        let anisette = try await fetchAnisette(server: server)
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AppleIDError.message("Enter the verification code.") }

        if method == "trustedDevice" {
            var request = twoFactorRequest(
                url: URL(string: "https://gsa.apple.com/grandslam/GsService2/validate")!,
                dsid: dsid, idmsToken: idmsToken, anisette: anisette
            )
            request.setValue(trimmed, forHTTPHeaderField: "security-code")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let dict = parsePlistOrJSON(data) else {
                throw AppleIDError.message("Could not verify the code (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)).")
            }
            let ec = (dict["ec"] as? NSNumber)?.intValue ?? (dict["ec"] as? Int) ?? 0
            if ec != 0 {
                let em = dict["em"] as? String ?? "Incorrect verification code."
                throw AppleIDError.message("\(em) (\(ec))")
            }
        } else {
            var request = twoFactorRequest(
                url: URL(string: "https://gsa.apple.com/auth/verify/phone/securitycode?referrer=/auth/verify/phone/put")!,
                dsid: dsid, idmsToken: idmsToken, anisette: anisette
            )
            request.httpMethod = "POST"
            let body: [String: Any] = [
                "securityCode.code": trimmed,
                "serverInfo": ["mode": "sms", "phoneNumber.id": "1"],
            ]
            request.httpBody = try PropertyListSerialization.data(fromPropertyList: body, format: .xml, options: 0)
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.allHeaderFields.keys.contains(where: { ($0 as? String)?.caseInsensitiveCompare("X-Apple-PE-Token") == .orderedSame }) else {
                throw AppleIDError.message("Incorrect verification code.")
            }
        }
        clearPending()
        return try await signIn(appleID: appleID, password: password, anisetteServer: server)
    }

    private func requestTwoFactorCode(dsid: String, idmsToken: String, anisette: AppleAnisette, method: String) async throws {
        if method == "trustedDevice" {
            let request = twoFactorRequest(
                url: URL(string: "https://gsa.apple.com/auth/verify/trusteddevice")!,
                dsid: dsid, idmsToken: idmsToken, anisette: anisette
            )
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw AppleIDError.message("Could not send the trusted-device verification prompt.")
            }
        } else {
            var request = twoFactorRequest(
                url: URL(string: "https://gsa.apple.com/auth/verify/phone/put?mode=sms")!,
                dsid: dsid, idmsToken: idmsToken, anisette: anisette
            )
            request.httpMethod = "POST"
            let body: [String: Any] = ["serverInfo": ["phoneNumber.id": "1"]]
            request.httpBody = try PropertyListSerialization.data(fromPropertyList: body, format: .xml, options: 0)
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw AppleIDError.message("Could not request an SMS verification code.")
            }
        }
    }

    private func twoFactorRequest(url: URL, dsid: String, idmsToken: String, anisette: AppleAnisette) -> URLRequest {
        let identityToken = Data("\(dsid):\(idmsToken)".utf8).base64EncodedString()
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("application/x-buddyml", forHTTPHeaderField: "Accept")
        request.setValue("en-us", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/x-plist", forHTTPHeaderField: "Content-Type")
        request.setValue("Xcode", forHTTPHeaderField: "User-Agent")
        request.setValue("com.apple.gs.xcode.auth", forHTTPHeaderField: "X-Apple-App-Info")
        request.setValue(Self.xcodeVersion, forHTTPHeaderField: "X-Xcode-Version")
        request.setValue(identityToken, forHTTPHeaderField: "X-Apple-Identity-Token")
        request.setValue(anisette.machineID, forHTTPHeaderField: "X-Apple-I-MD-M")
        request.setValue(anisette.oneTimePassword, forHTTPHeaderField: "X-Apple-I-MD")
        request.setValue(anisette.localUserID, forHTTPHeaderField: "X-Apple-I-MD-LU")
        request.setValue(anisette.routingInfo, forHTTPHeaderField: "X-Apple-I-MD-RINFO")
        request.setValue(anisette.deviceUniqueIdentifier, forHTTPHeaderField: "X-Mme-Device-Id")
        request.setValue(anisette.deviceDescription, forHTTPHeaderField: "X-MMe-Client-Info")
        request.setValue(ISO8601DateFormatter().string(from: Date()), forHTTPHeaderField: "X-Apple-I-Client-Time")
        request.setValue(anisette.locale, forHTTPHeaderField: "X-Apple-Locale")
        request.setValue(anisette.timeZone, forHTTPHeaderField: "X-Apple-I-TimeZone")
        return request
    }

    // MARK: Developer API

    private func developerHeaders(session: AppleIDSession, json: Bool = false) -> [String: String] {
        let a = session.anisette
        return [
            "Content-Type": json ? "application/json" : "text/x-xml-plist",
            "User-Agent": "Xcode",
            "Accept": json ? "application/json" : "text/x-xml-plist",
            "Accept-Language": "en-us",
            "X-Apple-App-Info": "com.apple.gs.xcode.auth",
            "X-Xcode-Version": session.xcodeVersion,
            "X-Apple-I-Identity-Id": session.dsid,
            "X-Apple-GS-Token": session.authToken,
            "X-Apple-I-MD-M": a.machineID,
            "X-Apple-I-MD": a.oneTimePassword,
            "X-Apple-I-MD-LU": a.localUserID,
            "X-Apple-I-MD-RINFO": a.routingInfo,
            "X-Mme-Device-Id": a.deviceUniqueIdentifier,
            "X-MMe-Client-Info": a.deviceDescription,
            "X-Apple-I-Client-Time": ISO8601DateFormatter().string(from: Date()),
            "X-Apple-Locale": a.locale,
            "X-Apple-I-Locale": a.locale,
            "X-Apple-I-TimeZone": a.timeZone,
        ]
    }

    private func developerRequest(
        base: URL = AppleIDService.baseURL,
        path: String,
        parameters: [String: Any] = [:],
        teamID: String?,
        session: AppleIDSession
    ) async throws -> [String: Any] {
        var allParams: [String: Any] = [
            "clientId": Self.clientID,
            "protocolVersion": Self.protocolVersion,
            "requestId": UUID().uuidString.uppercased(),
        ]
        if let teamID { allParams["teamId"] = teamID }
        for (k, v) in parameters { allParams[k] = v }
        let body = try PropertyListSerialization.data(fromPropertyList: allParams, format: .xml, options: 0)
        let baseString = base.absoluteString.hasSuffix("/") ? base.absoluteString : base.absoluteString + "/"
        guard let url = URL(string: baseString + path + "?clientId=\(Self.clientID)") else {
            throw AppleIDError.message("Invalid Developer Services URL.")
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.httpBody = body
        for (key, value) in developerHeaders(session: session) { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppleIDError.message("Developer Services returned HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0).")
        }
        guard let dict = parsePlistOrJSON(data) else {
            throw AppleIDError.message("Developer Services returned an unreadable response.")
        }
        let code = (dict["resultCode"] as? NSNumber)?.intValue ?? (dict["resultCode"] as? Int) ?? 0
        if code != 0 {
            let message = (dict["userString"] as? String) ?? (dict["resultString"] as? String) ?? "Developer Services error"
            switch code {
            case 7460: throw AppleIDError.message("Certificate limit reached for this Apple ID. Revoke an old development certificate in your Apple Developer account, then try again.")
            case 9120: throw AppleIDError.message("App ID limit reached for this Apple ID (free accounts allow a limited number of App IDs per week).")
            case 9401: throw AppleIDError.message("That bundle identifier is already registered to another team.")
            case 9412: throw AppleIDError.message("That bundle identifier is not valid for Apple Developer Services.")
            case 35: throw AppleIDError.message("\(message) (35)")
            default:
                if code == -20101 || code == -22406 || code == 1100 { throw AppleIDError.message("Apple ID session expired. Sign in again.") }
                throw AppleIDError.message("\(message) (\(code))")
            }
        }
        return dict
    }

    private func loadAccountAndTeam(session: AppleIDSession) async throws -> AppleIDSession {
        var updated = session
        let account = try await developerRequest(path: "viewDeveloper.action", teamID: nil, session: updated)
        if let dev = account["developer"] as? [String: Any] {
            let first = dev["firstName"] as? String ?? dev["dsFirstName"] as? String ?? ""
            let last = dev["lastName"] as? String ?? dev["dsLastName"] as? String ?? ""
            updated.personName = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        }
        let teamsResp = try await developerRequest(path: "listTeams.action", teamID: nil, session: updated)
        guard let teams = teamsResp["teams"] as? [[String: Any]],
              let team = teams.first(where: { ($0["teamId"] as? String)?.isEmpty == false }) else {
            throw AppleIDError.message("This Apple ID is not enrolled in an Apple Developer team.")
        }
        updated.teamID = team["teamId"] as? String ?? ""
        updated.teamName = team["name"] as? String ?? updated.teamID
        let type = (team["type"] as? String ?? "").lowercased()
        var free = type.contains("free")
        if !free, type.contains("individual") || type.contains("personal") {
            if let memberships = team["memberships"] as? [[String: Any]],
               memberships.contains(where: { (($0["name"] as? String) ?? "").lowercased().contains("free") }) {
                free = true
            }
        }
        updated.isFreeTeam = free
        return updated
    }

    // MARK: Apple ID signing identity + profile

    static func currentUDID() -> String? {
        // 1) Pairing file (RPPairing) usually carries the device UDID.
        let pairingPath = PairingController.pairingFileURL.path
        if let data = try? Data(contentsOf: URL(fileURLWithPath: pairingPath)),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) {
            if let found = findUDID(in: plist) { return found }
        }
        // 2) MobileGestalt fallback.
        if let handle = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_LAZY),
           let sym = dlsym(handle, "MGGetStringAnswer") {
            typealias MGGetStringAnswer = @convention(c) (CFString) -> Unmanaged<CFString>?
            let fn = unsafeBitCast(sym, to: MGGetStringAnswer.self)
            if let result = fn("UniqueDeviceID" as CFString) {
                let value = result.takeRetainedValue() as String
                if value.count >= 8 { return value }
            }
        }
        // 3) identifierForVendor is not a UDID, so do not fall back to it.
        return nil
    }

    private static func findUDID(in value: Any) -> String? {
        if let dict = value as? [String: Any] {
            for (key, val) in dict {
                let lower = key.lowercased()
                if lower == "udid" || lower == "uniquedeviceid" || lower == "unique_device_id" {
                    if let s = val as? String {
                        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.count >= 8 { return trimmed }
                    }
                }
            }
            for val in dict.values {
                if let found = findUDID(in: val) { return found }
            }
        } else if let array = value as? [Any] {
            for val in array {
                if let found = findUDID(in: val) { return found }
            }
        }
        return nil
    }

    private func ensureDeviceRegistered(session: AppleIDSession, udid: String) async throws {
        let list = try await developerRequest(path: "ios/listDevices.action", teamID: session.teamID, session: session)
        let devices = list["devices"] as? [[String: Any]] ?? []
        if devices.contains(where: { (($0["deviceNumber"] as? String) ?? "").caseInsensitiveCompare(udid) == .orderedSame }) {
            return
        }
        let deviceName = await MainActor.run { UIDevice.current.name }
        let name = deviceName.isEmpty ? "iPhone" : deviceName
        do {
            _ = try await developerRequest(
                path: "ios/addDevice.action",
                parameters: ["deviceNumber": udid, "name": name, "DTDK_Platform": "ios"],
                teamID: session.teamID, session: session
            )
        } catch {
            // Re-check: "already exists" on Apple's side is fine.
            let retry = try await developerRequest(path: "ios/listDevices.action", teamID: session.teamID, session: session)
            let retryDevices = retry["devices"] as? [[String: Any]] ?? []
            if !retryDevices.contains(where: { (($0["deviceNumber"] as? String) ?? "").caseInsensitiveCompare(udid) == .orderedSame }) {
                throw error
            }
        }
    }

    /// Returns an Apple ID credential with a valid stored certificate/private key.
    func ensureCredential(session: AppleIDSession) async throws -> SideloadCredential {
        let store = SideloadStore.shared
        if let existing = store.credentials.first(where: { $0.kind == .appleID && $0.appleID == session.appleID }),
           let expiry = existing.certificateExpiry,
           expiry.timeIntervalSinceNow > 2 * 24 * 3600,
           SideloadKeychain.get("cred.\(existing.id.uuidString).certDER") != nil,
           SideloadKeychain.get("cred.\(existing.id.uuidString).privateKey") != nil {
            return existing
        }
        let request = try DevelopmentCertificateRequest(commonName: "Plug Sideload")
        let csr = request.pemRepresentation
        let response = try await developerRequest(
            path: "ios/submitDevelopmentCSR.action",
            parameters: ["csrContent": csr, "machineId": UUID().uuidString.uppercased(), "machineName": "Plug"],
            teamID: session.teamID, session: session
        )
        guard let certDict = response["certRequest"] as? [String: Any] else {
            throw AppleIDError.message("Apple did not return a development certificate.")
        }
        var rawCert: Data?
        if let data = certDict["certContent"] as? Data { rawCert = data }
        else if let data = certDict["certificateContent"] as? Data { rawCert = data }
        else if let b64 = certDict["certificateContent"] as? String { rawCert = Data(base64Encoded: b64) }
        else if let b64 = certDict["certContent"] as? String { rawCert = Data(base64Encoded: b64) }
        guard let certData = rawCert, let der = normalizeCertificateDER(certData) else {
            throw AppleIDError.message("Apple returned an unreadable development certificate.")
        }
        let identity = try request.makeSigningIdentity(certificateDER: der)
        let id = store.credentials.first(where: { $0.kind == .appleID && $0.appleID == session.appleID })?.id ?? UUID()
        let aux = id.uuidString
        guard SideloadKeychain.set(der, account: "cred.\(aux).certDER"),
              SideloadKeychain.set(request.privateKeyPKCS8, account: "cred.\(aux).privateKey"),
              SideloadKeychain.set(Data("Plug Sideload".utf8), account: "cred.\(aux).commonName") else {
            throw AppleIDError.message("Could not save the Apple ID certificate to Keychain.")
        }
        var credential = SideloadCredential(
            id: id, kind: .appleID,
            name: "Apple ID · \(session.personName.isEmpty ? session.appleID : session.personName)",
            teamID: session.teamID, teamName: session.teamName,
            bundlePattern: nil, certificateExpiry: identity.certificateExpirationDate,
            profileExpiry: nil, commonName: "Plug Sideload",
            appleID: session.appleID, appleIDName: session.personName, createdAt: Date()
        )
        if let old = store.credentials.first(where: { $0.id == id }) {
            credential.createdAt = old.createdAt
            credential.profileExpiry = old.profileExpiry
        }
        await MainActor.run { store.updateCredential(credential) }
        return credential
    }

    /// Creates/reuses an App ID and returns a provisioning profile for `bundleID`.
    func ensureProfile(credential: SideloadCredential, session: AppleIDSession, bundleID: String, appName: String, udid: String) async throws -> Data {
        try await ensureDeviceRegistered(session: session, udid: udid)
        let list = try await developerRequest(path: "ios/listAppIds.action", teamID: session.teamID, session: session)
        let appIDs = list["appIds"] as? [[String: Any]] ?? []
        var appID: [String: Any]?
        for entry in appIDs {
            let identifier = entry["identifier"] as? String ?? ""
            if identifier == bundleID {
                appID = entry
                break
            }
            if identifier.hasPrefix("*") || (identifier.hasSuffix("*") && bundleID.hasPrefix(String(identifier.dropLast()))) {
                appID = entry
                break
            }
        }
        if appID == nil {
            let allowed = CharacterSet.alphanumerics.union(.whitespaces)
            let name = appName.components(separatedBy: allowed.inverted).joined().trimmingCharacters(in: .whitespaces)
            let resp = try await developerRequest(
                path: "ios/addAppId.action",
                parameters: ["identifier": bundleID, "name": name.isEmpty ? "Plug App" : name],
                teamID: session.teamID, session: session
            )
            appID = resp["appId"] as? [String: Any]
        }
        guard let appIDId = appID?["appIdId"] as? String, !appIDId.isEmpty else {
            throw AppleIDError.message("Could not resolve an App ID for \(bundleID).")
        }
        let profileResp = try await developerRequest(
            path: "ios/downloadTeamProvisioningProfile.action",
            parameters: ["appIdId": appIDId, "DTDK_Platform": "ios"],
            teamID: session.teamID, session: session
        )
        guard let profileDict = profileResp["provisioningProfile"] as? [String: Any],
              let encoded = profileDict["encodedProfile"] as? Data, !encoded.isEmpty else {
            throw AppleIDError.message("Apple did not return a provisioning profile.")
        }
        let decoded = try? RorkSigner.decodeProvisioningProfile(encoded)
        let key = "cred.\(credential.id.uuidString).profile.\(bundleID)"
        SideloadKeychain.set(encoded, account: key)
        var updated = credential
        updated.profileExpiry = decoded?.expirationDate
        updated.bundlePattern = nil
        await MainActor.run { SideloadStore.shared.updateCredential(updated) }
        return encoded
    }

    // MARK: Helpers

    private func normalizeCertificateDER(_ data: Data) -> Data? {
        if let text = String(data: data, encoding: .utf8) {
            if let start = text.range(of: "-----BEGIN CERTIFICATE-----"),
               let end = text.range(of: "-----END CERTIFICATE-----") {
                let b64 = text[start.upperBound..<end.lowerBound]
                    .replacingOccurrences(of: "\n", with: "")
                    .replacingOccurrences(of: "\r", with: "")
                    .replacingOccurrences(of: " ", with: "")
                if let decoded = Data(base64Encoded: b64) { return decoded }
            }
            let compact = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if compact.count < 2048, let decoded = Data(base64Encoded: compact, options: .ignoreUnknownCharacters) {
                return decoded
            }
        }
        return data
    }

    private func parsePlistOrJSON(_ data: Data) -> [String: Any]? {
        if let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let plist = object as? [String: Any] {
            return plist
        }
        if let object = try? JSONSerialization.jsonObject(with: data, options: []),
           let json = object as? [String: Any] {
            return json
        }
        return nil
    }

    private func stringValue(_ value: Any?) -> String? {
        if let string = value as? String, !string.isEmpty { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func constantTimeEqual(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<lhs.count { diff |= lhs[i] ^ rhs[i] }
        return diff == 0
    }
}

private extension URL {
    func appendingQueryItem(_ query: String) -> URL {
        guard var components = URLComponents(url: self, resolvingAgainstBaseURL: false) else { return self }
        if let existing = components.percentEncodedQuery, !existing.isEmpty {
            components.percentEncodedQuery = existing + "&" + query
        } else {
            components.percentEncodedQuery = query
        }
        return components.url ?? self
    }
}

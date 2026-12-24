// Crypto helpers for the built-in Apple ID sign-in flow (SRP-6a, AES-CBC/GCM).
// Implemented with CryptoKit, CommonCrypto and BigUInt (MIT).
import Foundation
import CryptoKit
import CommonCrypto
import BigInt
import Security

enum SideloadCrypto {
    // MARK: Data helpers

    static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    static func sha256(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    static func hmacSHA256(key: Data, data: Data) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key))
        return Data(mac)
    }

    static func hmacSHA256(key: Data, strings: [String]) -> Data {
        var data = Data()
        for string in strings { data.append(Data(string.utf8)) }
        return hmacSHA256(key: key, data: data)
    }

    static func pbkdf2SHA256(password: Data, salt: Data, rounds: Int, length: Int = 32) -> Data {
        var out = Data(count: length)
        let status = out.withUnsafeMutableBytes { outBytes -> Int32 in
            password.withUnsafeBytes { pwdBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        pwdBytes.bindMemory(to: Int8.self).baseAddress, password.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(rounds),
                        outBytes.bindMemory(to: UInt8.self).baseAddress, length
                    )
                }
            }
        }
        return status == kCCSuccess ? out : Data()
    }

    static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    static func pad(_ data: Data, to length: Int) -> Data {
        if data.count == length { return data }
        if data.count > length { return Data(data.suffix(length)) }
        return Data(repeating: 0, count: length - data.count) + data
    }

    // MARK: AES-CBC / AES-GCM

    static func aesCBCDecrypt(key: Data, iv: Data, ciphertext: Data) -> Data? {
        guard !key.isEmpty, iv.count >= 16, !ciphertext.isEmpty else { return nil }
        var out = Data(count: ciphertext.count + kCCBlockSizeAES128)
        var outLength = 0
        let outCapacity = out.count
        let status = out.withUnsafeMutableBytes { outBytes in
            ciphertext.withUnsafeBytes { inBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, key.count,
                            ivBytes.baseAddress,
                            inBytes.baseAddress, ciphertext.count,
                            outBytes.baseAddress, outCapacity, &outLength
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return out.prefix(outLength)
    }

    private static func aesECBEncrypt(key: Data, block: Data) -> Data? {
        guard block.count == 16 else { return nil }
        var out = Data(count: kCCBlockSizeAES128)
        var outLength = 0
        let status = out.withUnsafeMutableBytes { outBytes in
            block.withUnsafeBytes { inBytes in
                key.withUnsafeBytes { keyBytes in
                    CCCrypt(
                        CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES),
                        CCOptions(kCCOptionECBMode),
                        keyBytes.baseAddress, key.count, nil,
                        inBytes.baseAddress, 16,
                        outBytes.baseAddress, kCCBlockSizeAES128, &outLength
                    )
                }
            }
        }
        guard status == kCCSuccess, outLength == 16 else { return nil }
        return out
    }

    private static func xor(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        for i in 0..<16 { out[i] = a[i] ^ b[i] }
        return out
    }

    private static func gfMultiply(_ x: [UInt8], _ y: [UInt8]) -> [UInt8] {
        var z = [UInt8](repeating: 0, count: 16)
        var v = y
        for i in 0..<128 {
            let bit = (x[i / 8] >> (7 - i % 8)) & 1
            if bit == 1 { z = xor(z, v) }
            let lsb = v[15] & 1
            for j in stride(from: 15, through: 1, by: -1) {
                v[j] = (v[j] >> 1) | ((v[j - 1] & 1) << 7)
            }
            v[0] >>= 1
            if lsb == 1 { v[0] ^= 0xE1 }
        }
        return z
    }

    private static func ghash(hashSubkey H: [UInt8], data: Data) -> [UInt8] {
        var y = [UInt8](repeating: 0, count: 16)
        var offset = data.startIndex
        while offset < data.endIndex {
            var block = [UInt8](repeating: 0, count: 16)
            let end = min(offset + 16, data.endIndex)
            let slice = [UInt8](data[offset..<end])
            for i in 0..<slice.count { block[i] = slice[i] }
            y = gfMultiply(xor(y, block), H)
            offset = end
        }
        return y
    }

    /// Decrypts Apple's GSA `et` payload: [3-byte version/AAD][16-byte nonce][ciphertext][16-byte tag].
    static func aesGCMDecryptApple(key: Data, payload: Data) -> Data? {
        guard payload.count > 3 + 16 + 16 else { return nil }
        let aad = payload.prefix(3)
        let nonce = Data(payload[3..<19])
        let ciphertext = Data(payload[19..<(payload.count - 16)])
        let tag = Data(payload[(payload.count - 16)...])
        return aesGCMDecrypt(key: key, nonce: nonce, aad: Data(aad), ciphertext: ciphertext, tag: tag)
    }

    static func aesGCMDecrypt(key: Data, nonce: Data, aad: Data, ciphertext: Data, tag: Data) -> Data? {
        guard let h = aesECBEncrypt(key: key, block: Data(repeating: 0, count: 16)) else { return nil }
        let hBytes = [UInt8](h)
        // J0 = GHASH_H(IV || 0^64 || len(IV)_64) when IV is not 96 bits.
        let j0: [UInt8]
        if nonce.count == 12 {
            j0 = [UInt8](nonce) + [0, 0, 0, 1]
        } else {
            var ivData = nonce
            ivData.append(Data(repeating: 0, count: 8))
            let bitLength = UInt64(nonce.count) * 8
            var lenBE = bitLength.bigEndian
            withUnsafeBytes(of: &lenBE) { ivData.append(contentsOf: $0) }
            j0 = ghash(hashSubkey: hBytes, data: ivData)
        }
        // Keystream blocks use inc32(J0).
        var counter = j0
        func increment() {
            let value = UInt32(counter[12]) << 24 | UInt32(counter[13]) << 16 | UInt32(counter[14]) << 8 | UInt32(counter[15])
            let next = value &+ 1
            counter[12] = UInt8((next >> 24) & 0xFF)
            counter[13] = UInt8((next >> 16) & 0xFF)
            counter[14] = UInt8((next >> 8) & 0xFF)
            counter[15] = UInt8(next & 0xFF)
        }
        var plaintext = Data()
        var offset = 0
        while offset < ciphertext.count {
            increment()
            guard let stream = aesECBEncrypt(key: key, block: Data(counter)) else { return nil }
            let streamBytes = [UInt8](stream)
            let n = min(16, ciphertext.count - offset)
            for i in 0..<n {
                plaintext.append(ciphertext[ciphertext.startIndex + offset + i] ^ streamBytes[i])
            }
            offset += n
        }
        // GHASH over AAD || ciphertext || lengths.
        var authData = aad
        if aad.count % 16 != 0 { authData.append(Data(repeating: 0, count: 16 - aad.count % 16)) }
        authData.append(ciphertext)
        if ciphertext.count % 16 != 0 { authData.append(Data(repeating: 0, count: 16 - ciphertext.count % 16)) }
        var aadBits = (UInt64(aad.count) * 8).bigEndian
        var ctBits = (UInt64(ciphertext.count) * 8).bigEndian
        withUnsafeBytes(of: &aadBits) { authData.append(contentsOf: $0) }
        withUnsafeBytes(of: &ctBits) { authData.append(contentsOf: $0) }
        let ghashResult = ghash(hashSubkey: hBytes, data: authData)
        guard let encryptedJ0 = aesECBEncrypt(key: key, block: Data(j0)) else { return nil }
        let expectedTag = xor(ghashResult, [UInt8](encryptedJ0))
        let actualTag = [UInt8](tag)
        guard expectedTag.count == actualTag.count else { return nil }
        var diff: UInt8 = 0
        for i in 0..<expectedTag.count { diff |= expectedTag[i] ^ actualTag[i] }
        guard diff == 0 else { return nil }
        return plaintext
    }
}

// MARK: - SRP-6a (RFC 5054 2048-bit group, SHA-256)

struct AppleSRP {
    static let hexN = "AC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B855F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773BCA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB694B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73"
    static let g: BigUInt = 2
    static let keyLength = 256
    static let N: BigUInt = BigUInt(AppleSRP.hexN, radix: 16)!
    static let nBytes: Data = SideloadCrypto.pad(AppleSRP.N.serialize(), to: AppleSRP.keyLength)

    struct State {
        let a: BigUInt
        let A: BigUInt
        let AData: Data
        let username: String
    }

    static func start(username: String) -> State {
        var a = BigUInt(SideloadCrypto.randomBytes(32))
        if a == 0 { a = 1 }
        let A = g.power(a, modulus: N)
        let AData = SideloadCrypto.pad(A.serialize(), to: keyLength)
        return State(a: a, A: A, AData: AData, username: username)
    }

    static func derivePasswordKey(password: String, salt: Data, iterations: Int, isHex: Bool) -> Data {
        let digest = SideloadCrypto.sha256(Data(password.utf8))
        let input: Data
        if isHex {
            input = Data(SideloadCrypto.hexString(digest).utf8)
        } else {
            input = digest
        }
        return SideloadCrypto.pbkdf2SHA256(password: input, salt: salt, rounds: iterations, length: 32)
    }

    struct ChallengeResult {
        let m1: Data
        let m2: Data
        let sessionKey: Data
    }

    static func processChallenge(state: State, password: String, salt: Data, iterations: Int, isHex: Bool, serverPublicKey: Data) throws -> ChallengeResult {
        let derived = derivePasswordKey(password: password, salt: salt, iterations: iterations, isHex: isHex)
        let x = BigUInt(SideloadCrypto.sha256(salt + derived))
        let B = BigUInt(serverPublicKey)
        guard B % N != 0 else { throw NSError(domain: "Plug.Sideload.SRP", code: 1, userInfo: [NSLocalizedDescriptionKey: "Server public key is invalid"]) }

        let Nbytes = nBytes
        let gPadded = SideloadCrypto.pad(g.serialize(), to: keyLength)
        let k = BigUInt(SideloadCrypto.sha256(Nbytes + gPadded))

        let u = BigUInt(SideloadCrypto.sha256(state.AData + SideloadCrypto.pad(serverPublicKey, to: keyLength)))
        guard u != 0 else { throw NSError(domain: "Plug.Sideload.SRP", code: 2, userInfo: [NSLocalizedDescriptionKey: "SRP scrambling parameter is zero"]) }

        let gx = g.power(x, modulus: N)
        let base = (B + N - (k * gx) % N) % N
        let exponent = state.a + u * x
        let S = base.power(exponent, modulus: N)
        let Sbytes = SideloadCrypto.pad(S.serialize(), to: keyLength)
        let K = SideloadCrypto.sha256(Sbytes)

        let hN = SideloadCrypto.sha256(Nbytes)
        let hg = SideloadCrypto.sha256(g.serialize())
        var xor = Data(count: hN.count)
        for i in 0..<hN.count { xor[i] = hN[i] ^ hg[i] }
        let hI = SideloadCrypto.sha256(Data(state.username.lowercased().utf8))
        var m1Input = Data()
        m1Input.append(xor)
        m1Input.append(hI)
        m1Input.append(salt)
        m1Input.append(state.AData)
        m1Input.append(SideloadCrypto.pad(B.serialize(), to: keyLength))
        m1Input.append(K)
        let M1 = SideloadCrypto.sha256(m1Input)
        let M2 = SideloadCrypto.sha256(state.AData + M1 + K)
        return ChallengeResult(m1: M1, m2: M2, sessionKey: K)
    }
}

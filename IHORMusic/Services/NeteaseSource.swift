import Foundation
import Combine
import CommonCrypto
import Security

/// Unofficial personal-use integration. Account cookies stay on this device.
enum NeteaseAPIEndpoints {
    static let baseURL = URL(string: "https://music.163.com")!
    static let qrKey = "/eapi/login/qrcode/unikey"
    static let qrCheck = "/eapi/login/qrcode/client/login"
    static let account = "/eapi/v1/user/info"
    static let loginStatus = "/weapi/w/nuser/account/get"
    static let likedList = "/weapi/song/like/get"
    static let playlists = "/eapi/user/playlist"
    static let playlistDetail = "/eapi/v3/playlist/detail"
    static let songDetail = "/eapi/v3/song/detail"
    static let search = "/api/cloudsearch/pc"
    static let songURL = "/eapi/song/enhance/player/url/v1"
    static let lyric = "/api/song/lyric"
    static let eapiKey = "e82ckenh8dichen8"
    static let weapiNonce = "0CoJUm6Qyw8W8jud"
    static let weapiIV = "0102030405060708"
    static let weapiModulus = "00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7"
}

enum NeteaseQuality: String, CaseIterable, Identifiable, Sendable {
    case standard, higher, exhigh, lossless, hires
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return "标准"
        case .higher: return "较高"
        case .exhigh: return "极高"
        case .lossless: return "无损"
        case .hires: return "Hi-Res"
        }
    }
}

struct MusicTrack: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let artworkURL: URL?
    let duration: TimeInterval
}
struct MusicPlaylist: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let coverURL: URL?
    let trackCount: Int
    let creator: String
}
protocol MusicSource: Sendable {
    func search(keyword: String) async throws -> [MusicTrack]
    func likedTracks() async throws -> [MusicTrack]
    func userPlaylists() async throws -> [MusicPlaylist]
    func playlistTracks(id: String) async throws -> [MusicTrack]
    func streamURL(trackID: String, quality: String) async throws -> URL
    func lyrics(trackID: String) async throws -> String?
}

enum NeteaseError: LocalizedError {
    case notLoggedIn, verificationRequired, unavailable, rateLimited, network, invalidResponse, missingStream, accountVerificationFailed
    var errorDescription: String? {
        switch self {
        case .notLoggedIn: return "网易云登录状态已失效，请重新扫码登录。"
        case .verificationRequired: return "网易云要求进行安全验证，请稍后在官方客户端完成验证。"
        case .unavailable: return "这首歌可能没有版权或当前音质不可用。"
        case .rateLimited: return "网易云请求过于频繁，请稍后再试。"
        case .network: return "网络连接失败，请检查网络后重试。"
        case .invalidResponse: return "网易云返回的数据格式暂时无法识别。"
        case .missingStream: return "当前歌曲没有可用的在线播放地址。"
        case .accountVerificationFailed: return "网易云已完成扫码授权，但账号资料接口没有返回有效用户信息。请稍后重试。"
        }
    }
}

private enum NeteaseCrypto {
    static func md5(_ text: String) -> String {
        let bytes = Data(text.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        bytes.withUnsafeBytes { raw in _ = CC_MD5(raw.baseAddress, CC_LONG(bytes.count), &digest) }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func aes(_ input: Data, key: Data, iv: Data?, ecb: Bool, encrypt: Bool = true) throws -> Data {
        var output = Data(count: input.count + kCCBlockSizeAES128)
        let outputCapacity = output.count
        var moved = 0
        let options = CCOptions(kCCOptionPKCS7Padding | (ecb ? kCCOptionECBMode : 0))
        let status = output.withUnsafeMutableBytes { outBytes in
            input.withUnsafeBytes { inBytes in
                key.withUnsafeBytes { keyBytes in
                    if let iv {
                        return iv.withUnsafeBytes { ivBytes in
                            CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), options,
                                    keyBytes.baseAddress, kCCKeySizeAES128, ivBytes.baseAddress,
                                    inBytes.baseAddress, input.count, outBytes.baseAddress, outputCapacity, &moved)
                        }
                    }
                    return CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), options,
                                   keyBytes.baseAddress, kCCKeySizeAES128, nil,
                                   inBytes.baseAddress, input.count, outBytes.baseAddress, outputCapacity, &moved)
                }
            }
        }
        guard status == kCCSuccess else { throw NeteaseError.invalidResponse }
        output.count = moved
        return output
    }

    static func eapi(path: String, parameters: [String: Any]) throws -> String {
        let jsonData = try JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys])
        guard let json = String(data: jsonData, encoding: .utf8) else { throw NeteaseError.invalidResponse }
        let digest = md5("nobody\(path)use\(json)md5forencrypt")
        let source = "\(path)-36cd479b6b5-\(json)-36cd479b6b5-\(digest)"
        let encrypted = try aes(Data(source.utf8), key: Data(NeteaseAPIEndpoints.eapiKey.utf8), iv: nil, ecb: true)
        return encrypted.map { String(format: "%02X", $0) }.joined()
    }

    static func weapi(_ parameters: [String: Any]) throws -> [String: String] {
        let jsonData = try JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys])
        let first = try aes(jsonData, key: Data(NeteaseAPIEndpoints.weapiNonce.utf8),
                            iv: Data(NeteaseAPIEndpoints.weapiIV.utf8), ecb: false)
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var generator = SystemRandomNumberGenerator()
        let secret = String((0..<16).map { _ in alphabet.randomElement(using: &generator)! })
        let second = try aes(Data(first.base64EncodedString().utf8), key: Data(secret.utf8),
                             iv: Data(NeteaseAPIEndpoints.weapiIV.utf8), ecb: false)
        return ["params": second.base64EncodedString(), "encSecKey": try rsa(secret)]
    }

    private static func rsa(_ secret: String) throws -> String {
        let modulusHex = NeteaseAPIEndpoints.weapiModulus.hasPrefix("00")
            ? String(NeteaseAPIEndpoints.weapiModulus.dropFirst(2)) : NeteaseAPIEndpoints.weapiModulus
        guard let modulus = data(hex: modulusHex) else { throw NeteaseError.invalidResponse }
        let exponent = Data([0x01, 0x00, 0x01])
        let rsaSequence = der(0x30, derInteger(modulus) + derInteger(exponent))
        let algorithm = der(0x30, Data([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]) + Data([0x05, 0x00]))
        let subjectPublicKey = der(0x03, Data([0x00]) + rsaSequence)
        let publicKeyDER = der(0x30, algorithm + subjectPublicKey)
        var error: Unmanaged<CFError>?
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: 1024
        ]
        guard let key = SecKeyCreateWithData(publicKeyDER as CFData, attributes as CFDictionary, &error) else {
            throw NeteaseError.invalidResponse
        }
        let reversed = Data(secret.utf8.reversed())
        let padded = Data(repeating: 0, count: 128 - reversed.count) + reversed
        guard SecKeyIsAlgorithmSupported(key, .encrypt, .rsaEncryptionRaw),
              let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionRaw, padded as CFData, &error) as Data? else {
            throw NeteaseError.invalidResponse
        }
        return encrypted.map { String(format: "%02x", $0) }.joined()
    }

    private static func derInteger(_ value: Data) -> Data {
        let normalized = value.first == 0 ? value : Data([0]) + value
        return der(0x02, normalized)
    }
    private static func der(_ tag: UInt8, _ value: Data) -> Data {
        var result = Data([tag])
        let count = value.count
        if count < 128 { result.append(UInt8(count)) }
        else {
            var bytes: [UInt8] = []
            var n = count
            while n > 0 { bytes.insert(UInt8(n & 0xff), at: 0); n >>= 8 }
            result.append(0x80 | UInt8(bytes.count))
            result.append(contentsOf: bytes)
        }
        result.append(value)
        return result
    }
    private static func data(hex: String) -> Data? {
        guard hex.count % 2 == 0 else { return nil }
        var result = Data()
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            result.append(byte)
            index = next
        }
        return result
    }
}

private final class NeteaseHTTPClient: @unchecked Sendable {
    private let session: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpMaximumConnectionsPerHost = 3
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 25
        session = URLSession(configuration: config)
    }

    func eapi(_ path: String, backendPath: String, parameters: [String: Any],
              cookie: String? = nil, decryptResponse: Bool = false) async throws -> ([String: Any], String?) {
        var payload = parameters
        payload["os"] = "OSX"
        payload["verifyId"] = 1
        payload["header"] = try headerJSON()
        let encrypted = try NeteaseCrypto.eapi(path: backendPath, parameters: payload)
        return try await send(path: path, body: ["params": encrypted], cookie: cookie, decryptResponse: decryptResponse)
    }

    func weapi(_ path: String, parameters: [String: Any], cookie: String? = nil) async throws -> ([String: Any], String?) {
        var payload = parameters
        let token = csrf(from: cookie)
        payload["csrf_token"] = token
        let body = try NeteaseCrypto.weapi(payload)
        return try await send(path: "\(path)?csrf_token=\(token)", body: body, cookie: cookie, decryptResponse: false)
    }

    func plainPost(_ path: String, parameters: [String: String], cookie: String? = nil) async throws -> ([String: Any], String?) {
        try await send(path: path, body: parameters, cookie: cookie, decryptResponse: false)
    }

    func plainGet(_ path: String, query: [URLQueryItem] = [], cookie: String? = nil) async throws -> ([String: Any], String?) {
        guard var components = URLComponents(url: NeteaseAPIEndpoints.baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))), resolvingAgainstBaseURL: false) else {
            throw NeteaseError.invalidResponse
        }
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw NeteaseError.invalidResponse }
        var request = makeRequest(url: url, cookie: cookie)
        request.httpMethod = "GET"
        return try await perform(request, decryptResponse: false)
    }

    private func send(path: String, body: [String: String], cookie: String?, decryptResponse: Bool) async throws -> ([String: Any], String?) {
        guard let url = URL(string: path, relativeTo: NeteaseAPIEndpoints.baseURL)?.absoluteURL else { throw NeteaseError.invalidResponse }
        var request = makeRequest(url: url, cookie: cookie)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        var components = URLComponents()
        components.queryItems = body.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)
        return try await perform(request, decryptResponse: decryptResponse)
    }

    private func makeRequest(url: URL, cookie: String?) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 18
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148", forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com", forHTTPHeaderField: "Origin")
        let defaults = ["os=pc", "appver=1.5.9", "deviceId=pyncm!"]
        let values = (cookie?.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) } ?? [])
        request.setValue((defaults + values).joined(separator: "; "), forHTTPHeaderField: "Cookie")
        return request
    }

    private func perform(_ request: URLRequest, decryptResponse: Bool) async throws -> ([String: Any], String?) {
        for attempt in 0...1 {
            do {
                let (raw, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw NeteaseError.invalidResponse }
                if http.statusCode == 429 { throw NeteaseError.rateLimited }
                if http.statusCode == 403 { throw NeteaseError.verificationRequired }
                guard (200...299).contains(http.statusCode) else { throw NeteaseError.invalidResponse }
                let data = decryptResponse ? try NeteaseCrypto.aes(raw, key: Data(NeteaseAPIEndpoints.eapiKey.utf8), iv: nil, ecb: true, encrypt: false) : raw
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NeteaseError.invalidResponse }
                if let code = (json["code"] as? NSNumber)?.intValue {
                    switch code {
                    case 200, 201, 803, 800, 801, 802: break
                    case 301: throw NeteaseError.notLoggedIn
                    case 400, 401, 403, 405, 406, 449, 461: throw NeteaseError.verificationRequired
                    case 404, 502: throw NeteaseError.unavailable
                    case 509: throw NeteaseError.rateLimited
                    default: if code >= 400 { throw NeteaseError.invalidResponse }
                    }
                }
                return (json, cookieHeader(from: http))
            } catch {
                if attempt == 0, isTransient(error) {
                    try await Task.sleep(for: .milliseconds(500))
                    continue
                }
                if let known = error as? NeteaseError { throw known }
                if error is URLError { throw NeteaseError.network }
                throw error
            }
        }
        throw NeteaseError.network
    }

    private func headerJSON() throws -> String {
        let value: [String: String] = [
            "os": "osx", "appver": "1.5.9",
            "requestId": String(Int.random(in: 20_000_000...99_999_999)),
            "clientSign": ""
        ]
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func csrf(from cookie: String?) -> String {
        guard let cookie else { return "" }
        return cookie.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { $0.hasPrefix("__csrf=") }).map { String($0.dropFirst(7)) } ?? ""
    }

    private func cookieHeader(from response: HTTPURLResponse) -> String? {
        var headers: [String: String] = [:]
        var rawSetCookieHeaders: [String] = []
        for (rawKey, rawValue) in response.allHeaderFields {
            let key = String(describing: rawKey)
            let value = String(describing: rawValue)
            headers[key] = value
            if key.caseInsensitiveCompare("Set-Cookie") == .orderedSame {
                if let values = rawValue as? [String] {
                    rawSetCookieHeaders.append(contentsOf: values)
                } else {
                    rawSetCookieHeaders.append(value)
                }
            }
        }

        var values: [String: String] = [:]
        let parsed = HTTPCookie.cookies(
            withResponseHeaderFields: headers,
            for: response.url ?? NeteaseAPIEndpoints.baseURL
        )
        for item in parsed { values[item.name] = item.value }

        // Some URLSession responses expose multiple Set-Cookie values as one
        // comma-joined string. Recover cookie pairs without mistaking Expires for a cookie.
        let attributes: Set<String> = ["expires", "path", "domain", "max-age", "samesite", "secure", "httponly"]
        for header in rawSetCookieHeaders {
            for segment in header.split(separator: ",") {
                let first = segment.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)[0]
                let pair = first.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2 else { continue }
                let name = pair[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let value = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, !attributes.contains(name.lowercased()) else { continue }
                values[name] = value
            }
        }

        let result = values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "; ")
        return result.isEmpty ? nil : result
    }

    private func isTransient(_ error: Error) -> Bool {
        guard let value = error as? URLError else { return false }
        return [.timedOut, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet, .dnsLookupFailed].contains(value.code)
    }
}

struct NeteaseQRPayload: Sendable { let key: String; let qrURL: String; let imageData: Data? }
enum NeteaseQRStatus: Sendable { case waiting, scanned, expired, success(cookie: String) }
struct NeteaseAccount: Sendable { let userID: Int; let nickname: String }

actor NeteaseSource: MusicSource {
    static let shared = NeteaseSource()
    private let client = NeteaseHTTPClient()
    private let pageSize = 100
    private let cookieAccount = "neteaseCookie"
    private init() {}

    private func cookie() -> String? { SecureStore.get(account: cookieAccount) }

    private func mergeCookies(_ values: [String?]) -> String? {
        var merged: [String: String] = [:]
        for value in values.compactMap({ $0 }) {
            for component in value.split(separator: ";") {
                let pair = component.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2 else { continue }
                let name = pair[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let cookieValue = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { merged[name] = cookieValue }
            }
        }
        guard !merged.isEmpty else { return nil }
        return merged.keys.sorted().map { "\($0)=\(merged[$0] ?? "")" }.joined(separator: "; ")
    }

    private func hasMusicCookie(_ value: String) -> Bool {
        value.split(separator: ";").contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("MUSIC_U=")
        }
    }

    private func cookieString(from value: Any?) -> String? {
        if let string = value as? String, !string.isEmpty { return string }
        if let values = value as? [String], !values.isEmpty { return values.joined(separator: "; ") }
        if let values = value as? [String: String], !values.isEmpty {
            return values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "; ")
        }
        if let values = value as? [String: Any], !values.isEmpty {
            let pairs = values.keys.sorted().compactMap { key -> String? in
                guard let value = values[key] as? String else { return nil }
                return "\(key)=\(value)"
            }
            return pairs.isEmpty ? nil : pairs.joined(separator: "; ")
        }
        return nil
    }

    func createQRCode() async throws -> NeteaseQRPayload {
        let path = NeteaseAPIEndpoints.qrKey
        let backend = path.replacingOccurrences(of: "/eapi", with: "/api")
        let (json, _) = try await client.eapi(path, backendPath: backend, parameters: ["type": 3])
        guard let key = json["unikey"] as? String ?? (json["data"] as? [String: Any])?["unikey"] as? String,
              !key.isEmpty else { throw NeteaseError.invalidResponse }
        return NeteaseQRPayload(key: key, qrURL: "https://music.163.com/login?codekey=\(key)", imageData: nil)
    }

    func checkQRCode(key: String) async throws -> NeteaseQRStatus {
        let path = NeteaseAPIEndpoints.qrCheck
        let backend = path.replacingOccurrences(of: "/eapi", with: "/api")
        let (json, responseCookie) = try await client.eapi(path, backendPath: backend,
            parameters: ["key": key, "type": 3])
        let code = (json["code"] as? NSNumber)?.intValue ?? Int(json["code"] as? String ?? "") ?? 0
        switch code {
        case 800: return .expired
        case 801: return .waiting
        case 802: return .scanned
        case 803:
            let data = json["data"] as? [String: Any] ?? [:]
            let bodyCookie = cookieString(from: json["cookie"])
                ?? cookieString(from: json["cookies"])
                ?? cookieString(from: data["cookie"])
                ?? cookieString(from: data["cookies"])
            // The QR response body carries the full login token. Response headers can
            // contain only auxiliary cookies, so merge them without losing MUSIC_U.
            // Never let a previously saved MUSIC_U make a new QR login appear successful.
            // A fresh authorization must provide its own MUSIC_U token.
            guard let finalCookie = mergeCookies([responseCookie, bodyCookie]),
                  hasMusicCookie(finalCookie) else {
                throw NeteaseError.invalidResponse
            }
            try SecureStore.set(finalCookie, account: cookieAccount)
            return .success(cookie: finalCookie)
        default: throw NeteaseError.invalidResponse
        }
    }

    func validateLogin(cookie suppliedCookie: String? = nil) async throws -> NeteaseAccount {
        guard let saved = suppliedCookie ?? cookie(), hasMusicCookie(saved) else {
            throw NeteaseError.notLoggedIn
        }

        var diagnostics: [String] = []

        // Keep the documented encrypted login-status route as the primary check.
        do {
            let (status, _) = try await client.weapi(
                NeteaseAPIEndpoints.loginStatus, parameters: [:], cookie: saved
            )
            if let account = Self.account(from: status) { return account }
            diagnostics.append("weapi login-status returned no usable user ID (keys: \(status.keys.sorted().joined(separator: ",")))")
        } catch {
            diagnostics.append("weapi login-status failed: \(Self.safeDiagnostic(for: error))")
        }

        // NetEase clients also expose account data through these non-encrypted GET routes.
        for path in ["/api/w/nuser/account/get", "/api/nuser/account/get"] {
            do {
                let (json, _) = try await client.plainGet(path, cookie: saved)
                if let account = Self.account(from: json) { return account }
                diagnostics.append("\(path) returned no usable user ID (keys: \(json.keys.sorted().joined(separator: ",")))")
            } catch {
                diagnostics.append("\(path) failed: \(Self.safeDiagnostic(for: error))")
            }
        }

        // Retain the EAPI account-info route as a final compatibility fallback.
        do {
            let path = NeteaseAPIEndpoints.account
            let (json, _) = try await client.eapi(
                path,
                backendPath: path.replacingOccurrences(of: "/eapi", with: "/api"),
                parameters: [:],
                cookie: saved
            )
            if let account = Self.account(from: json) { return account }
            diagnostics.append("\(path) returned no usable user ID (keys: \(json.keys.sorted().joined(separator: ",")))")
        } catch {
            diagnostics.append("EAPI account-info failed: \(Self.safeDiagnostic(for: error))")
        }

        // Diagnostics contain endpoint names and error classes only—never cookie values.
        print("[NetEase] account verification failed: \(diagnostics.joined(separator: " | "))")
        throw NeteaseError.accountVerificationFailed
    }

    private static func safeDiagnostic(for error: Error) -> String {
        if let error = error as? NeteaseError {
            switch error {
            case .notLoggedIn: return "not-logged-in"
            case .verificationRequired: return "verification-required"
            case .unavailable: return "endpoint-unavailable"
            case .rateLimited: return "rate-limited"
            case .network: return "network-error"
            case .invalidResponse: return "invalid-response"
            case .missingStream: return "missing-stream"
            case .accountVerificationFailed: return "account-verification-failed"
            }
        }
        if let error = error as? URLError { return "url-error-\(error.code.rawValue)" }
        return String(describing: type(of: error))
    }

    private static func account(from json: [String: Any]) -> NeteaseAccount? {
        let data = json["data"] as? [String: Any] ?? [:]
        let account = json["account"] as? [String: Any]
            ?? data["account"] as? [String: Any] ?? [:]
        let profile = json["profile"] as? [String: Any]
            ?? data["profile"] as? [String: Any] ?? [:]
        let user = json["user"] as? [String: Any]
            ?? data["user"] as? [String: Any] ?? [:]
        let userIDKeys = ["userId", "user_id", "id", "uid"]
        let userIDContainers = [profile, account, user, data, json]
        var rawUserID: Any?
        for container in userIDContainers {
            for key in userIDKeys {
                if let value = container[key] {
                    rawUserID = value
                    break
                }
            }
            if rawUserID != nil { break }
        }

        var userID: Int?
        if let number = rawUserID as? NSNumber {
            userID = number.intValue
        } else if let string = rawUserID as? String {
            userID = Int(string)
        }
        guard let validUserID = userID, validUserID > 0 else { return nil }

        let nickname = (profile["nickname"] as? String)
            ?? (user["nickname"] as? String)
            ?? (data["nickname"] as? String)
            ?? (account["nickname"] as? String)
            ?? "网易云用户"
        return NeteaseAccount(userID: validUserID, nickname: nickname)
    }

    private func cacheKey(_ category: String, _ identifier: String = "current") -> String {
        "ihor.netease.\(category).\(identifier)"
    }
    private func readCache<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    private func writeCache<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
    func cachedLikedTracks() -> [MusicTrack] {
        readCache([MusicTrack].self, key: cacheKey("liked")) ?? []
    }
    func cachedUserPlaylists() -> [MusicPlaylist] {
        readCache([MusicPlaylist].self, key: cacheKey("playlists")) ?? []
    }
    func cachedPlaylistTracks(id: String) -> [MusicTrack] {
        readCache([MusicTrack].self, key: cacheKey("playlist", id)) ?? []
    }

    func clearLogin() { SecureStore.delete(account: cookieAccount) }

    func search(keyword: String) async throws -> [MusicTrack] {
        let (json, _) = try await client.plainPost(NeteaseAPIEndpoints.search,
            parameters: ["s": keyword, "type": "1", "limit": "30", "offset": "0"], cookie: cookie())
        let songs = (json["result"] as? [String: Any])?["songs"] as? [[String: Any]] ?? []
        return songs.map(Self.makeTrack)
    }

    func likedTracks() async throws -> [MusicTrack] {
        let account = try await validateLogin()
        var response: [String: Any]?

        // The native liked-list route is exposed through WeAPI on some clients
        // and EAPI on others. Try both without logging or exposing credentials.
        do {
            let (json, _) = try await client.weapi("/weapi/song/like/get",
                parameters: ["uid": account.userID], cookie: cookie())
            response = json
        } catch {
            print("[NetEase] liked-list WeAPI failed: \(Self.safeDiagnostic(for: error))")
        }

        var ids = response.map(Self.likedIDs(from:)) ?? []
        if ids.isEmpty {
            do {
                let (json, _) = try await client.eapi("/eapi/song/like/get",
                    backendPath: "/api/song/like/get",
                    parameters: ["uid": account.userID], cookie: cookie())
                response = json
                ids = Self.likedIDs(from: json)
            } catch {
                print("[NetEase] liked-list EAPI fallback failed: \(Self.safeDiagnostic(for: error))")
            }
        }

        let result: [MusicTrack]
        if !ids.isEmpty {
            result = try await fetchSongDetails(ids)
            guard !result.isEmpty else { throw NeteaseError.invalidResponse }
        } else if let json = response,
                  let songs = Self.nestedArrays(in: json, matching: ["songs", "tracks", "likedSongs"])
                    .first(where: { !$0.isEmpty }) {
            result = songs.compactMap { $0 as? [String: Any] }
                .map(Self.makeTrack).filter { !$0.id.isEmpty }
            guard !result.isEmpty else { throw NeteaseError.invalidResponse }
        } else if let json = response,
                  !Self.nestedArrays(in: json, matching: ["ids", "trackIds", "songIds", "songs", "tracks", "likedSongs"]).isEmpty {
            // An explicitly returned empty list is valid.
            result = []
        } else {
            throw NeteaseError.invalidResponse
        }

        writeCache(result, key: cacheKey("liked"))
        return result
    }

    private static func likedIDs(from json: [String: Any]) -> [String] {
        let arrays = nestedArrays(in: json, matching: ["ids", "trackIds", "songIds", "likedSongIds"])
        let values = arrays.first(where: { !$0.isEmpty }) ?? []
        var seen = Set<String>()
        return values.compactMap { value -> String? in
            let raw: Any?
            if let object = value as? [String: Any] {
                raw = object["id"] ?? object["songId"] ?? object["song_id"]
            } else {
                raw = value
            }
            let id = string(raw)
            guard !id.isEmpty, seen.insert(id).inserted else { return nil }
            return id
        }
    }

    func userPlaylists() async throws -> [MusicPlaylist] {
        let account = try await validateLogin()
        let path = NeteaseAPIEndpoints.playlists
        var allItems: [[String: Any]] = []
        var offset = 0
        while true {
            let (json, _) = try await client.weapi("/weapi/user/playlist",
                parameters: ["uid": account.userID, "limit": pageSize, "offset": offset, "includeVideo": true],
                cookie: cookie())
            let containers = [json, json["data"] as? [String: Any] ?? [:]]
            let page = containers.compactMap { $0["playlist"] as? [[String: Any]] }.first ?? []
            allItems.append(contentsOf: page)
            if page.count < pageSize { break }
            offset += page.count
        }
        let result = allItems.compactMap { item -> MusicPlaylist? in
            let id = Self.string(item["id"])
            guard !id.isEmpty else { return nil }
            let cover = item["coverImgUrl"] as? String
            let creator = (item["creator"] as? [String: Any])?["nickname"] as? String ?? ""
            return MusicPlaylist(id: id, name: item["name"] as? String ?? "未命名歌单",
                coverURL: cover.flatMap(URL.init(string:)),
                trackCount: (item["trackCount"] as? NSNumber)?.intValue ?? 0, creator: creator)
        }
        writeCache(result, key: cacheKey("playlists"))
        return result
    }

    func playlistTracks(id: String) async throws -> [MusicTrack] {
        // playlist/detail exposes the authoritative trackIds list. Its embedded
        // tracks array is intentionally partial on many accounts.
        let (detailJSON, _) = try await client.weapi("/weapi/v3/playlist/detail",
            parameters: ["id": id, "total": "true", "limit": 1000, "n": 1000, "offset": 0, "s": 0],
            cookie: cookie())
        let playlist = detailJSON["playlist"] as? [String: Any]
            ?? (detailJSON["data"] as? [String: Any])?["playlist"] as? [String: Any]
            ?? detailJSON["data"] as? [String: Any] ?? [:]
        let rawIDs = playlist["trackIds"] as? [Any] ?? []
        let ids = rawIDs.compactMap { value -> String? in
            if let object = value as? [String: Any] {
                let id = Self.string(object["id"] ?? object["songId"] ?? object["song_id"])
                return id.isEmpty ? nil : id
            }
            let id = Self.string(value)
            return id.isEmpty ? nil : id
        }
        let expectedCount = max(ids.count, (playlist["trackCount"] as? NSNumber)?.intValue ?? 0)

        // Prefer the dedicated all-tracks endpoint, but do not mistake a short
        // first page (sometimes just one item) for a complete playlist.
        var pagedSongs: [[String: Any]] = []
        var offset = 0
        var pagingCompleted = false
        for _ in 0..<100 {
            do {
                let (pageJSON, _) = try await client.plainGet("/api/playlist/track/all",
                    query: [
                        URLQueryItem(name: "id", value: id),
                        URLQueryItem(name: "limit", value: String(pageSize)),
                        URLQueryItem(name: "offset", value: String(offset))
                    ], cookie: cookie())
                guard let page = Self.nestedArrays(in: pageJSON, matching: ["songs", "tracks"])
                    .first(where: { !$0.isEmpty }) else {
                    pagingCompleted = true
                    break
                }
                let songs = page.compactMap { $0 as? [String: Any] }
                    .filter { !Self.string($0["id"]).isEmpty }
                guard !songs.isEmpty else {
                    pagingCompleted = true
                    break
                }
                pagedSongs.append(contentsOf: songs)
                if songs.count < pageSize {
                    pagingCompleted = true
                    break
                }
                offset += songs.count
                if expectedCount > 0 && pagedSongs.count >= expectedCount {
                    pagingCompleted = true
                    break
                }
            } catch {
                break
            }
        }

        var result = pagedSongs.map(Self.makeTrack).filter { !$0.id.isEmpty }
        let pageIsComplete = pagingCompleted &&
            (expectedCount == 0 || result.count >= expectedCount)
        if !pageIsComplete && !ids.isEmpty {
            // The detail endpoint's full ID list is the reliable fallback.
            result = try await fetchSongDetails(ids)
        } else if result.isEmpty {
            let embedded = (playlist["tracks"] as? [[String: Any]])
                ?? (playlist["songs"] as? [[String: Any]]) ?? []
            result = embedded.map(Self.makeTrack).filter { !$0.id.isEmpty }
        }

        guard expectedCount == 0 || result.count >= expectedCount else {
            throw NeteaseError.invalidResponse
        }
        writeCache(result, key: cacheKey("playlist", id))
        return result
    }

    func streamURL(trackID: String, quality: String) async throws -> URL {
        guard !trackID.isEmpty else { throw NeteaseError.missingStream }
        let path = NeteaseAPIEndpoints.songURL
        var levels: [String] = []
        for level in [quality, NeteaseQuality.exhigh.rawValue, NeteaseQuality.higher.rawValue, NeteaseQuality.standard.rawValue] {
            if !levels.contains(level) { levels.append(level) }
        }
        for level in levels {
            do {
                let (json, _) = try await client.eapi(path,
                    backendPath: path.replacingOccurrences(of: "/eapi", with: "/api"),
                    parameters: ["ids": "[\(trackID)]", "level": level, "encodeType": "mp3"],
                    cookie: cookie(), decryptResponse: false)
                if let url = Self.streamURL(from: json) { return url }
            } catch NeteaseError.unavailable { continue }
        }
        let (legacy, _) = try await client.plainPost("/api/song/enhance/player/url",
            parameters: ["ids": "[\(trackID)]", "br": "320000"], cookie: cookie())
        if let url = Self.streamURL(from: legacy) { return url }
        throw NeteaseError.missingStream
    }

    private static func streamURL(from json: [String: Any]) -> URL? {
        let containers: [[String: Any]] = [
            json, json["data"] as? [String: Any] ?? [:], json["result"] as? [String: Any] ?? [:]
        ]
        for container in containers {
            let entries = (container["data"] as? [[String: Any]])
                ?? (container["urls"] as? [[String: Any]])
                ?? (container["url"] as? [[String: Any]]) ?? []
            for entry in entries {
                guard let raw = entry["url"] as? String, let url = URL(string: raw),
                      ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
                return url
            }
            if let raw = container["url"] as? String, let url = URL(string: raw),
               ["http", "https"].contains(url.scheme?.lowercased() ?? "") { return url }
        }
        return nil
    }

    func lyrics(trackID: String) async throws -> String? {
        let (json, _) = try await client.plainGet(NeteaseAPIEndpoints.lyric, query: [
            URLQueryItem(name: "id", value: trackID), URLQueryItem(name: "lv", value: "-1"),
            URLQueryItem(name: "kv", value: "-1"), URLQueryItem(name: "tv", value: "-1"),
            URLQueryItem(name: "rv", value: "-1")
        ], cookie: cookie())
        return (json["lrc"] as? [String: Any])?["lyric"] as? String
            ?? (json["tlyric"] as? [String: Any])?["lyric"] as? String
    }

    private func fetchSongDetails(_ ids: [String]) async throws -> [MusicTrack] {
        var seen = Set<String>()
        let normalized = ids.filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !normalized.isEmpty else { return [] }
        var output: [MusicTrack] = []
        for start in stride(from: 0, to: normalized.count, by: pageSize) {
            let batch = Array(normalized[start..<min(start + pageSize, normalized.count)])
            let detailPayload = batch.map { ["id": $0, "v": 0] as [String: Any] }
            let data = try JSONSerialization.data(withJSONObject: detailPayload, options: [.sortedKeys])
            let compact = String(data: data, encoding: .utf8) ?? "[]"
            let path = NeteaseAPIEndpoints.songDetail
            let idsJSON = try JSONSerialization.data(withJSONObject: batch)
            let idsCompact = String(data: idsJSON, encoding: .utf8) ?? "[]"
            var songs: [[String: Any]] = []
            do {
                let (json, _) = try await client.weapi("/weapi/v3/song/detail",
                    parameters: ["c": compact, "ids": idsCompact], cookie: cookie())
                songs = Self.nestedArrays(in: json, matching: ["songs"])
                    .first(where: { !$0.isEmpty })?.compactMap { $0 as? [String: Any] } ?? []
            } catch {
                print("[NetEase] song-detail WeAPI failed: \(Self.safeDiagnostic(for: error))")
            }
            if songs.isEmpty {
                let (json, _) = try await client.eapi("/eapi/v3/song/detail",
                    backendPath: "/api/v3/song/detail",
                    parameters: ["c": compact, "ids": idsCompact], cookie: cookie())
                songs = Self.nestedArrays(in: json, matching: ["songs"])
                    .first(where: { !$0.isEmpty })?.compactMap { $0 as? [String: Any] } ?? []
            }
            output.append(contentsOf: songs.map(Self.makeTrack).filter { !$0.id.isEmpty })
        }
        return output
    }

    private static func nestedArrays(in object: Any, matching keys: Set<String>) -> [[Any]] {
        var found: [[Any]] = []
        if let dictionary = object as? [String: Any] {
            for (key, value) in dictionary {
                if keys.contains(key), let array = value as? [Any] {
                    found.append(array)
                }
                found.append(contentsOf: nestedArrays(in: value, matching: keys))
            }
        } else if let array = object as? [Any] {
            for value in array {
                found.append(contentsOf: nestedArrays(in: value, matching: keys))
            }
        }
        return found
    }

    private static func makeTrack(_ item: [String: Any]) -> MusicTrack {
        let artists = item["ar"] as? [[String: Any]] ?? item["artists"] as? [[String: Any]] ?? []
        let artist = artists.compactMap { $0["name"] as? String }.joined(separator: " / ")
        let album = item["al"] as? [String: Any] ?? item["album"] as? [String: Any] ?? [:]
        let milliseconds = (item["dt"] as? NSNumber)?.doubleValue ?? (item["duration"] as? NSNumber)?.doubleValue ?? 0
        let candidates: [Any?] = [
            album["picUrl"], album["pic"], album["url"], album["coverUrl"],
            item["picUrl"], item["cover"], item["coverUrl"], item["blurPicUrl"],
            item["albumPic"], item["imageUrl"]
        ]
        let cover = candidates.compactMap { $0 as? String }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && ($0.hasPrefix("https://") || $0.hasPrefix("http://")) }
        let normalizedCover = cover.flatMap { raw -> URL? in
            let secure = raw.replacingOccurrences(of: "http://", with: "https://")
            return URL(string: secure)
        }
        return MusicTrack(id: string(item["id"]), title: item["name"] as? String ?? "未知歌曲",
            artist: artist.isEmpty ? "未知艺人" : artist, album: album["name"] as? String ?? "",
            artworkURL: normalizedCover, duration: milliseconds > 1000 ? milliseconds / 1000 : milliseconds)
    }

    private static func string(_ value: Any?) -> String {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }
}

@MainActor
final class NeteaseLoginModel: ObservableObject {
    @Published private(set) var account: NeteaseAccount?
    @Published private(set) var qrPayload: NeteaseQRPayload?
    @Published var statusText = "尚未登录"
    @Published var errorMessage: String?
    @Published var isLoading = false
    private let source = NeteaseSource.shared
    private var pollingTask: Task<Void, Never>?
    var isLoggedIn: Bool { account != nil }

    func restoreSession() async {
        UserDefaults.standard.removeObject(forKey: "neteaseGatewayURL")
        SecureStore.delete(account: "apiToken")
        do {
            account = try await source.validateLogin()
            statusText = "已登录"
            errorMessage = nil
        } catch NeteaseError.notLoggedIn {
            await source.clearLogin()
            account = nil
            statusText = "登录已失效，请重新扫码"
        } catch {
            account = nil
            statusText = "暂时无法验证登录状态"
            errorMessage = error.localizedDescription
        }
    }

    func startQRCode() async {
        cancelPolling()
        isLoading = true
        errorMessage = nil
        do {
            let payload = try await source.createQRCode()
            qrPayload = payload
            statusText = "请使用网易云音乐 App 扫描二维码"
            isLoading = false
            beginPolling(key: payload.key)
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func cancelPolling() { pollingTask?.cancel(); pollingTask = nil; statusText = "扫码已取消" }

    func logout() async {
        cancelPolling()
        await source.clearLogin()
        account = nil
        qrPayload = nil
        statusText = "已退出登录"
    }

    private func beginPolling(key: String) {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    switch try await source.checkQRCode(key: key) {
                    case .waiting: statusText = "等待扫码…"
                    case .scanned: statusText = "已扫码，请在手机上确认登录"
                    case .expired:
                        statusText = "二维码已过期，请刷新"
                        qrPayload = nil
                        return
                    case .success(let authenticatedCookie):
                        statusText = "授权成功，正在验证账号…"
                        var verifiedAccount: NeteaseAccount?
                        var validationError: Error?
                        for attempt in 0..<3 {
                            do {
                                verifiedAccount = try await source.validateLogin(cookie: authenticatedCookie)
                                break
                            } catch is CancellationError {
                                return
                            } catch {
                                validationError = error
                                if attempt < 2 { try await Task.sleep(for: .seconds(1)) }
                            }
                        }
                        guard let verifiedAccount else {
                            statusText = "授权成功，但账号验证失败"
                            errorMessage = validationError?.localizedDescription ?? NeteaseError.notLoggedIn.localizedDescription
                            qrPayload = nil
                            return
                        }
                        account = verifiedAccount
                        statusText = "登录成功"
                        errorMessage = nil
                        qrPayload = nil
                        return
                    }
                    try await Task.sleep(for: .seconds(2.5))
                } catch is CancellationError { return }
                catch { errorMessage = error.localizedDescription; return }
            }
        }
    }
}

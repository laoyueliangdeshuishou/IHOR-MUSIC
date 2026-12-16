import Foundation

struct GatewayTrack: Decodable, Identifiable {
    let id: Int
    let title: String
    let artist: String
    let album: String?
    let artworkURL: URL?
    enum CodingKeys: String, CodingKey {
        case id, title, artist, album
        case artworkURL = "artworkUrl"
    }
}

private struct GatewaySearchResponse: Decodable { let results: [GatewayTrack] }
private struct GatewayStreamResponse: Decodable { let url: URL }

enum NeteaseGateway {
    static var baseURL: URL? {
        guard let raw = UserDefaults.standard.string(forKey: "neteaseGatewayURL"),
              let url = URL(string: raw), url.scheme == "https" else { return nil }
        return url
    }

    private static func request(path: String) throws -> URLRequest {
        guard let base = baseURL, let url = URL(string: path, relativeTo: base) else {
            throw NSError(domain: "IHOR.Gateway", code: 1, userInfo: [NSLocalizedDescriptionKey: "请先在设置中配置 HTTPS 网易云服务地址。"])
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        if let token = SecureStore.get(account: "apiToken"), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    static func search(_ query: String) async throws -> [GatewayTrack] {
        var request = try self.request(path: "/v1/search")
        var components = URLComponents(url: request.url!, resolvingAgainstBaseURL: true)!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        request.url = components.url
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(GatewaySearchResponse.self, from: data).results
    }

    static func streamURL(for track: GatewayTrack) async throws -> URL {
        let request = try self.request(path: "/v1/stream/\(track.id)")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(GatewayStreamResponse.self, from: data).url
    }
}

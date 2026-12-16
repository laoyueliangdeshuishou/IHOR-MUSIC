import Foundation

private struct LRCLIBResponse: Decodable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let plainLyrics: String?
    let syncedLyrics: String?
}

enum OnlineLyricsService {
    static func fetch(title: String, artist: String, album: String, duration: Double) async throws -> String? {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "album_name", value: album),
            URLQueryItem(name: "duration", value: String(Int(duration.rounded())))
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        request.setValue("IHOR-MUSIC/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 404 { return nil }
        if http.statusCode == 429 { throw NSError(domain: "IHOR.LRCLIB", code: 429, userInfo: [NSLocalizedDescriptionKey: "歌词服务请求过于频繁，请稍后重试。"]) }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        let result = try JSONDecoder().decode(LRCLIBResponse.self, from: data)
        return result.syncedLyrics ?? result.plainLyrics
    }
}

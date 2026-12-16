import Foundation

struct AppleCatalogTrack: Identifiable, Decodable {
    let trackId: Int
    let trackName: String
    let artistName: String
    let collectionName: String?
    let artworkUrl100: URL?
    let trackViewUrl: URL?
    let previewUrl: URL?
    let trackTimeMillis: Int?

    var id: Int { trackId }
    var duration: Double { Double(trackTimeMillis ?? 0) / 1000 }
}

private struct AppleSearchResponse: Decodable {
    let results: [AppleCatalogTrack]
}

enum OnlineCatalogService {
    static func search(_ query: String) async throws -> [AppleCatalogTrack] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "25")
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        request.setValue("IHOR-MUSIC/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(AppleSearchResponse.self, from: data).results
    }
}

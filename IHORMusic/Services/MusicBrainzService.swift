import Foundation

struct MusicBrainzRecording: Decodable, Identifiable {
    struct ArtistCredit: Decodable {
        struct Artist: Decodable { let name: String }
        let name: String?
        let artist: Artist
    }
    let id: String
    let title: String
    let disambiguation: String?
    let length: Int?
    let artistCredit: [ArtistCredit]

    enum CodingKeys: String, CodingKey {
        case id, title, disambiguation, length
        case artistCredit = "artist-credit"
    }

    var artist: String { artistCredit.map { $0.name ?? $0.artist.name }.joined() }
}

private struct MusicBrainzResponse: Decodable {
    let recordings: [MusicBrainzRecording]
}

enum MusicBrainzService {
    static func searchRecording(title: String, artist: String) async throws -> [MusicBrainzRecording] {
        var components = URLComponents(string: "https://musicbrainz.org/ws/2/recording/")!
        let query = "recording:\"(title)\" AND artist:\"(artist)\""
        components.queryItems = [URLQueryItem(name: "query", value: query), URLQueryItem(name: "fmt", value: "json"), URLQueryItem(name: "limit", value: "5")]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        request.setValue("IHOR-MUSIC/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(MusicBrainzResponse.self, from: data).recordings
    }
}

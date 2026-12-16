import Foundation

struct RemoteTrackDescriptor: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let artist: String
    let album: String?
    let streamURL: URL
    let artworkURL: URL?
}

/// Adapter contract for third-party catalog APIs. The player remains independent
/// of provider-specific response formats and authentication.
protocol RemoteMusicSource {
    var identifier: String { get }
    var displayName: String { get }
    func searchTracks(matching query: String) async throws -> [RemoteTrackDescriptor]
}

enum RemoteMusicSourceRegistry {
    static let directStreamSchemes: Set<String> = ["http", "https"]
}

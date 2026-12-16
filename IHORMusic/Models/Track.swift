import Foundation
import SwiftData

@Model
final class Track: Identifiable {
    var id: UUID
    var title: String
    var artist: String
    var album: String
    var fileName: String
    var remoteURLString: String? = nil
    var artworkFileName: String? = nil
    var lyricsFileName: String? = nil
    var duration: Double
    var dateAdded: Date
    var lastPlayedAt: Date? = nil
    var playCount: Int = 0
    var neteaseTrackID: String? = nil
    var remotePlaybackRetryCount: Int = 0

    init(title: String, artist: String = "Unknown Artist", album: String = "Unknown Album",
         fileName: String = "", duration: Double = 0, remoteURLString: String? = nil,
         artworkFileName: String? = nil, neteaseTrackID: String? = nil) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.album = album
        self.fileName = fileName
        self.remoteURLString = remoteURLString
        self.artworkFileName = artworkFileName
        self.lyricsFileName = nil
        self.duration = duration
        self.dateAdded = .now
        self.lastPlayedAt = nil
        self.playCount = 0
        self.neteaseTrackID = neteaseTrackID
        self.remotePlaybackRetryCount = 0
    }

    var fileURL: URL { MusicLibrary.musicDirectory.appendingPathComponent(fileName) }

    var playbackURL: URL? {
        if let remoteURLString, let url = URL(string: remoteURLString),
           let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme) { return url }
        guard !fileName.isEmpty, FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return fileURL
    }

    var artworkURL: URL? {
        guard let artworkFileName else { return nil }
        let url = MusicLibrary.artworkDirectory.appendingPathComponent(artworkFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

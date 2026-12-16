import Foundation
import SwiftData

@Model
final class Track: Identifiable {
    var id: UUID
    var title: String
    var artist: String
    var album: String
    var fileName: String
    var duration: Double
    var dateAdded: Date

    init(title: String, artist: String = "Unknown Artist", album: String = "Unknown Album", fileName: String, duration: Double = 0) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.album = album
        self.fileName = fileName
        self.duration = duration
        self.dateAdded = .now
    }

    var fileURL: URL {
        MusicLibrary.musicDirectory.appendingPathComponent(fileName)
    }
}

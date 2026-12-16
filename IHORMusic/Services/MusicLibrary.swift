import Foundation
import AVFoundation

struct ImportedTrack {
    let fileName: String
    let title: String
    let artist: String
    let album: String
    let duration: Double
    let artworkFileName: String?
}

enum MusicLibrary {
    static var musicDirectory: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Music", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var artworkDirectory: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("IHORMusic/Artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var lyricsDirectory: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("IHORMusic/Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func importFile(from sourceURL: URL) async throws -> ImportedTrack {
        let access = sourceURL.startAccessingSecurityScopedResource()
        defer { if access { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileName = UUID().uuidString + "-" + sourceURL.lastPathComponent
        let destination = musicDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: sourceURL, to: destination)

        let asset = AVURLAsset(url: destination)
        let metadata: [AVMetadataItem]
        let assetDuration: CMTime
        do {
            metadata = try await asset.load(.commonMetadata)
            assetDuration = try await asset.load(.duration)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }

        let title = metadata.first(where: { $0.commonKey == .commonKeyTitle })?.stringValue
        let artist = metadata.first(where: { $0.commonKey == .commonKeyArtist })?.stringValue
        let album = metadata.first(where: { $0.commonKey == .commonKeyAlbumName })?.stringValue
        let seconds = CMTimeGetSeconds(assetDuration)
        var artworkName: String?
        if let data = metadata.first(where: { $0.commonKey == .commonKeyArtwork })?.dataValue {
            let name = UUID().uuidString + ".art"
            try data.write(to: artworkDirectory.appendingPathComponent(name), options: Data.WritingOptions.atomic)
            artworkName = name
        }
        let cleanTitle = title?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        return ImportedTrack(
            fileName: fileName,
            title: (cleanTitle?.isEmpty == false ? cleanTitle! : sourceURL.deletingPathExtension().lastPathComponent),
            artist: artist ?? "Unknown Artist",
            album: album ?? "Unknown Album",
            duration: seconds.isFinite ? max(0, seconds) : 0,
            artworkFileName: artworkName
        )
    }

    static func saveLyrics(_ text: String) throws -> String {
        let name = UUID().uuidString + ".lrc"
        try text.write(to: lyricsDirectory.appendingPathComponent(name), atomically: true, encoding: .utf8)
        return name
    }

    static func importLyrics(from sourceURL: URL) throws -> String {
        let access = sourceURL.startAccessingSecurityScopedResource()
        defer { if access { sourceURL.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: sourceURL)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
            throw NSError(domain: "IHORMusic", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to decode lyric file"])
        }
        let name = UUID().uuidString + ".lrc"
        try text.write(to: lyricsDirectory.appendingPathComponent(name), atomically: true, encoding: .utf8)
        return name
    }

    static func makeRemoteTrack(urlString: String, title: String, artist: String) throws -> Track {
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme), url.host != nil else {
            throw NSError(domain: "IHORMusic", code: 3, userInfo: [NSLocalizedDescriptionKey: "Enter a valid HTTP or HTTPS audio URL"])
        }
        let fallback = url.deletingPathExtension().lastPathComponent
        return Track(title: title.isEmpty ? fallback : title, artist: artist.isEmpty ? "Online Source" : artist,
                     fileName: "", remoteURLString: url.absoluteString)
    }

    static func removeFiles(for track: Track) {
        if !track.fileName.isEmpty { try? FileManager.default.removeItem(at: track.fileURL) }
        if let name = track.artworkFileName { try? FileManager.default.removeItem(at: artworkDirectory.appendingPathComponent(name)) }
        if let name = track.lyricsFileName { try? FileManager.default.removeItem(at: lyricsDirectory.appendingPathComponent(name)) }
    }
}

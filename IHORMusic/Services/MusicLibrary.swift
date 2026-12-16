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
        try FileManager.default.createDirectory(at: musicDirectory, withIntermediateDirectories: true)

        var keepImportedFile = false
        defer {
            if !keepImportedFile { try? FileManager.default.removeItem(at: destination) }
        }

        var coordinationError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinationError) { coordinatedURL in
            do {
                try FileManager.default.copyItem(at: coordinatedURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let copyError { throw copyError }
        guard FileManager.default.fileExists(atPath: destination.path) else {
            throw NSError(domain: "IHORMusic", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "The selected audio file could not be copied from Files. Please try again."])
        }
        let copiedAttributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        guard let copiedSize = copiedAttributes[.size] as? NSNumber, copiedSize.intValue > 0 else {
            throw NSError(domain: "IHORMusic", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "The selected audio file is empty or unavailable."])
        }

        let asset = AVURLAsset(url: destination)
        let isPlayable: Bool
        do {
            isPlayable = try await asset.load(.isPlayable)
        } catch {
            throw NSError(domain: "IHORMusic", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "Unable to read this audio file. Try importing the MP3 again."])
        }
        guard isPlayable else {
            try? FileManager.default.removeItem(at: destination)
            throw NSError(domain: "IHORMusic", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "This audio format cannot be played by iOS. Try MP3, M4A, AAC, WAV, AIFF or FLAC."])
        }

        // Metadata is optional: some valid audio files do not expose common metadata.
        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        let assetDuration = (try? await asset.load(.duration))
        let title = metadata.first(where: { $0.commonKey == .commonKeyTitle })?.stringValue
        let artist = metadata.first(where: { $0.commonKey == .commonKeyArtist })?.stringValue
        let album = metadata.first(where: { $0.commonKey == .commonKeyAlbumName })?.stringValue
        let seconds = assetDuration.map(CMTimeGetSeconds) ?? 0
        var artworkName: String?
        if let data = metadata.first(where: { $0.commonKey == .commonKeyArtwork })?.dataValue {
            let name = UUID().uuidString + ".art"
            do {
                try FileManager.default.createDirectory(at: artworkDirectory, withIntermediateDirectories: true)
                try data.write(to: artworkDirectory.appendingPathComponent(name), options: .atomic)
                artworkName = name
            } catch {
                artworkName = nil
            }
        }
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        keepImportedFile = true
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

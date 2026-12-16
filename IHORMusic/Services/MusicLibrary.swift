import Foundation
import AVFoundation
import UniformTypeIdentifiers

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

    static func importFile(from sourceURL: URL,
                           securityScopeAlreadyStarted: Bool = false) async throws -> ImportedTrack {
        let access = securityScopeAlreadyStarted ? false : sourceURL.startAccessingSecurityScopedResource()
        defer {
            if access { sourceURL.stopAccessingSecurityScopedResource() }
        }

        guard sourceURL.isFileURL else {
            throw NSError(domain: "IHORMusic", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "请选择 iPhone「文件」App 中的本地音频文件。"])
        }

        let fileExtension = sourceURL.pathExtension.lowercased()
        let knownAudioExtensions: Set<String> = [
            "mp3", "m4a", "aac", "wav", "wave", "aiff", "aif",
            "flac", "caf", "alac", "mp4", "m4p", "ogg", "oga", "opus"
        ]
        let conformsToAudio = UTType(filenameExtension: fileExtension)?.conforms(to: .audio) ?? false
        guard conformsToAudio || knownAudioExtensions.contains(fileExtension) else {
            throw NSError(domain: "IHORMusic", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: "所选文件不是受支持的音频文件（MP3、M4A、AAC、WAV、AIFF、FLAC 等）。"])
        }

        let directory = musicDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = UUID().uuidString + "-" + sourceURL.lastPathComponent
        let destination = directory.appendingPathComponent(fileName)

        var coordinationError: NSError?
        var copyError: Error?
        var didCopy = false
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinationError) { coordinatedURL in
            do {
                let values = try coordinatedURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile != false else {
                    throw NSError(domain: "IHORMusic", code: 7,
                                  userInfo: [NSLocalizedDescriptionKey: "所选项目不是普通文件。"])
                }
                if let size = values.fileSize, size <= 0 {
                    throw NSError(domain: "IHORMusic", code: 8,
                                  userInfo: [NSLocalizedDescriptionKey: "音频文件为空，请先在「文件」App 中下载完整文件。"])
                }
                try FileManager.default.copyItem(at: coordinatedURL, to: destination)
                didCopy = true
            } catch {
                copyError = error
            }
        }

        if let coordinationError {
            try? FileManager.default.removeItem(at: destination)
            throw coordinationError
        }
        if let copyError {
            try? FileManager.default.removeItem(at: destination)
            throw copyError
        }
        guard didCopy, FileManager.default.fileExists(atPath: destination.path) else {
            throw NSError(domain: "IHORMusic", code: 9,
                          userInfo: [NSLocalizedDescriptionKey: "系统未能读取所选文件。请先在「文件」App 中下载音频，再重新导入。"])
        }

        let asset = AVURLAsset(url: destination)
        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        let assetDuration = try? await asset.load(.duration)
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
        let cleanArtist = artist?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = album?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ImportedTrack(
            fileName: fileName,
            title: (cleanTitle?.isEmpty == false ? cleanTitle! : sourceURL.deletingPathExtension().lastPathComponent),
            artist: (cleanArtist?.isEmpty == false ? cleanArtist! : "Unknown Artist"),
            album: (cleanAlbum?.isEmpty == false ? cleanAlbum! : "Unknown Album"),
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

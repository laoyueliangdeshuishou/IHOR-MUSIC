import Foundation
import AVFoundation

enum MusicLibrary {
    static var musicDirectory: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Music", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func importFile(from sourceURL: URL) throws -> (fileName: String, title: String, duration: Double) {
        let access = sourceURL.startAccessingSecurityScopedResource()
        defer { if access { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileName = UUID().uuidString + "-" + sourceURL.lastPathComponent
        let destination = musicDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: sourceURL, to: destination)

        let asset = AVURLAsset(url: destination)
        let seconds = CMTimeGetSeconds(asset.duration)
        return (fileName, sourceURL.deletingPathExtension().lastPathComponent, seconds.isFinite ? seconds : 0)
    }
}

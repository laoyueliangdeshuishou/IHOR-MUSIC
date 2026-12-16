import Foundation
import Combine
import AVFoundation
import MediaPlayer
import UIKit

@MainActor
final class MusicPlayer: ObservableObject {
    static let shared = MusicPlayer()
    @Published private(set) var currentTrack: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var queue: [Track] = []
    @Published private(set) var queueIndex = 0
    @Published private(set) var playbackErrorMessage: String?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var itemStatusObservation: NSKeyValueObservation?
    var remotePlaybackRecovery: ((Track) -> Void)?
    var remoteTrackResolver: ((Track) async throws -> URL)?
    private var remoteResolveTask: Task<Void, Never>?

    private init() {
        configureAudioSession()
        configureRemoteCommands()
    }

    func play(_ track: Track, from tracks: [Track]? = nil) {
        if let tracks, !tracks.isEmpty {
            queue = tracks
            queueIndex = tracks.firstIndex(where: { $0.id == track.id }) ?? 0
        } else if let index = queue.firstIndex(where: { $0.id == track.id }) {
            queueIndex = index
        } else {
            queue = [track]
            queueIndex = 0
        }
        startOrResolve(track)
    }

    func replaceQueue(with tracks: [Track], startingAt index: Int = 0) {
        queue = tracks
        guard !tracks.isEmpty else { stop(); return }
        queueIndex = min(max(index, 0), tracks.count - 1)
        startOrResolve(tracks[queueIndex])
    }

    func playNext() {
        guard !queue.isEmpty else { return }
        queueIndex = (queueIndex + 1) % queue.count
        startOrResolve(queue[queueIndex])
    }

    func playPrevious() {
        guard !queue.isEmpty else { return }
        if progress > 3 { seek(to: 0); return }
        queueIndex = (queueIndex - 1 + queue.count) % queue.count
        startOrResolve(queue[queueIndex])
    }

    func togglePlayback() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
        updateNowPlaying()
    }

    func stop() {
        remoteResolveTask?.cancel()
        remoteResolveTask = nil
        removeObservers()
        player?.pause()
        player = nil
        currentTrack = nil
        isPlaying = false
        progress = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func seek(to value: Double) {
        player?.seek(to: CMTime(seconds: max(0, value), preferredTimescale: 600),
                     toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func startOrResolve(_ track: Track) {
        remoteResolveTask?.cancel()
        guard track.playbackURL == nil, track.neteaseTrackID != nil,
              let resolver = remoteTrackResolver else {
            start(track)
            return
        }
        player?.pause()
        currentTrack = track
        isPlaying = false
        playbackErrorMessage = nil
        progress = 0
        duration = track.duration
        let trackID = track.id
        remoteResolveTask = Task { [weak self, weak track] in
            do {
                guard let track else { return }
                let url = try await resolver(track)
                guard !Task.isCancelled, let self, self.currentTrack?.id == trackID else { return }
                track.remoteURLString = url.absoluteString
                self.start(track)
            } catch {
                guard !Task.isCancelled, let self, self.currentTrack?.id == trackID else { return }
                self.skipFailedRemoteTrack()
            }
        }
    }

    private func start(_ track: Track) {
        removeObservers()
        guard let url = track.playbackURL else {
            player?.pause()
            player?.replaceCurrentItem(with: nil)
            currentTrack = track
            playbackErrorMessage = "Audio file is missing or unavailable. Please import it again."
            isPlaying = false
            progress = 0
            duration = 0
            return
        }
        currentTrack = track
        playbackErrorMessage = nil
        progress = 0
        duration = track.duration
        track.lastPlayedAt = .now
        track.playCount += 1
        let item = AVPlayerItem(url: url)
        let trackID = track.id
        let isRemoteTrack = track.neteaseTrackID != nil
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard observedItem.status == .failed else { return }
            let errorText = observedItem.error?.localizedDescription
                ?? "This audio format could not be played. Try MP3, M4A, AAC, WAV, AIFF or FLAC."
            Task { @MainActor in
                guard let self, self.currentTrack?.id == trackID, !isRemoteTrack else { return }
                self.isPlaying = false
                self.playbackErrorMessage = errorText
            }
        }
        if player == nil { player = AVPlayer() }
        player?.replaceCurrentItem(with: item)
        player?.play()
        isPlaying = true
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
            object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.playNext() }
            }
        failureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let failedTrack = self.currentTrack else { return }
                    if failedTrack.neteaseTrackID != nil,
                       failedTrack.remotePlaybackRetryCount == 0,
                       let recovery = self.remotePlaybackRecovery {
                        failedTrack.remotePlaybackRetryCount = 1
                        recovery(failedTrack)
                    } else {
                        self.skipFailedRemoteTrack()
                    }
                }
            }
        addTimeObserver()
        updateNowPlaying()
    }

    func skipFailedRemoteTrack() {
        if queue.count > 1 {
            playNext()
            playbackErrorMessage = "这首歌暂时无法播放，已跳过。"
        } else {
            stop()
            playbackErrorMessage = "这首歌暂时无法播放。"
        }
    }

    private func removeObservers() {
        itemStatusObservation = nil
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        if let failureObserver {
            NotificationCenter.default.removeObserver(failureObserver)
            self.failureObserver = nil
        }
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { print("Audio session setup failed: \(error)") }
    }

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.play(); self?.isPlaying = true; self?.updateNowPlaying() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.pause(); self?.isPlaying = false; self?.updateNowPlaying() }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayback() }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNext() }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playPrevious() }
            return .success
        }
    }

    private func addTimeObserver() {
        timeObserver = player?.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.35, preferredTimescale: 600),
            queue: .main) { [weak self] time in
                Task { @MainActor in
                    guard let self else { return }
                    self.progress = time.seconds.isFinite ? max(0, time.seconds) : 0
                    if let seconds = self.player?.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 {
                        self.duration = seconds
                    }
                    self.updateNowPlaying()
                }
            }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: duration
        ]
        if let artworkURL = track.artworkURL, let image = UIImage(contentsOfFile: artworkURL.path) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

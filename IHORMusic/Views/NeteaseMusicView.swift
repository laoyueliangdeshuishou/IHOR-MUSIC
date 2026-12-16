import SwiftUI
import SwiftData
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

struct NeteaseMusicView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.modelContext) private var context
    @Query private var localTracks: [Track]
    @StateObject private var login = NeteaseLoginModel()
    @State private var keyword = ""
    @State private var searchResults: [MusicTrack] = []
    @State private var liked: [MusicTrack] = []
    @State private var playlists: [MusicPlaylist] = []
    @State private var selectedQuality: NeteaseQuality = .exhigh
    @State private var isSearching = false
    @State private var isLoadingLibrary = false
    @State private var errorMessage: String?
    @State private var lyricText: String?
    @State private var showLyrics = false

    private let source = NeteaseSource.shared

    var body: some View {
        navigationContent
    }

    private var navigationContent: some View {
        NavigationStack {
            musicList
        }
        .navigationTitle("网易云音乐")
        .searchable(text: $keyword, prompt: "搜索歌曲或歌手")
        .onSubmit(of: .search) { Task { await search() } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isSearching || isLoadingLibrary {
                    ProgressView()
                } else {
                    Button { Task { await search() } } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
        }
        .onAppear {
            configureRemotePlaybackRecovery()
            Task {
                await login.restoreSession()
                if login.isLoggedIn {
                    liked = await source.cachedLikedTracks()
                    playlists = await source.cachedUserPlaylists()
                }
            }
        }
        .onReceive(player.$playbackErrorMessage.compactMap { $0 }) { message in
            errorMessage = message
        }
        .onDisappear { login.cancelPolling() }
        .alert("网易云音乐", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(isPresented: $showLyrics) {
            NavigationStack {
                ScrollView {
                    Text(lyricText ?? "暂无歌词")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle("歌词")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成") { showLyrics = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var musicList: some View {
        List {
            accountSection
            playbackSection
            searchSection
            librarySections
            privacySection
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.035, green: 0.04, blue: 0.065))
    }

    private var playbackSection: some View {
        Section {
            Picker("播放音质", selection: $selectedQuality) {
                ForEach(NeteaseQuality.allCases) { quality in
                    Text(quality.title).tag(quality)
                }
            }
        } header: {
            Text("播放设置")
        }
    }

    @ViewBuilder
    private var searchSection: some View {
        if !searchResults.isEmpty {
            Section("搜索结果") {
                ForEach(searchResults) { track in
                    trackRow(track, in: searchResults)
                }
            }
        }
    }

    @ViewBuilder
    private var librarySections: some View {
        if login.isLoggedIn {
            likedSection
            playlistsSection
        }
    }

    private var likedSection: some View {
        Section {
            Button {
                Task { await loadPersonalLibrary() }
            } label: {
                Label("同步我的红心歌曲", systemImage: "heart.fill")
            }
            ForEach(liked) { track in
                trackRow(track, in: liked)
            }
        } header: {
            Text("我喜欢的音乐")
        }
    }

    private var playlistsSection: some View {
        Section("我的歌单") {
            if playlists.isEmpty {
                Button("加载我的歌单") { Task { await loadPlaylists() } }
            } else {
                ForEach(playlists) { playlist in
                    playlistLink(playlist)
                }
            }
        }
    }

    private func playlistLink(_ playlist: MusicPlaylist) -> some View {
        NavigationLink {
            NeteasePlaylistDetailView(playlist: playlist, quality: selectedQuality)
        } label: {
            HStack(spacing: 12) {
                AsyncImage(url: playlist.coverURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(.white.opacity(0.08))
                        .overlay(Image(systemName: "music.note.list"))
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(playlist.name).lineLimit(1)
                    Text("\(playlist.trackCount) 首 · \(playlist.creator)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var privacySection: some View {
        Section {
            Text("非官方接口，仅供个人自用。登录 Cookie 仅保存在本机 Keychain，不会上传到第三方服务器。歌曲可用性取决于网易云接口、账号权限、地区及版权。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func configureRemotePlaybackRecovery() {
        let musicPlayer = player
        musicPlayer.remoteTrackResolver = { track in
            guard let trackID = track.neteaseTrackID else { throw NeteaseError.missingStream }
            return try await NeteaseSource.shared.streamURL(
                trackID: trackID, quality: selectedQuality.rawValue
            )
        }
        musicPlayer.remotePlaybackRecovery = { [weak musicPlayer] failedTrack in
            guard let trackID = failedTrack.neteaseTrackID else {
                musicPlayer?.playNext()
                return
            }
            Task { @MainActor in
                do {
                    let refreshed = try await NeteaseSource.shared.streamURL(
                        trackID: trackID,
                        quality: NeteaseQuality.exhigh.rawValue
                    )
                    failedTrack.remoteURLString = refreshed.absoluteString
                    musicPlayer?.play(failedTrack)
                } catch {
                    musicPlayer?.skipFailedRemoteTrack()
                }
            }
        }
    }

    @ViewBuilder
    private var accountSection: some View {
        Section("网易云账号") {
            if let account = login.account {
                Label(account.nickname, systemImage: "person.crop.circle.fill")
                Text("UID：\(account.userID)").font(.caption).foregroundStyle(.secondary)
                Button(role: .destructive) {
                    Task {
                        await login.logout()
                        liked = []
                        playlists = []
                    }
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } else {
                Text(login.statusText).font(.subheadline).foregroundStyle(.secondary)
                if let payload = login.qrPayload {
                    if let image = qrImage(for: payload) {
                        HStack {
                            Spacer()
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 210, height: 210)
                                .padding(12)
                                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                            Spacer()
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 38))
                            Text("二维码生成失败，请刷新")
                                .font(.caption)
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 210)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                    Button("取消扫码") { login.cancelPolling() }
                    Button("刷新二维码") { Task { await login.startQRCode() } }
                } else {
                    Button {
                        Task { await login.startQRCode() }
                    } label: {
                        Label("使用二维码登录", systemImage: "qrcode")
                    }
                    .disabled(login.isLoading)
                }
            }
            if let message = login.errorMessage {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func qrImage(for payload: NeteaseQRPayload) -> UIImage? {
        if let data = payload.imageData, let image = UIImage(data: data) { return image }
        guard let data = payload.qrURL.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let context = CIContext()
        guard let cgImage = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func search() async {
        let term = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        do {
            searchResults = try await source.search(keyword: term)
            if searchResults.isEmpty { errorMessage = "没有找到匹配歌曲。" }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadPersonalLibrary() async {
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }
        do { liked = try await source.likedTracks() }
        catch { if liked.isEmpty { errorMessage = error.localizedDescription } }
    }

    private func loadPlaylists() async {
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }
        do { playlists = try await source.userPlaylists() }
        catch { if playlists.isEmpty { errorMessage = error.localizedDescription } }
    }

    @ViewBuilder
    private func trackRow(_ track: MusicTrack, in collection: [MusicTrack]) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: track.artworkURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08))
                    .overlay(Image(systemName: "music.note"))
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {
                Task { await showLyricsFor(track) }
            } label: {
                Image(systemName: "quote.bubble").foregroundStyle(.secondary)
            }
            Button {
                Task { await play(track, in: collection) }
            } label: {
                Image(systemName: "play.circle.fill").font(.title2)
            }
        }
        .padding(.vertical, 3)
    }

    private func showLyricsFor(_ track: MusicTrack) async {
        do {
            lyricText = try await source.lyrics(trackID: track.id)
            showLyrics = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func play(_ track: MusicTrack, in collection: [MusicTrack]) async {
        do {
            let url = try await source.streamURL(trackID: track.id, quality: selectedQuality.rawValue)
            let artworkName = await MusicLibrary.cacheArtwork(from: track.artworkURL)
            let item = Track(title: track.title, artist: track.artist, album: track.album,
                             fileName: "", duration: track.duration, remoteURLString: url.absoluteString,
                             artworkFileName: artworkName, neteaseTrackID: track.id)
            context.insert(item)
            var queue = collection.map { entry in
                Track(title: entry.title, artist: entry.artist, album: entry.album,
                      fileName: "", duration: entry.duration, neteaseTrackID: entry.id)
            }
            let selectedIndex = collection.firstIndex(where: { $0.id == track.id }) ?? 0
            if queue.indices.contains(selectedIndex) { queue[selectedIndex] = item }
            player.replaceQueue(with: queue.isEmpty ? [item] : queue, startingAt: selectedIndex)
            if let text = try? await source.lyrics(trackID: track.id) {
                item.lyricsFileName = try? MusicLibrary.saveLyrics(text)
                lyricText = text
            }
        } catch {
            if let local = localTracks.first(where: {
                $0.title.localizedCaseInsensitiveCompare(track.title) == .orderedSame &&
                $0.artist.localizedCaseInsensitiveCompare(track.artist) == .orderedSame
            }) {
                player.play(local, from: localTracks)
                errorMessage = "网易云暂时无法播放，已切换到本地音乐。"
                return
            }
            do {
                let apple = try await OnlineCatalogService.search("\(track.title) \(track.artist)")
                if let preview = apple.first(where: { $0.previewUrl != nil })?.previewUrl {
                    let fallback = Track(title: track.title, artist: track.artist, album: track.album,
                                         fileName: "", duration: 30, remoteURLString: preview.absoluteString)
                    context.insert(fallback)
                    player.play(fallback)
                    errorMessage = "网易云暂时无法播放，已切换到 iTunes 试听片段。"
                } else {
                    errorMessage = "这首歌暂时无法播放，也没有找到可用的试听片段。"
                }
            } catch {
                errorMessage = "网易云暂时无法播放；请检查网络，或尝试本地音乐和 iTunes 试听。"
            }
        }
    }
}

struct NeteasePlaylistDetailView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.modelContext) private var context
    @Query private var localTracks: [Track]
    let playlist: MusicPlaylist
    let quality: NeteaseQuality
    @State private var tracks: [MusicTrack] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    private let source = NeteaseSource.shared

    var body: some View {
        List {
            if isLoading {
                HStack { Spacer(); ProgressView("正在加载歌单"); Spacer() }
            }
            ForEach(tracks) { track in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button {
                        Task { await showLyrics(track) }
                    } label: { Image(systemName: "quote.bubble") }
                    Button {
                        Task { await play(track, in: tracks) }
                    } label: { Image(systemName: "play.circle.fill").font(.title2) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.035, green: 0.04, blue: 0.065))
        .navigationTitle(playlist.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(isLoading)
            }
        }
        .refreshable { await refresh() }
        .task { await load() }
        .alert("网易云音乐", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func load() async {
        // Show the previous cache immediately, then refresh it so playlists
        // truncated by older builds are repaired without requiring a manual tap.
        let cached = await source.cachedPlaylistTracks(id: playlist.id)
        if !cached.isEmpty {
            tracks = cached
            isLoading = false
        }
        await refresh()
    }

    private func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do { tracks = try await source.playlistTracks(id: playlist.id) }
        catch { if tracks.isEmpty { errorMessage = error.localizedDescription } }
    }

    private func showLyrics(_ track: MusicTrack) async {
        do {
            let text = try await source.lyrics(trackID: track.id)
            errorMessage = text ?? "暂无歌词"
        } catch { errorMessage = error.localizedDescription }
    }

    private func play(_ track: MusicTrack, in collection: [MusicTrack]) async {
        do {
            let url = try await source.streamURL(trackID: track.id, quality: quality.rawValue)
            let artworkName = await MusicLibrary.cacheArtwork(from: track.artworkURL)
            let item = Track(title: track.title, artist: track.artist, album: track.album,
                             fileName: "", duration: track.duration, remoteURLString: url.absoluteString,
                             artworkFileName: artworkName, neteaseTrackID: track.id)
            context.insert(item)
            var queue = collection.map { entry in
                Track(title: entry.title, artist: entry.artist, album: entry.album,
                      fileName: "", duration: entry.duration, neteaseTrackID: entry.id)
            }
            let selectedIndex = collection.firstIndex(where: { $0.id == track.id }) ?? 0
            if queue.indices.contains(selectedIndex) { queue[selectedIndex] = item }
            player.replaceQueue(with: queue.isEmpty ? [item] : queue, startingAt: selectedIndex)
            if let text = try? await source.lyrics(trackID: track.id) {
                item.lyricsFileName = try? MusicLibrary.saveLyrics(text)
            }
        } catch {
            if let local = localTracks.first(where: { $0.title == track.title && $0.artist == track.artist }) {
                player.play(local, from: localTracks)
                errorMessage = "网易云暂时无法播放，已切换到本地音乐。"
                return
            }
            do {
                let apple = try await OnlineCatalogService.search("\(track.title) \(track.artist)")
                if let preview = apple.first(where: { $0.previewUrl != nil })?.previewUrl {
                    let fallback = Track(title: track.title, artist: track.artist, album: track.album,
                                         fileName: "", duration: 30, remoteURLString: preview.absoluteString)
                    context.insert(fallback)
                    player.play(fallback)
                    errorMessage = "网易云暂时无法播放，已切换到 iTunes 试听片段。"
                } else {
                    errorMessage = "这首歌暂时无法播放，也没有找到可用的试听片段。"
                }
            } catch {
                errorMessage = "网易云暂时无法播放，请检查网络或尝试本地音乐。"
            }
        }
    }
}

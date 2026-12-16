import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

private enum IHORPalette {
    static let background = Color(red: 0.035, green: 0.04, blue: 0.065)
    static let muted = Color.white.opacity(0.55)
    static let accents: [[Color]] = [
        [Color(red: 0.18, green: 0.35, blue: 0.62), Color(red: 0.05, green: 0.10, blue: 0.24)],
        [Color(red: 0.48, green: 0.22, blue: 0.43), Color(red: 0.12, green: 0.06, blue: 0.18)],
        [Color(red: 0.12, green: 0.43, blue: 0.40), Color(red: 0.035, green: 0.13, blue: 0.17)],
        [Color(red: 0.62, green: 0.34, blue: 0.17), Color(red: 0.18, green: 0.08, blue: 0.06)],
        [Color(red: 0.34, green: 0.30, blue: 0.62), Color(red: 0.09, green: 0.08, blue: 0.22)]
    ]
}

struct RootTabView: View {
    @EnvironmentObject private var player: MusicPlayer
    @State private var selectedTab = 0
    @State private var showingNowPlaying = false
    @AppStorage("appLanguage") private var appLanguage = "system"

    var body: some View {
        TabView(selection: $selectedTab) {
            tabContent(DiscoverView()).tabItem { Label("Discover", systemImage: "sparkles") }.tag(0)
            tabContent(OnlineSearchView()).tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(4)
            tabContent(LibraryView()).tabItem { Label("Library", systemImage: "square.stack.3d.up") }.tag(1)
            tabContent(PlayerHomeView()).tabItem { Label("Player", systemImage: "waveform") }.tag(2)
            tabContent(SettingsView()).tabItem { Label("Settings", systemImage: "slider.horizontal.3") }.tag(3)
        }
        .tint(.white)
        .sheet(isPresented: $showingNowPlaying) { NowPlayingView() }
        .environment(\.locale, AppLanguage.locale(for: appLanguage))
        .preferredColorScheme(.dark)
    }

    private func tabContent<Content: View>(_ content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if player.currentTrack != nil && selectedTab != 2 {
                MiniPlayerView { showingNowPlaying = true }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .background(IHORPalette.background.opacity(0.98))
            }
        }
    }
}

struct DiscoverView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.modelContext) private var context
    @Query(sort: \Track.dateAdded, order: .reverse) private var tracks: [Track]
    @State private var showingURLSheet = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("IHOR").font(.system(size: 12, weight: .black, design: .rounded)).tracking(5).foregroundStyle(.white.opacity(0.55))
                            Text("MUSIC").font(.system(size: 29, weight: .black, design: .rounded)).tracking(1.5)
                        }
                        Spacer()
                        Button { showingURLSheet = true } label: {
                            Image(systemName: "link.badge.plus").font(.system(size: 17, weight: .semibold))
                                .frame(width: 44, height: 44).background(.white.opacity(0.08), in: Circle())
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("YOUR SOUND.").font(.system(size: 11, weight: .bold)).tracking(3).foregroundStyle(.white.opacity(0.48))
                        Text("A world in\nfull colour.").font(.system(size: 42, weight: .bold, design: .rounded)).tracking(-1.5).lineSpacing(-3)
                        Text("Your collection, reimagined in space.").font(.subheadline).foregroundStyle(IHORPalette.muted)
                    }
                    if !tracks.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeading(title: "THE COVER WALL", subtitle: "YOUR COLLECTION IN 3D")
                            AlbumWallView(tracks: tracks) { player.play($0, from: tracks) }
                        }
                    } else {
                        EmptyHeroCard()
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: "RECENTLY ADDED", subtitle: "\(tracks.count) TRACKS")
                        if tracks.isEmpty {
                            Text("Import music from your iPhone to begin building your wall.")
                                .font(.subheadline).foregroundStyle(IHORPalette.muted).padding(.vertical, 12)
                        } else {
                            ForEach(tracks.prefix(6)) { track in
                                TrackRow(track: track) { player.play(track, from: tracks) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 32)
            }
            .background(IHORPalette.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingURLSheet) {
                AddStreamSheet { context.insert($0) }
                    .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
            }
        }
    }
}

struct EmptyHeroCard: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 30).fill(
                LinearGradient(colors: [Color(red: 0.20, green: 0.25, blue: 0.42), Color(red: 0.07, green: 0.08, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Circle().fill(.white.opacity(0.08)).frame(width: 210).blur(radius: 3).offset(x: 180, y: -70)
            VStack(alignment: .leading, spacing: 12) {
                Text("THE FIRST NOTE").font(.caption2.weight(.bold)).tracking(2).foregroundStyle(.white.opacity(0.55))
                Text("Your music.\nYour universe.").font(.system(size: 31, weight: .bold, design: .rounded))
                Text("Start with a song. Build a world around it.").font(.subheadline).foregroundStyle(.white.opacity(0.68))
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.to.line").font(.caption.bold())
                    Text("IMPORT YOUR FIRST TRACK").font(.caption2.bold()).tracking(1)
                }.padding(.top, 8)
            }.padding(24)
        }
        .frame(height: 236).clipShape(RoundedRectangle(cornerRadius: 30))
    }
}

struct AlbumWallView: View {
    let tracks: [Track]
    let play: (Track) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 17) {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    Button { play(track) } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            AlbumCoverArt(track: track, index: index)
                                .frame(width: 218, height: 218)
                                .clipShape(RoundedRectangle(cornerRadius: 24))
                                .shadow(color: IHORPalette.accents[index % IHORPalette.accents.count][0].opacity(0.26), radius: 22, y: 12)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(track.artist).font(.caption).foregroundStyle(IHORPalette.muted).lineLimit(1)
                            }.padding(.horizontal, 3)
                        }.frame(width: 218, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content.scaleEffect(phase.isIdentity ? 1 : 0.86)
                            .rotation3DEffect(.degrees(phase.value * 27), axis: (x: 0, y: 1, z: 0), perspective: 0.72)
                            .opacity(phase.isIdentity ? 1 : 0.78)
                    }
                }
            }.padding(.horizontal, 2).padding(.vertical, 8)
        }
    }
}

struct AlbumCoverArt: View {
    let track: Track
    var index: Int = 0
    private var palette: [Color] { IHORPalette.accents[index % IHORPalette.accents.count] }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().stroke(.white.opacity(0.12), lineWidth: 1)
                    .frame(width: geometry.size.width * 0.82)
                    .offset(x: geometry.size.width * 0.25, y: -geometry.size.height * 0.18)
                Circle().fill(.white.opacity(0.08)).frame(width: geometry.size.width * 0.62)
                    .blur(radius: 1).offset(x: geometry.size.width * 0.25, y: -geometry.size.height * 0.18)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("IHOR / AUDIO").font(.system(size: 8, weight: .black, design: .rounded)).tracking(2)
                        Spacer()
                        Image(systemName: "waveform").font(.caption)
                    }.foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Text(String(track.title.prefix(1)).uppercased())
                        .font(.system(size: geometry.size.width * 0.58, weight: .black, design: .rounded))
                        .minimumScaleFactor(0.4).lineLimit(1).foregroundStyle(.white.opacity(0.92))
                    Text(track.title.uppercased()).font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.5).lineLimit(2).foregroundStyle(.white.opacity(0.8))
                    Text(track.artist.uppercased()).font(.system(size: 8, weight: .medium))
                        .tracking(1).lineLimit(1).foregroundStyle(.white.opacity(0.55)).padding(.top, 5)
                }.padding(18)
            }
            .overlay {
                if let url = track.artworkURL, let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped().overlay(.black.opacity(0.18))
                }
            }
        }
    }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var player: MusicPlayer
    @Query(sort: \Track.dateAdded, order: .reverse) private var tracks: [Track]
    @State private var importing = false
    @State private var isImportingFiles = false
    @State private var importProgress = ""
    @State private var importError: String?
    @State private var query = ""

    private var filteredTracks: [Track] {
        guard !query.isEmpty else { return tracks }
        return tracks.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.artist.localizedCaseInsensitiveContains(query) ||
            $0.album.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if isImportingFiles {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(importProgress.isEmpty ? "正在导入音乐…" : importProgress)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                if filteredTracks.isEmpty {
                    ContentUnavailableView("No music yet", systemImage: "music.note.list",
                        description: Text("Import audio files stored on your iPhone, or add a direct stream URL."))
                        .listRowBackground(Color.clear)
                }
                ForEach(filteredTracks) { track in
                    TrackRow(track: track) { player.play(track, from: filteredTracks) }.listRowBackground(Color.clear)
                }
                .onDelete { offsets in
                    for track in offsets.map({ filteredTracks[$0] }) {
                        if player.currentTrack?.id == track.id { player.stop() }
                        MusicLibrary.removeFiles(for: track)
                        context.delete(track)
                    }
                }
            }
            .scrollContentBackground(.hidden).background(IHORPalette.background)
            .navigationTitle("Your Library").searchable(text: $query, prompt: "Songs, artists, albums")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: {
                        if isImportingFiles {
                            ProgressView()
                        } else {
                            Image(systemName: "plus.circle.fill").font(.title2)
                        }
                    }
                    .disabled(isImportingFiles)
                }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: supportedAudioTypes,
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .alert("Import issue", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK", role: .cancel) { importError = nil }
            } message: { Text(importError ?? "") }
        }
    }

    private var supportedAudioTypes: [UTType] {
        var types: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff]
        if let flac = UTType(filenameExtension: "flac") {
            types.append(flac)
        }
        return types
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importError = "文件选择失败：\(error.localizedDescription)"
            return
        case .success(let urls):
            guard !urls.isEmpty else {
                importError = "没有选择任何音频文件。"
                return
            }
            guard !isImportingFiles else { return }

            // Start access while still inside the document-picker completion callback.
            // Pass the actual result so a failed start is retried by MusicLibrary.
            let scopedURLs = urls.map { url in
                (url: url, accessStarted: url.startAccessingSecurityScopedResource())
            }
            isImportingFiles = true
            importProgress = "准备导入 \(urls.count) 个文件…"

            Task { @MainActor in
                defer {
                    for item in scopedURLs where item.accessStarted {
                        item.url.stopAccessingSecurityScopedResource()
                    }
                    isImportingFiles = false
                    importProgress = ""
                }

                var importedTracks: [Track] = []
                var failures: [String] = []

                for (index, item) in scopedURLs.enumerated() {
                    importProgress = "正在导入 \(index + 1)/\(scopedURLs.count)：\(item.url.lastPathComponent)"
                    do {
                        let imported = try await Task.detached(priority: .userInitiated) {
                            try await MusicLibrary.importFile(
                                from: item.url,
                                securityScopeAlreadyAccessed: item.accessStarted
                            )
                        }.value
                        let track = Track(
                            title: imported.title,
                            artist: imported.artist,
                            album: imported.album,
                            fileName: imported.fileName,
                            duration: imported.duration,
                            artworkFileName: imported.artworkFileName
                        )
                        context.insert(track)
                        importedTracks.append(track)
                    } catch {
                        failures.append("\(item.url.lastPathComponent)：\(error.localizedDescription)")
                    }
                }

                do {
                    try context.save()
                } catch {
                    for track in importedTracks {
                        MusicLibrary.removeFiles(for: track)
                        context.delete(track)
                    }
                    importError = "文件已复制，但音乐库保存失败：\(error.localizedDescription)"
                    return
                }

                if !failures.isEmpty {
                    let summary = importedTracks.isEmpty
                        ? "没有文件成功导入。"
                        : "成功导入 \(importedTracks.count) 个文件。"
                    importError = summary + "\n" + failures.prefix(5).joined(separator: "\n")
                } else {
                    importError = "成功导入 \(importedTracks.count) 个音乐文件。"
                }
            }
        }
    }
}

struct PlayerHomeView: View {
    @EnvironmentObject private var player: MusicPlayer
    @State private var showingQueue = false
    @State private var showingLyrics = false

    var body: some View {
        NavigationStack {
            Group {
                if player.currentTrack != nil {
                    NowPlayingContent(showingQueue: $showingQueue, showingLyrics: $showingLyrics)
                } else {
                    ContentUnavailableView("Nothing playing", systemImage: "waveform",
                        description: Text("Choose an album from Discover or a track from your Library."))
                }
            }
            .background(IHORPalette.background).navigationTitle("Now Playing")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingQueue = true } label: { Image(systemName: "list.bullet") }
                }
            }
            .sheet(isPresented: $showingQueue) { QueueSheet().presentationDetents([.medium, .large]) }
            .sheet(isPresented: $showingLyrics) { LyricsSheet().presentationDetents([.medium, .large]) }
        }
    }
}

struct NowPlayingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingQueue = false
    @State private var showingLyrics = false

    var body: some View {
        NavigationStack {
            NowPlayingContent(showingQueue: $showingQueue, showingLyrics: $showingLyrics)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button { showingQueue = true } label: { Image(systemName: "list.bullet") } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
                .sheet(isPresented: $showingQueue) { QueueSheet().presentationDetents([.medium, .large]) }
                .sheet(isPresented: $showingLyrics) { LyricsSheet().presentationDetents([.medium, .large]) }
        }
    }
}

struct NowPlayingContent: View {
    @EnvironmentObject private var player: MusicPlayer
    @Binding var showingQueue: Bool
    @Binding var showingLyrics: Bool
    @AppStorage("dynamicPlayerBackground") private var dynamicBackground = true
    private var palette: [Color] { IHORPalette.accents[(player.currentTrack?.title.count ?? 0) % IHORPalette.accents.count] }

    var body: some View {
        ZStack {
            IHORPalette.background.ignoresSafeArea()
            if dynamicBackground {
                LinearGradient(colors: [palette[0].opacity(0.30), IHORPalette.background, IHORPalette.background],
                    startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    if let track = player.currentTrack {
                        AlbumCoverArt(track: track, index: track.title.count)
                            .aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 28))
                            .shadow(color: palette[0].opacity(0.28), radius: 32, y: 16).padding(.horizontal, 28)
                        VStack(spacing: 7) {
                            Text(track.title).font(.title2.bold()).lineLimit(1)
                            Text(track.artist).font(.subheadline).foregroundStyle(IHORPalette.muted)
                        }
                    }
                    VStack(spacing: 8) {
                        Slider(value: Binding(get: { player.progress }, set: { player.seek(to: $0) }),
                            in: 0...max(player.duration, 1)).tint(.white)
                        HStack { Text(time(player.progress)); Spacer(); Text(time(player.duration)) }
                            .font(.caption2.monospacedDigit()).foregroundStyle(IHORPalette.muted)
                    }.padding(.horizontal, 28)
                    HStack(spacing: 38) {
                        Button { player.playPrevious() } label: { Image(systemName: "backward.end.fill").font(.title2) }
                        Button { player.togglePlayback() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title2.bold()).foregroundStyle(.black).frame(width: 72, height: 72).background(.white, in: Circle())
                        }
                        Button { player.playNext() } label: { Image(systemName: "forward.end.fill").font(.title2) }
                    }.buttonStyle(.plain)
                    HStack(spacing: 30) {
                        Button { showingLyrics = true } label: { Label("Lyrics", systemImage: "quote.bubble") }
                        Button { showingQueue = true } label: { Label("Queue", systemImage: "list.bullet") }
                    }.font(.subheadline.weight(.medium)).foregroundStyle(IHORPalette.muted)
                }.padding(.top, 16).padding(.bottom, 28)
            }
        }
    }

    private func time(_ value: Double) -> String {
        guard value.isFinite else { return "0:00" }
        return String(format: "%d:%02d", Int(value) / 60, Int(value) % 60)
    }
}

struct LyricsSheet: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var errorMessage: String?
    @State private var autoMatching = false
    private var lines: [LyricLine] { guard let track = player.currentTrack else { return [] }; return LyricsService.load(for: track) }
    private var activeLine: Int { lines.lastIndex(where: { $0.time <= player.progress }) ?? 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                if lines.isEmpty {
                    ContentUnavailableView("No lyrics yet", systemImage: "quote.bubble",
                        description: Text("Import an .lrc lyric file for this track.")).frame(minHeight: 300)
                } else {
                    VStack(spacing: 22) {
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(index == activeLine ? .title3.bold() : .body)
                                .foregroundStyle(index == activeLine ? .white : .white.opacity(0.42))
                                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        }
                    }.padding(28)
                }
            }
            .background(IHORPalette.background).navigationTitle("Lyrics").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { Task { await matchLyrics() } } label: { if autoMatching { ProgressView() } else { Image(systemName: "sparkles.magnifyingglass") } }.disabled(autoMatching || player.currentTrack == nil)
                    Button { importing = true } label: { Image(systemName: "square.and.arrow.down") }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText], allowsMultipleSelection: false) { result in
                do {
                    guard let track = player.currentTrack, let url = try result.get().first else { return }
                    track.lyricsFileName = try MusicLibrary.importLyrics(from: url)
                } catch { errorMessage = error.localizedDescription }
            }
            .alert("Lyrics import failed", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    @MainActor
    private func matchLyrics() async {
        guard let track = player.currentTrack else { return }
        autoMatching = true
        defer { autoMatching = false }
        do {
            if track.lyricsFileName != nil { return }
            guard let text = try await OnlineLyricsService.fetch(title: track.title, artist: track.artist, album: track.album, duration: track.duration) else {
                errorMessage = "没有找到匹配歌词，请尝试手动导入 LRC。"
                return
            }
            track.lyricsFileName = try MusicLibrary.saveLyrics(text)
        } catch { errorMessage = error.localizedDescription }
    }
}

struct QueueSheet: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                    Button {
                        player.play(track)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Text(String(format: "%02d", index + 1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title).foregroundStyle(.primary).lineLimit(1)
                                Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if player.currentTrack?.id == track.id { Image(systemName: "waveform").foregroundStyle(.tint) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(IHORPalette.background)
            .navigationTitle("Up Next")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

struct AddStreamSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (Track) -> Void
    @State private var url = ""
    @State private var title = ""
    @State private var artist = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Stream URL") {
                    TextField("https://example.com/audio.mp3", text: $url)
                        .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    TextField("Track title (optional)", text: $title)
                    TextField("Artist (optional)", text: $artist)
                }
                Section {
                    Text("Direct HTTP(S) audio streams are supported. Third-party catalog APIs can be added through the provider interface once a service endpoint and credentials are selected.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden).background(IHORPalette.background)
            .navigationTitle("Add Stream")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") {
                        do { onAdd(try MusicLibrary.makeRemoteTrack(urlString: url, title: title, artist: artist)); dismiss() }
                        catch { errorMessage = error.localizedDescription }
                    }.disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Invalid stream", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }
}

struct SettingsView: View {
    @AppStorage("dynamicPlayerBackground") private var dynamicBackground = true
    @AppStorage("appLanguage") private var appLanguage = "system"
    @AppStorage("neteaseGatewayURL") private var gatewayURL = ""
    @State private var gatewayToken = ""
    @State private var gatewayMessage: String?

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Language") {
                    Picker("App language", selection: $appLanguage) {
                        Text("Follow System").tag("system")
                        Text("English").tag("en")
                        Text("简体中文").tag("zh-Hans")
                    }
                }
                Section("Playback") {
                    Toggle("Dynamic player background", isOn: $dynamicBackground)
                    Label("Background audio", systemImage: "moon.zzz")
                    Label("Lock Screen & Bluetooth controls", systemImage: "airplayaudio")
                    Label("Lossless file import", systemImage: "waveform")
                }
                Section("Music sources") {
                    Label("Direct HTTP(S) streams", systemImage: "link")
                    Label("Third-party provider interface", systemImage: "puzzlepiece.extension")
                }
                Section("网易云兼容服务") {
                    TextField("HTTPS 服务地址", text: $gatewayURL).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    SecureField("访问令牌", text: $gatewayToken)
                    Button("保存服务配置") {
                        guard gatewayURL.lowercased().hasPrefix("https://") else { gatewayMessage = "服务地址必须使用 HTTPS。"; return }
                        guard !gatewayToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { gatewayMessage = "请输入访问令牌。"; return }
                        do { try SecureStore.set(gatewayToken, account: "apiToken"); gatewayMessage = "服务配置已保存。" }
                        catch { gatewayMessage = error.localizedDescription }
                    }
                    Text("令牌保存在 iPhone 钥匙串中，不会写入普通偏好设置。").font(.caption2).foregroundStyle(.secondary)
                }
                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Bundle ID", value: "com.ihor.music")
                    LabeledContent("Build", value: buildNumber)
                }
            }
            .scrollContentBackground(.hidden).background(IHORPalette.background).navigationTitle("Settings")
            .onAppear { gatewayToken = SecureStore.get(account: "apiToken") ?? "" }
            .alert("服务配置", isPresented: Binding(get: { gatewayMessage != nil }, set: { if !$0 { gatewayMessage = nil } })) {
                Button("好", role: .cancel) { gatewayMessage = nil }
            } message: { Text(gatewayMessage ?? "") }
        }
    }
}

struct SectionHeading: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(subtitle).font(.system(size: 9, weight: .bold)).tracking(2).foregroundStyle(IHORPalette.muted)
            Text(title).font(.system(size: 19, weight: .bold, design: .rounded)).tracking(0.5)
        }
    }
}

struct TrackRow: View {
    let track: Track
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                AlbumCoverArt(track: track, index: track.title.count)
                    .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(track.artist).font(.caption).foregroundStyle(IHORPalette.muted).lineLimit(1)
                }
                Spacer()
                Image(systemName: "play.circle").font(.title2).foregroundStyle(.white.opacity(0.65))
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct MiniPlayerView: View {
    @EnvironmentObject private var player: MusicPlayer
    let open: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            if let track = player.currentTrack {
                AlbumCoverArt(track: track, index: track.title.count)
                    .frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 9))
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.currentTrack?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(player.currentTrack?.artist ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            Button { player.playPrevious() } label: { Image(systemName: "backward.end.fill").font(.caption) }.buttonStyle(.plain)
            Button { player.togglePlayback() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 34, height: 38)
            }.buttonStyle(.plain)
            Button { player.playNext() } label: { Image(systemName: "forward.end.fill").font(.caption) }.buttonStyle(.plain)
        }
        .padding(9).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17))
        .overlay(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Capsule().fill(.white.opacity(0.8))
                    .frame(width: proxy.size.width * min(1, max(0, player.progress / max(player.duration, 1))), height: 2)
            }.frame(height: 2).padding(.horizontal, 10)
        }
    }
}

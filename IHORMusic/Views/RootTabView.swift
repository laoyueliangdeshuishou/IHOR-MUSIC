import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct RootTabView: View {
    @EnvironmentObject private var player: MusicPlayer
    @State private var selectedTab = 0
    @State private var showingNowPlaying = false

    var body: some View {
        TabView(selection: $selectedTab) {
            ListenView()
                .tabItem { Label("Listen", systemImage: "waveform") }
                .tag(0)
            LibraryView()
                .tabItem { Label("Library", systemImage: "square.stack") }
                .tag(1)
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(2)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
                .tag(3)
        }
        .tint(.white)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if player.currentTrack != nil {
                MiniPlayerView { showingNowPlaying = true }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
            }
        }
        .sheet(isPresented: $showingNowPlaying) { NowPlayingView() }
    }
}

struct ListenView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Query(sort: \Track.dateAdded, order: .reverse) private var tracks: [Track]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOUR SOUND,").font(.system(size: 12, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(.secondary)
                        Text("Your world.").font(.system(size: 38, weight: .bold, design: .rounded))
                    }
                    ZStack(alignment: .bottomLeading) {
                        RoundedRectangle(cornerRadius: 28).fill(LinearGradient(colors: [Color(red: 0.28, green: 0.30, blue: 0.48), Color(red: 0.08, green: 0.09, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Circle().fill(.white.opacity(0.08)).frame(width: 210).blur(radius: 2).offset(x: 170, y: -70)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("IHOR MUSIC").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.white.opacity(0.7))
                            Text("Every track\nhas a story.").font(.system(size: 30, weight: .bold, design: .rounded))
                            Text("Build a library that sounds like you.").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        }.padding(24)
                    }.frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 28))
                    HStack {
                        Text("Recently added").font(.title2.bold())
                        Spacer()
                        Text("\(tracks.count) TRACKS").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    if tracks.isEmpty {
                        ContentUnavailableView("Your library is waiting", systemImage: "music.note.list", description: Text("Import your first tracks from the Library tab."))
                    } else {
                        ForEach(tracks.prefix(5)) { track in
                            TrackRow(track: track) { player.play(track) }
                        }
                    }
                }.padding(20)
            }
            .background(Color(uiColor: .systemBackground))
            .navigationBarHidden(true)
        }
    }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var player: MusicPlayer
    @Query(sort: \Track.dateAdded, order: .reverse) private var tracks: [Track]
    @State private var importing = false
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            List {
                if tracks.isEmpty {
                    ContentUnavailableView("No music yet", systemImage: "music.note", description: Text("Import audio files stored on your iPhone."))
                        .listRowBackground(Color.clear)
                }
                ForEach(tracks) { track in
                    TrackRow(track: track) { player.play(track) }
                        .listRowBackground(Color.clear)
                }
                .onDelete { offsets in offsets.map { tracks[$0] }.forEach(context.delete) }
            }
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mp3, .mpeg4Audio], allowsMultipleSelection: true, onCompletion: handleImport)
            .alert("Import issue", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK", role: .cancel) { importError = nil }
            } message: { Text(importError ?? "") }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            for url in try result.get() {
                let imported = try MusicLibrary.importFile(from: url)
                context.insert(Track(title: imported.title, fileName: imported.fileName, duration: imported.duration))
            }
        } catch { importError = error.localizedDescription }
    }
}

struct SearchView: View {
    @Query private var tracks: [Track]
    @EnvironmentObject private var player: MusicPlayer
    @State private var query = ""

    private var results: [Track] {
        guard !query.isEmpty else { return tracks }
        return tracks.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(results) { track in TrackRow(track: track) { player.play(track) }.listRowBackground(Color.clear) }
            }
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Songs and artists")
        }
    }
}

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Playback") {
                    Label("Audio output", systemImage: "airplayaudio")
                    Label("Background playback", systemImage: "moon.zzz")
                }
                Section("About") {
                    LabeledContent("Version", value: "1.0.0")
                    LabeledContent("Bundle ID", value: "com.ihor.music")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Settings")
        }
    }
}

struct TrackRow: View {
    let track: Track
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)).frame(width: 48, height: 48)
                    .overlay(Image(systemName: "music.note").font(.title3).foregroundStyle(.white.opacity(0.75)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title).font(.body.weight(.semibold)).lineLimit(1)
                    Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Image(systemName: "play.circle").font(.title2).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MiniPlayerView: View {
    @EnvironmentObject private var player: MusicPlayer
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.12)).frame(width: 40, height: 40)
                .overlay(Image(systemName: "waveform").foregroundStyle(.white))
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.currentTrack?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(player.currentTrack?.artist ?? "").font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            Button { player.togglePlayback() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 38, height: 38)
            }.buttonStyle(.plain)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct NowPlayingView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()
                RoundedRectangle(cornerRadius: 34)
                    .fill(LinearGradient(colors: [.indigo.opacity(0.8), .purple.opacity(0.35), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(Image(systemName: "waveform").font(.system(size: 70, weight: .light)).foregroundStyle(.white.opacity(0.8)))
                    .padding(.horizontal, 28)
                VStack(spacing: 8) {
                    Text(player.currentTrack?.title ?? "Nothing playing").font(.title2.bold())
                    Text(player.currentTrack?.artist ?? "").foregroundStyle(.secondary)
                }
                VStack(spacing: 8) {
                    Slider(value: Binding(get: { player.progress }, set: { player.seek(to: $0) }), in: 0...max(player.duration, 1))
                    HStack { Text(time(player.progress)); Spacer(); Text(time(player.duration)) }.font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(.horizontal, 28)
                Button { player.togglePlayback() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .bold)).foregroundStyle(.black)
                        .frame(width: 76, height: 76).background(.white, in: Circle())
                }
                Spacer()
            }
            .background(Color(uiColor: .systemBackground))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    private func time(_ value: Double) -> String {
        guard value.isFinite else { return "0:00" }
        return String(format: "%d:%02d", Int(value) / 60, Int(value) % 60)
    }
}

import SwiftUI
import SwiftData

struct OnlineSearchView: View {
    @EnvironmentObject private var player: MusicPlayer
    @Environment(\.modelContext) private var context
    @State private var query = ""
    @State private var appleResults: [AppleCatalogTrack] = []
    @State private var gatewayResults: [GatewayTrack] = []
    @State private var musicBrainzResults: [MusicBrainzRecording] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if appleResults.isEmpty && gatewayResults.isEmpty && !isSearching {
                    ContentUnavailableView("搜索在线音乐", systemImage: "magnifyingglass", description: Text("搜索 Apple 音乐目录和你配置的网易云兼容服务。"))
                        .listRowBackground(Color.clear)
                }
                if !gatewayResults.isEmpty {
                    Section("网易云兼容音源") {
                        ForEach(gatewayResults) { track in
                            Button {
                                Task { await playGateway(track) }
                            } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: track.artworkURL) { image in image.resizable().scaledToFill() } placeholder: {
                                        RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)).overlay(Image(systemName: "music.note"))
                                    }.frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(track.title).foregroundStyle(.primary).lineLimit(1)
                                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle.fill").font(.title2)
                                }
                            }
                        }
                    }
                }
                if !musicBrainzResults.isEmpty {
                    Section("MusicBrainz 音乐资料") {
                        ForEach(musicBrainzResults) { recording in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(recording.title).font(.subheadline.weight(.medium))
                                Text(recording.artist).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !appleResults.isEmpty {
                    Section("Apple 音乐目录") {
                        ForEach(appleResults) { track in
                            HStack(spacing: 12) {
                                AsyncImage(url: track.artworkUrl100) { image in image.resizable().scaledToFill() } placeholder: {
                                    RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)).overlay(Image(systemName: "music.note"))
                                }.frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(track.trackName).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(track.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    Text(track.collectionName ?? "Single").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                                }
                                Spacer()
                                if let url = track.trackViewUrl {
                                    Link(destination: url) { Image(systemName: "arrow.up.right.square") }
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.04, blue: 0.065))
            .navigationTitle("在线发现")
            .searchable(text: $query, prompt: "歌曲、歌手或专辑")
            .onSubmit(of: .search) { search() }
            .overlay { if isSearching { ProgressView().tint(.white) } }
            .alert("搜索失败", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("好", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
        .onDisappear { activeTask?.cancel() }
    }

    private func search() {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        activeTask?.cancel()
        isSearching = true
        errorMessage = nil
        activeTask = Task {
            async let appleRequest = OnlineCatalogService.search(term)
            async let gatewayRequest = NeteaseGateway.search(term)
            async let metadataRequest = MusicBrainzService.searchRecording(title: term, artist: term)
            let appleResult = try? await appleRequest
            let gatewayResult = try? await gatewayRequest
            let metadataResult = try? await metadataRequest
            guard !Task.isCancelled else { return }
            appleResults = appleResult ?? []
            gatewayResults = gatewayResult ?? []
            musicBrainzResults = metadataResult ?? []
            if appleResults.isEmpty && gatewayResults.isEmpty {
                errorMessage = "没有搜索结果，或网易云服务尚未配置。"
            }
            isSearching = false
        }
    }

    @MainActor
    private func playGateway(_ item: GatewayTrack) async {
        do {
            let url = try await NeteaseGateway.streamURL(for: item)
            let track = Track(title: item.title, artist: item.artist, album: item.album ?? "网易云音乐",
                              fileName: "", remoteURLString: url.absoluteString)
            context.insert(track)
            player.play(track)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

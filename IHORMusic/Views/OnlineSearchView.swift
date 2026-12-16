import SwiftUI

struct OnlineSearchView: View {
    @State private var query = ""
    @State private var appleResults: [AppleCatalogTrack] = []
    @State private var musicBrainzResults: [MusicBrainzRecording] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?
    @State private var showingNetease = false

    var body: some View {
        NavigationStack {
            List {
                if appleResults.isEmpty && musicBrainzResults.isEmpty && !isSearching {
                    ContentUnavailableView("搜索在线音乐", systemImage: "magnifyingglass",
                        description: Text("搜索 Apple 音乐目录，或打开网易云音乐登录、同步歌单和播放收藏。"))
                        .listRowBackground(Color.clear)
                }
                if !musicBrainzResults.isEmpty {
                    Section("MusicBrainz 音乐资料") {
                        ForEach(musicBrainzResults) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).font(.subheadline.weight(.medium))
                                Text(item.artist).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !appleResults.isEmpty {
                    Section("Apple 音乐目录") {
                        ForEach(appleResults) { item in
                            HStack(spacing: 12) {
                                AsyncImage(url: item.artworkUrl100) { image in image.resizable().scaledToFill() } placeholder: {
                                    RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)).overlay(Image(systemName: "music.note"))
                                }.frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.trackName).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(item.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    Text(item.collectionName ?? "Single").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                                }
                                Spacer()
                                if let url = item.trackViewUrl { Link(destination: url) { Image(systemName: "arrow.up.right.square") } }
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingNetease = true } label: { Image(systemName: "qrcode").font(.title3) }
                        .accessibilityLabel("网易云音乐")
                }
            }
            .overlay { if isSearching { ProgressView().tint(.white) } }
            .alert("在线音乐", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("好", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
            .sheet(isPresented: $showingNetease) { NeteaseMusicView() }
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
            async let metadataRequest = MusicBrainzService.searchRecording(title: term, artist: term)
            let apple = try? await appleRequest
            let metadata = try? await metadataRequest
            guard !Task.isCancelled else { return }
            appleResults = apple ?? []
            musicBrainzResults = metadata ?? []
            if appleResults.isEmpty && musicBrainzResults.isEmpty { errorMessage = "没有找到匹配结果，请稍后重试。" }
            isSearching = false
        }
    }
}

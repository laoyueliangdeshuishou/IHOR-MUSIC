import SwiftUI
import SwiftData

@main
struct IHORMusicApp: App {
    @StateObject private var player = MusicPlayer.shared

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(player)
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: Track.self)
    }
}

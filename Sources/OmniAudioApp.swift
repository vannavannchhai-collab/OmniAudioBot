import SwiftUI

@main
struct OmniAudioApp: App {
    @StateObject private var player = AudioPlayerManager.shared
    @StateObject private var botVM = BotViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(botVM)
                .preferredColorScheme(.dark)
        }
    }
}

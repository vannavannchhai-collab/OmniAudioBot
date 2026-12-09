import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @State private var segment = 0

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackgroundView()

                VStack(spacing: 12) {
                    Picker("Section", selection: $segment) {
                        Text("Queue (\(player.queue.count))").tag(0)
                        Text("Favs (\(player.favorites.count))").tag(1)
                        Text("History (\(player.history.count))").tag(2)
                        Text("Saved (\(player.downloadedTracks.count))").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    let list: [AudioTrack] = {
                        switch segment {
                        case 0: return player.queue
                        case 1: return player.favorites
                        case 2: return player.history
                        default: return player.downloadedTracks
                        }
                    }()

                    if list.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: "music.quarternote.3")
                                .font(.largeTitle)
                                .foregroundColor(AppTheme.textSecondary)
                            Text("មិនទាន់មានបទចម្រៀងនៅឡើយទេ")
                                .font(.subheadline)
                                .foregroundColor(AppTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(list) { track in
                                    TrackRowView(track: track) {
                                        player.play(track: track, inList: list)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, player.currentTrack == nil ? 20 : 90)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

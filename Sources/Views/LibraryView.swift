import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @State private var segment = 0

    private var segments: [(title: String, count: Int, icon: String)] {
        [
            ("Queue", player.queue.count, "list.bullet"),
            ("Favs", player.favorites.count, "heart.fill"),
            ("History", player.history.count, "clock.fill"),
            ("Saved", player.downloadedTracks.count, "arrow.down.circle.fill")
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackgroundView()

                VStack(spacing: 14) {
                    HStack {
                        Text("Library")
                            .font(.title2.weight(.bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("\(currentList.count) tracks")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.1))
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<segments.count, id: \.self) { idx in
                                let isSelected = segment == idx
                                Button {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                        segment = idx
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: segments[idx].icon)
                                            .font(.caption2)
                                        Text("\(segments[idx].title) (\(segments[idx].count))")
                                            .font(.caption.weight(.bold))
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? AnyShapeStyle(AppTheme.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.08)))
                                    .foregroundColor(isSelected ? .black : AppTheme.textSecondary)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if currentList.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: segments[segment].icon)
                                .font(.system(size: 38))
                                .foregroundStyle(AppTheme.primaryGradient)
                            Text("មិនទាន់មានបទចម្រៀងនៅឡើយទេ")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(AppTheme.textSecondary)
                        }
                        .padding(28)
                        .glassCard(cornerRadius: 22)
                        .padding(.horizontal, 32)
                        Spacer()
                    } else {
                        ScrollView(showsIndicators: false) {
                            LazyVStack(spacing: 10) {
                                ForEach(currentList) { track in
                                    TrackRowView(track: track) {
                                        player.play(track: track, inList: currentList)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, player.currentTrack == nil ? 96 : 168)
                        }
                    }
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var currentList: [AudioTrack] {
        switch segment {
        case 0: return player.queue
        case 1: return player.favorites
        case 2: return player.history
        default: return player.downloadedTracks
        }
    }
}

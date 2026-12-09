import SwiftUI

struct MiniPlayerBar: View {
    @EnvironmentObject var player: AudioPlayerManager
    let track: AudioTrack
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    let progress = player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
                    Rectangle()
                        .fill(AppTheme.primaryGradient)
                        .frame(width: geo.size.width * progress, height: 2.5)
                }
                .frame(height: 2.5)

                HStack(spacing: 12) {
                    AsyncImage(url: URL(string: track.thumbnailURL ?? "")) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            ZStack {
                                AppTheme.bgSecondary
                                Image(systemName: "music.note")
                                    .foregroundColor(AppTheme.neonCyan)
                            }
                        }
                    }
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.caption2)
                            .foregroundColor(AppTheme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if player.isBuffering {
                        ProgressView()
                            .tint(AppTheme.neonCyan)
                            .padding(.trailing, 6)
                    } else {
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title3)
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                        }
                    }

                    Button {
                        player.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(width: 32, height: 36)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(.ultraThinMaterial)
            .background(AppTheme.bgCard.opacity(0.9))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
    }
}

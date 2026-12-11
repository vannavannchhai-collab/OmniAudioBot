import SwiftUI

struct MiniPlayerBar: View {
    @EnvironmentObject var player: AudioPlayerManager
    let track: AudioTrack
    let onExpand: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onExpand) {
                    HStack(spacing: 12) {
                        ZStack {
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
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .shadow(color: AppTheme.neonCyan.opacity(0.25), radius: 6)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)

                            HStack(spacing: 5) {
                                if player.isDownloaded(track) {
                                    Image(systemName: "arrow.down.circle.fill")
                                        .font(.system(size: 10))
                                        .foregroundColor(AppTheme.neonCyan)
                                }
                                Text(track.artist)
                                    .font(.caption2)
                                    .foregroundColor(AppTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if player.isBuffering {
                    ProgressView()
                        .tint(AppTheme.neonCyan)
                        .frame(width: 36, height: 36)
                } else {
                    Button {
                        player.togglePlayPause()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(AppTheme.primaryGradient)
                                .frame(width: 34, height: 34)
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.black)
                        }
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    player.nextTrack()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 32, height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            GeometryReader { geo in
                let progress = player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.1))
                    Rectangle()
                        .fill(AppTheme.primaryGradient)
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 2.5)
        }
        .glassCard(cornerRadius: 18, isHighlighted: player.isPlaying)
    }
}

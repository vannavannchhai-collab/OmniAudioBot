import SwiftUI

struct TrackRowView: View {
    @EnvironmentObject var player: AudioPlayerManager
    let track: AudioTrack
    let onTap: () -> Void

    private var isCurrent: Bool {
        player.currentTrack?.id == track.id
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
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
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(isCurrent ? AppTheme.neonCyan : .white)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(track.platform.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.neonViolet.opacity(0.25))
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(Capsule())

                        if player.isDownloaded(track) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.caption2)
                                .foregroundColor(AppTheme.neonCyan)
                        }

                        Text(track.artist)
                            .font(.caption)
                            .foregroundColor(AppTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                    if player.downloadingIDs.contains(track.id) {
                        let pct = Int((player.downloadProgress[track.id] ?? 0) * 100)
                        HStack(spacing: 4) {
                            ProgressView()
                                .tint(AppTheme.neonCyan)
                                .scaleEffect(0.75)
                            Text("\(pct)%")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(AppTheme.neonCyan)
                        }
                    } else if isCurrent && player.isPlaying {
                        EqualizerBarsView(isAnimating: true)
                    } else {
                        Text(track.formattedDuration)
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                    Button {
                        player.addToQueue(track)
                    } label: {
                        Label("Add to Queue", systemImage: "text.badge.plus")
                    }
                    Button {
                        player.toggleFavorite(track)
                    } label: {
                        Label(player.isFavorite(track) ? "Remove Favorite" : "Favorite", systemImage: player.isFavorite(track) ? "heart.slash" : "heart")
                    }
                    if let localURL = player.localFileURL(for: track) {
                        ShareLink(item: localURL) {
                            Label("Save to Files / Share", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            player.deleteDownload(track)
                        } label: {
                            Label("Delete Download", systemImage: "trash")
                        }
                    } else if player.downloadingIDs.contains(track.id) {
                        let pct = Int((player.downloadProgress[track.id] ?? 0) * 100)
                        Text("កំពុងទាញយក \(pct)%...")
                    } else {
                        Button {
                            player.downloadTrack(track)
                        } label: {
                            Label("Download Offline", systemImage: "arrow.down.circle")
                        }
                    }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(8)
                    .contentShape(Rectangle())
            }
        }
        .padding(10)
        .background(isCurrent ? AppTheme.bgCard : AppTheme.bgSecondary.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isCurrent ? AppTheme.neonCyan.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }
}

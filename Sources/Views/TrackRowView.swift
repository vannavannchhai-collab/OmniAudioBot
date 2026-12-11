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
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        if isCurrent && player.isPlaying {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.45))
                                .frame(width: 56, height: 56)
                            EqualizerBarsView(isAnimating: true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(isCurrent ? AppTheme.neonCyan : .white)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(track.platform.uppercased())
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(AppTheme.neonViolet.opacity(0.28))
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

                    Spacer(minLength: 4)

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
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.neonCyan.opacity(0.14))
                        .clipShape(Capsule())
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
                    Label(
                        player.isFavorite(track) ? "Remove Favorite" : "Favorite",
                        systemImage: player.isFavorite(track) ? "heart.slash" : "heart"
                    )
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
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(AppTheme.textSecondary)
                    .frame(width: 30, height: 34)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Circle())
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 16, isHighlighted: isCurrent)
    }
}

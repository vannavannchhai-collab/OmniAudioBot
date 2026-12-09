import SwiftUI

struct FullPlayerView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @Environment(\.dismiss) var dismiss
    @State private var isDraggingSlider = false
    @State private var sliderValue: Double = 0

    var body: some View {
        GeometryReader { geo in
            let isCompactHeight = geo.size.height < 700
            let artSize = min(geo.size.width * 0.72, isCompactHeight ? 210 : 300)

            ZStack {
                AppBackgroundView()

                VStack(spacing: isCompactHeight ? 14 : 22) {
                    Capsule()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 40, height: 5)
                        .padding(.top, 10)

                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.down")
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.white)
                        }
                        Spacer()
                        Text(player.currentTrack?.platform.uppercased() ?? "NOW PLAYING")
                            .font(.caption.weight(.bold))
                            .foregroundColor(AppTheme.neonCyan)
                        Spacer()
                        if let track = player.currentTrack {
                            HStack(spacing: 14) {
                                if let localURL = player.localFileURL(for: track) {
                                    ShareLink(item: localURL) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3)
                                            .foregroundColor(AppTheme.neonCyan)
                                    }
                                } else if player.downloadingIDs.contains(track.id) {
                                    let pct = Int((player.downloadProgress[track.id] ?? 0) * 100)
                                    HStack(spacing: 4) {
                                        ProgressView()
                                            .tint(AppTheme.neonCyan)
                                            .scaleEffect(0.8)
                                        Text("\(pct)%")
                                            .font(.caption2.monospacedDigit().weight(.bold))
                                            .foregroundColor(AppTheme.neonCyan)
                                    }
                                } else {
                                    Button {
                                        player.downloadTrack(track)
                                    } label: {
                                        Image(systemName: "arrow.down.circle")
                                            .font(.title3)
                                            .foregroundColor(.white)
                                    }
                                }

                                Button {
                                    player.toggleFavorite(track)
                                } label: {
                                    Image(systemName: player.isFavorite(track) ? "heart.fill" : "heart")
                                        .font(.title3)
                                        .foregroundColor(player.isFavorite(track) ? .pink : .white)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 22)

                    Spacer(minLength: 0)

                    AsyncImage(url: URL(string: player.currentTrack?.thumbnailURL ?? "")) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        default:
                            ZStack {
                                AppTheme.bgCard
                                Image(systemName: "waveform")
                                    .font(.system(size: 54))
                                    .foregroundStyle(AppTheme.primaryGradient)
                            }
                        }
                    }
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: AppTheme.neonCyan.opacity(0.22), radius: 24, y: 10)
                    .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                    .animation(.spring(response: 0.4, dampingFraction: 0.7), value: player.isPlaying)

                    VStack(spacing: 4) {
                        Text(player.currentTrack?.title ?? "No Track")
                            .font(.title3.weight(.bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)

                        Text(player.currentTrack?.artist ?? "")
                            .font(.subheadline)
                            .foregroundColor(AppTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 24)

                    VStack(spacing: 6) {
                        Slider(
                            value: Binding(
                                get: { isDraggingSlider ? sliderValue : player.currentTime },
                                set: { newVal in
                                    isDraggingSlider = true
                                    sliderValue = newVal
                                }
                            ),
                            in: 0...max(player.duration, 1),
                            onEditingChanged: { editing in
                                if !editing {
                                    player.seek(to: sliderValue)
                                    isDraggingSlider = false
                                }
                            }
                        )
                        .tint(AppTheme.neonCyan)

                        HStack {
                            Text(formatTime(isDraggingSlider ? sliderValue : player.currentTime))
                            Spacer()
                            Text(formatTime(player.duration))
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(AppTheme.textSecondary)
                    }
                    .padding(.horizontal, 24)

                    HStack(spacing: isCompactHeight ? 24 : 34) {
                        Button {
                            player.isShuffle.toggle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.title3)
                                .foregroundColor(player.isShuffle ? AppTheme.neonCyan : AppTheme.textSecondary)
                        }

                        Button {
                            player.previousTrack()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.title2)
                                .foregroundColor(.white)
                        }

                        Button {
                            player.togglePlayPause()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(AppTheme.primaryGradient)
                                    .frame(width: isCompactHeight ? 62 : 70, height: isCompactHeight ? 62 : 70)
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title.weight(.bold))
                                    .foregroundColor(.black)
                            }
                        }

                        Button {
                            player.nextTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.title2)
                                .foregroundColor(.white)
                        }

                        Button {
                            let all = AudioPlayerManager.RepeatMode.allCases
                            if let idx = all.firstIndex(of: player.repeatMode) {
                                player.repeatMode = all[(idx + 1) % all.count]
                            }
                        } label: {
                            Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.title3)
                                .foregroundColor(player.repeatMode == .off ? AppTheme.textSecondary : AppTheme.neonCyan)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            player.isAutoplayEnabled.toggle()
                        } label: {
                            Label("Autoplay", systemImage: "infinity")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(player.isAutoplayEnabled ? AppTheme.neonCyan.opacity(0.22) : AppTheme.bgCard)
                                .foregroundColor(player.isAutoplayEnabled ? AppTheme.neonCyan : AppTheme.textSecondary)
                                .clipShape(Capsule())
                        }

                        Menu {
                            ForEach([Float(0.75), 1.0, 1.25, 1.5], id: \.self) { rate in
                                Button("\(String(format: "%.2gx", rate))") {
                                    player.setRate(rate)
                                }
                            }
                        } label: {
                            Label("\(String(format: "%.2gx", player.playbackRate))", systemImage: "speedometer")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(AppTheme.bgCard)
                                .foregroundColor(AppTheme.textSecondary)
                                .clipShape(Capsule())
                        }

                        Menu {
                            Button("Off") { player.startSleepTimer(minutes: 0) }
                            Button("15 min") { player.startSleepTimer(minutes: 15) }
                            Button("30 min") { player.startSleepTimer(minutes: 30) }
                            Button("60 min") { player.startSleepTimer(minutes: 60) }
                        } label: {
                            Label(
                                player.sleepTimerRemaining == nil ? "Sleep" : "\((player.sleepTimerRemaining ?? 0) / 60)m",
                                systemImage: "moon.stars.fill"
                            )
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(AppTheme.bgCard)
                            .foregroundColor(AppTheme.textSecondary)
                            .clipShape(Capsule())
                        }
                    }

                    Spacer(minLength: 8)
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

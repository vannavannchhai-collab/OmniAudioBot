import SwiftUI

struct FullPlayerView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @Environment(\.dismiss) var dismiss
    @State private var isDraggingSlider = false
    @State private var sliderValue: Double = 0

    var body: some View {
        GeometryReader { geo in
            let isCompactHeight = geo.size.height < 700
            let artSize = min(geo.size.width * 0.74, isCompactHeight ? 210 : 300)

            ZStack {
                AppBackgroundView()

                if let thumb = player.currentTrack?.thumbnailURL, let url = URL(string: thumb) {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .blur(radius: 55)
                                .opacity(0.35)
                                .ignoresSafeArea()
                        }
                    }
                }

                VStack(spacing: isCompactHeight ? 14 : 22) {
                    Capsule()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 42, height: 5)
                        .padding(.top, 10)

                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.down")
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                        }

                        Spacer()

                        Text(player.currentTrack?.platform.uppercased() ?? "NOW PLAYING")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(AppTheme.neonCyan.opacity(0.16))
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(Capsule())

                        Spacer()

                        if let track = player.currentTrack {
                            HStack(spacing: 10) {
                                if let localURL = player.localFileURL(for: track) {
                                    ShareLink(item: localURL) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3)
                                            .foregroundColor(AppTheme.neonCyan)
                                            .frame(width: 36, height: 36)
                                            .background(Color.white.opacity(0.1))
                                            .clipShape(Circle())
                                    }
                                } else if player.downloadingIDs.contains(track.id) {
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
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.1))
                                    .clipShape(Capsule())
                                } else {
                                    Button {
                                        player.downloadTrack(track)
                                    } label: {
                                        Image(systemName: "arrow.down.circle")
                                            .font(.title3)
                                            .foregroundColor(.white)
                                            .frame(width: 36, height: 36)
                                            .background(Color.white.opacity(0.1))
                                            .clipShape(Circle())
                                    }
                                }

                                Button {
                                    player.toggleFavorite(track)
                                } label: {
                                    Image(systemName: player.isFavorite(track) ? "heart.fill" : "heart")
                                        .font(.title3)
                                        .foregroundColor(player.isFavorite(track) ? AppTheme.neonPink : .white)
                                        .frame(width: 36, height: 36)
                                        .background(Color.white.opacity(0.1))
                                        .clipShape(Circle())
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)

                    Spacer(minLength: 0)

                    AsyncImage(url: URL(string: player.currentTrack?.thumbnailURL ?? "")) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        default:
                            ZStack {
                                AppTheme.bgCard
                                Image(systemName: "waveform")
                                    .font(.system(size: 56))
                                    .foregroundStyle(AppTheme.primaryGradient)
                            }
                        }
                    }
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(AppTheme.borderGradient, lineWidth: 1)
                    )
                    .shadow(color: AppTheme.neonCyan.opacity(player.isPlaying ? 0.28 : 0.1), radius: 28, y: 12)
                    .scaleEffect(player.isPlaying ? 1.0 : 0.93)
                    .animation(.spring(response: 0.45, dampingFraction: 0.72), value: player.isPlaying)

                    VStack(spacing: 5) {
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
                                    .frame(width: isCompactHeight ? 64 : 74, height: isCompactHeight ? 64 : 74)
                                    .shadow(color: AppTheme.neonCyan.opacity(0.4), radius: 14, y: 6)
                                if player.isBuffering {
                                    ProgressView()
                                        .tint(.black)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.title.weight(.bold))
                                        .foregroundColor(.black)
                                }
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

                    HStack(spacing: 10) {
                        Button {
                            player.isAutoplayEnabled.toggle()
                        } label: {
                            Label("Autoplay", systemImage: "infinity")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(player.isAutoplayEnabled ? AppTheme.neonCyan.opacity(0.22) : Color.white.opacity(0.08))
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
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.08))
                                .foregroundColor(.white.opacity(0.85))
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
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.08))
                            .foregroundColor(player.sleepTimerRemaining == nil ? .white.opacity(0.85) : AppTheme.neonCyan)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.vertical, 4)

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

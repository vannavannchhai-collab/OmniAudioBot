import SwiftUI

struct BotSearchView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var botVM: BotViewModel
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackgroundView()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        heroHeader
                        smartSearchDock
                        commandQuickBar
                        platformChips

                        if botVM.isLoading {
                            loadingCard
                        } else if let err = botVM.errorMessage {
                            errorBanner(err)
                        }

                        if !botVM.results.isEmpty {
                            resultsSection
                        } else if !botVM.isLoading {
                            quickTipsCard
                        }

                        Spacer(minLength: player.currentTrack == nil ? 96 : 168)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var heroHeader: some View {
        HStack(spacing: 12) {
            Image("AppLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(AppTheme.borderGradient, lineWidth: 1)
                )
                .shadow(color: AppTheme.neonCyan.opacity(0.3), radius: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text("OmniAudio Bot")
                    .font(.title3.weight(.bold))
                    .foregroundColor(.white)

                Text(botVM.botStatusMessage)
                    .font(.caption2)
                    .foregroundColor(AppTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                player.isAutoplayEnabled.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "infinity")
                        .font(.caption2.weight(.bold))
                    Text(player.isAutoplayEnabled ? "Auto" : "Off")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(player.isAutoplayEnabled ? AppTheme.neonCyan.opacity(0.22) : Color.white.opacity(0.08))
                .foregroundColor(player.isAutoplayEnabled ? AppTheme.neonCyan : AppTheme.textSecondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(player.isAutoplayEnabled ? AppTheme.neonCyan.opacity(0.5) : Color.white.opacity(0.1), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private var smartSearchDock: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: botVM.isCommandInput ? "terminal.fill" : (botVM.isQueryURL ? "link.circle.fill" : "magnifyingglass"))
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryGradient)

                TextField("ស្វែងរកចំណងជើង, Paste លីង ឬ /command...", text: $botVM.queryText)
                    .focused($isInputFocused)
                    .foregroundColor(.white)
                    .font(.subheadline)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit {
                        Task { await botVM.resolveInput(autoPlayFirst: botVM.isQueryURL) }
                    }

                if !botVM.queryText.isEmpty {
                    Button {
                        botVM.queryText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.32))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isInputFocused ? AnyShapeStyle(AppTheme.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.12)), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    isInputFocused = false
                    botVM.pasteFromClipboardAndPlay()
                } label: {
                    Label("Paste & Play", systemImage: "doc.on.clipboard.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.1))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    isInputFocused = false
                    Task { await botVM.resolveInput(autoPlayFirst: botVM.isQueryURL) }
                } label: {
                    Label(
                        botVM.isCommandInput ? "Run" : (botVM.isQueryURL ? "Play Link" : "Search"),
                        systemImage: botVM.isCommandInput ? "terminal" : (botVM.isQueryURL ? "play.fill" : "magnifyingglass")
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(AppTheme.primaryGradient)
                    .foregroundColor(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: AppTheme.neonCyan.opacity(0.35), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(botVM.queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || botVM.isLoading)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 20, isHighlighted: isInputFocused)
    }

    private var commandQuickBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(BotViewModel.availableCommands) { hint in
                    Button {
                        if ["/pause", "/resume", "/next", "/prev", "/fav", "/help"].contains(hint.command) {
                            botVM.queryText = hint.command
                            Task { await botVM.resolveInput() }
                        } else {
                            botVM.queryText = "\(hint.command) "
                            isInputFocused = true
                        }
                    } label: {
                        Text(hint.command)
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(.ultraThinMaterial)
                            .background(AppTheme.bgCard.opacity(0.5))
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(AppTheme.neonCyan.opacity(0.28), lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var platformChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AudioPlatform.allCases) { platform in
                    let isSelected = botVM.selectedPlatform == platform
                    let accent = Color(hex: platform.accentHex)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            botVM.selectedPlatform = platform
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: platform.iconName)
                                .font(.caption)
                            Text(platform.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(isSelected ? accent.opacity(0.25) : Color.white.opacity(0.07))
                        .foregroundColor(isSelected ? accent : AppTheme.textSecondary)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? accent.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(AppTheme.neonCyan)
            Text("Bot កំពុងស្វែងរក និងរៀបចំ Audio...")
                .font(.subheadline.weight(.medium))
                .foregroundColor(.white)
            Spacer()
        }
        .padding(16)
        .glassCard(cornerRadius: 16, isHighlighted: true)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(message)
                .font(.caption)
                .foregroundColor(.white)
            Spacer()
        }
        .padding(14)
        .background(Color.orange.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.orange.opacity(0.45), lineWidth: 1)
        )
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("លទ្ធផល (\(botVM.results.count)\(botVM.hasMoreResults ? "+" : ""))")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                if let first = botVM.results.first {
                    Button {
                        player.play(track: first, inList: botVM.results)
                    } label: {
                        Label("Play All", systemImage: "play.fill")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppTheme.neonCyan.opacity(0.2))
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVStack(spacing: 10) {
                ForEach(botVM.results) { track in
                    TrackRowView(track: track) {
                        player.play(track: track, inList: botVM.results)
                    }
                    .onAppear {
                        Task {
                            await botVM.loadMoreResultsIfNeeded(currentTrack: track)
                        }
                    }
                }

                if botVM.isLoadingMore {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(AppTheme.neonCyan)
                        Text("កំពុងទាញបទបន្ថែម...")
                            .font(.caption)
                            .foregroundColor(AppTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    private var quickTipsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Quick Guide", systemImage: "sparkles")
                .font(.subheadline.weight(.bold))
                .foregroundColor(AppTheme.neonCyan)

            Text("• វាយចំណងជើងបទ ឬ Paste លីងពី YouTube, TikTok, SoundCloud, Facebook, Instagram\n• ចុច ... លើបទណាមួយដើម្បី Download ស្តាប់ Offline ឬរក្សាទុកចូល Files\n• បើក Autoplay ♾️ ដើម្បីចាក់បន្តគ្មានដែនកំណត់")
                .font(.caption)
                .foregroundColor(AppTheme.textSecondary)
                .lineSpacing(5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(cornerRadius: 18)
    }
}

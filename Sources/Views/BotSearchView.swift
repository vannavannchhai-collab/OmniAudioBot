import SwiftUI

struct BotSearchView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var botVM: BotViewModel
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackgroundView()

                ScrollView {
                    VStack(spacing: 16) {
                        headerBanner
                        smartInputCard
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

                        Spacer(minLength: player.currentTrack == nil ? 30 : 100)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        Image("AppLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 24, height: 24)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Text("OmniAudio Bot")
                            .font(.headline.weight(.bold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    private var headerBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ចាក់ Audio ពីគ្រប់ Platform")
                .font(.title3.weight(.bold))
                .foregroundColor(.white)
                .minimumScaleFactor(0.85)
                .lineLimit(1)

            Text(botVM.botStatusMessage)
                .font(.caption)
                .foregroundColor(AppTheme.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var smartInputCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: botVM.isCommandInput ? "terminal.fill" : (botVM.isQueryURL ? "link.circle.fill" : "magnifyingglass"))
                    .font(.title3)
                    .foregroundStyle(AppTheme.primaryGradient)

                TextField("ចំណងជើង, លីង ឬ /command...", text: $botVM.queryText)
                    .focused($isInputFocused)
                    .foregroundColor(.white)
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
            .padding(12)
            .background(AppTheme.bgSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isInputFocused ? AppTheme.neonCyan.opacity(0.7) : Color.white.opacity(0.08), lineWidth: 1)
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
                        .background(AppTheme.bgCard)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button {
                    isInputFocused = false
                    Task { await botVM.resolveInput(autoPlayFirst: botVM.isQueryURL) }
                } label: {
                    Label(botVM.isCommandInput ? "Run Command" : (botVM.isQueryURL ? "Play Link" : "Search"), systemImage: botVM.isCommandInput ? "terminal" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(AppTheme.primaryGradient)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .disabled(botVM.queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || botVM.isLoading)
            }
        }
        .padding(12)
        .background(AppTheme.bgCard.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppTheme.bgCard)
                            .foregroundColor(AppTheme.neonCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AppTheme.neonCyan.opacity(0.25), lineWidth: 1)
                            )
                    }
                }
            }
        }
    }

    private var platformChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AudioPlatform.allCases) { platform in
                    let isSelected = botVM.selectedPlatform == platform
                    Button {
                        botVM.selectedPlatform = platform
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: platform.iconName)
                                .font(.caption)
                            Text(platform.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(isSelected ? Color(hex: platform.accentHex).opacity(0.22) : AppTheme.bgSecondary)
                        .foregroundColor(isSelected ? Color(hex: platform.accentHex) : AppTheme.textSecondary)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? Color(hex: platform.accentHex) : Color.white.opacity(0.06), lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(AppTheme.neonCyan)
            Text("Bot កំពុងទាញយក Audio stream...")
                .font(.subheadline)
                .foregroundColor(.white)
            Spacer()
        }
        .padding(16)
        .background(AppTheme.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        .padding(12)
        .background(Color.orange.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("លទ្ធផល (\(botVM.results.count)\(botVM.hasMoreResults ? "+" : ""))")
                .font(.subheadline.weight(.bold))
                .foregroundColor(AppTheme.textSecondary)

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
            Label("Bot Commands & Platforms", systemImage: "bolt.fill")
                .font(.subheadline.weight(.bold))
                .foregroundColor(AppTheme.neonCyan)

            Text("• Commands: /play, /search, /queue, /pause, /resume, /next, /prev, /fav, /sleep 30, /help\n• Platforms: YouTube, TikTok, Facebook, Instagram, SoundCloud, Direct MP3/M4A Links")
                .font(.caption)
                .foregroundColor(AppTheme.textSecondary)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppTheme.bgSecondary)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

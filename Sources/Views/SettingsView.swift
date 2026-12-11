import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var botVM: BotViewModel
    @EnvironmentObject var player: AudioPlayerManager

    @State private var serverCheckStatus: String?
    @State private var isCheckingServer = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackgroundView()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Settings")
                            .font(.title2.weight(.bold))
                            .foregroundColor(.white)
                            .padding(.top, 10)

                        // Playback Card
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Playback & Autoplay", systemImage: "infinity.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(AppTheme.neonCyan)

                            Toggle(isOn: $player.isAutoplayEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Unlimited Autoplay")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text("ចាក់បន្តបទស្រដៀងគ្នាដោយស្វ័យប្រវត្តិ")
                                        .font(.caption)
                                        .foregroundColor(AppTheme.textSecondary)
                                }
                            }
                            .tint(AppTheme.neonCyan)
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 20)

                        // Backend Card
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Backend Server", systemImage: "server.rack")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(AppTheme.neonCyan)

                            TextField("https://your-render-app.onrender.com", text: $botVM.backendURL)
                                .keyboardType(.URL)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.32))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )

                            Button {
                                Task { await testBackendConnection() }
                            } label: {
                                HStack {
                                    if isCheckingServer {
                                        ProgressView()
                                            .tint(.black)
                                            .scaleEffect(0.85)
                                    } else {
                                        Image(systemName: "bolt.horizontal.circle.fill")
                                    }
                                    Text(isCheckingServer ? "កំពុងពិនិត្យ..." : "Test Server Connection")
                                        .font(.subheadline.weight(.bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(AppTheme.primaryGradient)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            if let status = serverCheckStatus {
                                Text(status)
                                    .font(.caption)
                                    .foregroundColor(status.hasPrefix("🟢") ? AppTheme.neonCyan : .orange)
                            }
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 20)

                        // App Info Card
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                Image("AppLogo")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("OmniAudio Bot")
                                        .font(.headline.weight(.bold))
                                        .foregroundColor(.white)
                                    Text("Version 2.0 • Liquid Glass UI")
                                        .font(.caption)
                                        .foregroundColor(AppTheme.textSecondary)
                                }
                            }

                            Divider().background(Color.white.opacity(0.15))

                            infoRow("Target", "iOS 16.0+ (All iPhones)")
                            infoRow("Background Audio", "Enabled")
                            infoRow("Offline Downloads", "\(player.downloadedTracks.count) saved")
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 20)

                        Spacer(minLength: player.currentTrack == nil ? 96 : 168)
                    }
                    .padding(.horizontal, 16)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundColor(AppTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
        }
    }

    private func testBackendConnection() async {
        let cleanBase = botVM.backendURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: cleanBase) else {
            serverCheckStatus = "⚠️ URL មិនត្រឹមត្រូវទេ"
            return
        }
        isCheckingServer = true
        serverCheckStatus = nil
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 30
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (json["status"] as? String) == "ok" {
                let ytdlp = json["yt_dlp_version"] as? String ?? ""
                let cookies = (json["cookies_loaded"] as? Bool) == true ? "Cookies OK" : "No Cookies"
                serverCheckStatus = "🟢 Connected • yt-dlp \(ytdlp) • \(cookies)"
            } else {
                serverCheckStatus = "⚠️ Server ឆ្លើយតបមិនប្រក្រតី"
            }
        } catch {
            serverCheckStatus = "⚠️ ភ្ជាប់មិនបាន: \(error.localizedDescription)"
        }
        isCheckingServer = false
    }
}

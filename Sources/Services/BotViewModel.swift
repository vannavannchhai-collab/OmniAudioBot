import Foundation
import SwiftUI

struct BotCommandHint: Identifiable {
    let id = UUID()
    let command: String
    let usage: String
    let description: String
}

@MainActor
final class BotViewModel: ObservableObject {
    @Published var queryText: String = ""
    @Published var selectedPlatform: AudioPlatform = .all
    @Published var results: [AudioTrack] = []
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var hasMoreResults: Bool = false
    private var lastSearchQuery: String = ""
    private var currentOffset: Int = 0
    @Published var errorMessage: String?
    @Published var botStatusMessage: String = "សរសេរចំណងជើង, Paste លីង ឬវាយ /help ដើម្បីមើល Command"

    @AppStorage("omniaudio_backend_url") var backendURL: String = "https://your-render-app.onrender.com"

    static let availableCommands: [BotCommandHint] = [
        BotCommandHint(command: "/play", usage: "/play <ចំណងជើង ឬ លីង>", description: "ស្វែងរក និងចាក់ភ្លាមៗ"),
        BotCommandHint(command: "/search", usage: "/search <ចំណងជើង>", description: "ស្វែងរកបញ្ជីបទចម្រៀង"),
        BotCommandHint(command: "/queue", usage: "/queue <ចំណងជើង ឬ លីង>", description: "បន្ថែមបទចូល Queue"),
        BotCommandHint(command: "/autoplay", usage: "/autoplay [on|off]", description: "បើក ឬបិទការចាក់បន្តស្វ័យប្រវត្តិ"),
        BotCommandHint(command: "/pause", usage: "/pause", description: "ផ្អាកការចាក់"),
        BotCommandHint(command: "/resume", usage: "/resume", description: "ចាក់បន្ត"),
        BotCommandHint(command: "/next", usage: "/next", description: "ប្តូរទៅបទបន្ទាប់"),
        BotCommandHint(command: "/prev", usage: "/prev", description: "ត្រឡប់ទៅបទមុន"),
        BotCommandHint(command: "/fav", usage: "/fav", description: "រក្សាទុកបទកំពុងចាក់ចូល Favorites"),
        BotCommandHint(command: "/sleep", usage: "/sleep <នាទី>", description: "កំណត់ម៉ោងបិទ (ឧ. /sleep 30)"),
        BotCommandHint(command: "/help", usage: "/help", description: "បង្ហាញបញ្ជី Command")
    ]

    var isCommandInput: Bool {
        queryText.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("/")
    }

    var isQueryURL: Bool {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
    }

    func resolveInput(autoPlayFirst: Bool = false) async {
        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if trimmed.hasPrefix("/") {
            await handleCommand(trimmed)
            return
        }

        let shouldAutoPlay = autoPlayFirst || AudioPlayerManager.shared.isAutoplayEnabled
        await performSearch(query: trimmed, autoPlayFirst: shouldAutoPlay, addToQueueOnly: false)
    }

    private func handleCommand(_ raw: String) async {
        let parts = raw.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let cmd = String(parts.first ?? "").lowercased()
        let arg = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let player = AudioPlayerManager.shared

        switch cmd {
        case "/play", "/p":
            guard !arg.isEmpty else {
                botStatusMessage = "⚠️ សូមបញ្ចូលចំណងជើង ឬលីងក្រោយ /play"
                return
            }
            await performSearch(query: arg, autoPlayFirst: true, addToQueueOnly: false)

        case "/search", "/s":
            guard !arg.isEmpty else {
                botStatusMessage = "⚠️ សូមបញ្ចូលពាក្យគន្លឹះក្រោយ /search"
                return
            }
            await performSearch(query: arg, autoPlayFirst: false, addToQueueOnly: false)

        case "/queue", "/q":
            guard !arg.isEmpty else {
                botStatusMessage = "⚠️ សូមបញ្ចូលចំណងជើង ឬលីងក្រោយ /queue"
                return
            }
            await performSearch(query: arg, autoPlayFirst: false, addToQueueOnly: true)

        case "/autoplay", "/ap":
            if arg.lowercased() == "on" {
                player.isAutoplayEnabled = true
            } else if arg.lowercased() == "off" {
                player.isAutoplayEnabled = false
            } else {
                player.isAutoplayEnabled.toggle()
            }
            botStatusMessage = player.isAutoplayEnabled
                ? "♾️ Autoplay: ON (ចាក់បន្តស្វ័យប្រវត្តិ)"
                : "⏹️ Autoplay: OFF"
            queryText = ""

        case "/pause":
            if player.isPlaying { player.togglePlayPause() }
            botStatusMessage = "⏸️ បានផ្អាកការចាក់ Audio"
            queryText = ""

        case "/resume":
            if !player.isPlaying { player.togglePlayPause() }
            botStatusMessage = "▶️ កំពុងចាក់ Audio បន្ត"
            queryText = ""

        case "/next", "/skip":
            player.nextTrack()
            botStatusMessage = "⏭️ បានប្តូរទៅបទបន្ទាប់"
            queryText = ""

        case "/prev", "/back":
            player.previousTrack()
            botStatusMessage = "⏮️ បានត្រឡប់ទៅបទមុន"
            queryText = ""

        case "/fav":
            if let current = player.currentTrack {
                player.toggleFavorite(current)
                let saved = player.isFavorite(current)
                botStatusMessage = saved ? "❤️ បានរក្សាទុក \"\(current.title)\" ចូល Favorites" : "💔 បានដកចេញពី Favorites"
            } else {
                botStatusMessage = "⚠️ មិនមានបទកំពុងចាក់ទេ"
            }
            queryText = ""

        case "/sleep":
            if let mins = Int(arg), mins >= 0 {
                player.startSleepTimer(minutes: mins)
                botStatusMessage = mins == 0 ? "⏰ បានបិទ Sleep Timer" : "🌙 កំណត់ Sleep Timer រយៈពេល \(mins) នាទី"
            } else {
                botStatusMessage = "⚠️ ឧទាហរណ៍៖ /sleep 30 ឬ /sleep 0"
            }
            queryText = ""

        case "/help":
            botStatusMessage = "🤖 Commands: /play, /search, /queue, /autoplay, /pause, /resume, /next, /prev, /fav, /sleep"
            queryText = ""

        default:
            botStatusMessage = "❓ មិនស្គាល់ Command \(cmd) — វាយ /help ដើម្បីមើលបញ្ជី"
        }
    }

    private func performSearch(query: String, autoPlayFirst: Bool, addToQueueOnly: Bool) async {
        let isURL = query.lowercased().hasPrefix("http://") || query.lowercased().hasPrefix("https://")
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        currentOffset = 0
        lastSearchQuery = isURL ? "" : query
        hasMoreResults = false
        botStatusMessage = isURL ? "កំពុងទាញយក Audio ពីលីង..." : "កំពុងស្វែងរក \"\(query)\"..."

        do {
            let (tracks, hasMore) = try await fetchFromBackend(query: query, offset: 0, limit: 12)
            self.results = tracks
            self.currentOffset = tracks.count
            self.hasMoreResults = !isURL && (hasMore || tracks.count >= 12)
            if tracks.isEmpty {
                self.botStatusMessage = "រកមិនឃើញលទ្ធផលទេ សូមសាកល្បងពាក្យគន្លឹះផ្សេង"
            } else if addToQueueOnly, let first = tracks.first {
                AudioPlayerManager.shared.addToQueue(first)
                self.botStatusMessage = "➕ បានបន្ថែម \"\(first.title)\" ចូល Queue"
            } else {
                self.botStatusMessage = "រកឃើញ \(tracks.count) បទ • អូសចុះក្រោមដើម្បីមើលបន្ថែម"
                if autoPlayFirst, let first = tracks.first {
                    AudioPlayerManager.shared.play(track: first, inList: tracks)
                }
            }
        } catch {
            self.errorMessage = error.localizedDescription
            self.botStatusMessage = "មានបញ្ហាតភ្ជាប់ Server — សូមពិនិត្យ Backend URL ក្នុង Settings"
        }

        isLoading = false
    }

    func loadMoreResultsIfNeeded(currentTrack: AudioTrack) async {
        guard hasMoreResults, !isLoading, !isLoadingMore, !lastSearchQuery.isEmpty else { return }
        guard let idx = results.firstIndex(where: { $0.id == currentTrack.id }), idx >= results.count - 2 else {
            return
        }

        isLoadingMore = true
        do {
            let (newTracks, hasMore) = try await fetchFromBackend(query: lastSearchQuery, offset: currentOffset, limit: 12)
            let existingIDs = Set(results.map { $0.id })
            let uniqueNew = newTracks.filter { !existingIDs.contains($0.id) }
            if !uniqueNew.isEmpty {
                results.append(contentsOf: uniqueNew)
                currentOffset += newTracks.count
                hasMoreResults = hasMore || newTracks.count >= 12
            } else {
                hasMoreResults = false
            }
        } catch {
            // Keep existing results silently on load-more error
        }
        isLoadingMore = false
    }

    private func fetchFromBackend(query: String, offset: Int = 0, limit: Int = 12) async throws -> ([AudioTrack], Bool) {
        let cleanBase = backendURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard var components = URLComponents(string: "\(cleanBase)/api/resolve") else {
            throw URLError(.badURL)
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "platform", value: selectedPlatform.rawValue.lowercased()),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        request.timeoutInterval = 90

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let serverErr = (try? JSONDecoder().decode(ResolveResponse.self, from: data))?.error
            throw NSError(domain: "OmniAudio", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: serverErr ?? "Server error (HTTP \(http.statusCode))"
            ])
        }

        let decoded = try JSONDecoder().decode(ResolveResponse.self, from: data)
        if let err = decoded.error, !err.isEmpty {
            throw NSError(domain: "OmniAudio", code: -1, userInfo: [NSLocalizedDescriptionKey: err])
        }
        return (decoded.tracks ?? [], decoded.has_more ?? false)
    }

    func pasteFromClipboardAndPlay() {
        if let text = UIPasteboard.general.string, !text.isEmpty {
            queryText = text
            Task {
                await resolveInput(autoPlayFirst: true)
            }
        }
    }
}

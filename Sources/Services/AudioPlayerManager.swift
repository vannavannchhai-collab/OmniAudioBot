import Foundation
import UIKit
import AVFoundation
import MediaPlayer
import Combine

@MainActor
final class AudioPlayerManager: ObservableObject {
    static let shared = AudioPlayerManager()

    @Published var currentTrack: AudioTrack?
    @Published var queue: [AudioTrack] = []
    @Published var history: [AudioTrack] = []
    @Published var favorites: [AudioTrack] = []
    @Published var downloadedTracks: [AudioTrack] = []
    @Published var downloadingIDs: Set<String> = []
    @Published var downloadProgress: [String: Double] = [:]

    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isShuffle: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var isAutoplayEnabled: Bool = UserDefaults.standard.object(forKey: "omniaudio_autoplay") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isAutoplayEnabled, forKey: "omniaudio_autoplay")
        }
    }
    @Published var playbackRate: Float = 1.0
    @Published var sleepTimerRemaining: Int? = nil

    enum RepeatMode: String, CaseIterable {
        case off, all, one
    }

    private let player = AVPlayer()
    private var bgTaskID: UIBackgroundTaskIdentifier = .invalid
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var sleepTimer: Timer?

    private let historyKey = "omniaudio_history_v1"
    private let favoritesKey = "omniaudio_favorites_v1"
    private let downloadsKey = "omniaudio_downloads_v1"

    private init() {
        setupAudioSession()
        setupRemoteCommands()
        loadLocalData()
    }

    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetooth, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            print("AudioSession error: \(error.localizedDescription)")
        }
    }

    func play(track: AudioTrack, inList list: [AudioTrack]? = nil) {
        if let list = list, !list.isEmpty {
            self.queue = list
        } else if !queue.contains(where: { $0.id == track.id }) {
            queue.insert(track, at: 0)
        }

        currentTrack = track
        addToHistory(track)
        startStream(track: track)
        prefetchAutoplayIfNeeded()
    }

    func addToQueue(_ track: AudioTrack) {
        if !queue.contains(where: { $0.id == track.id }) {
            queue.append(track)
        }
        if currentTrack == nil {
            play(track: track)
        }
    }

    private func beginBgTask() {
        if bgTaskID == .invalid {
            bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "OmniAudioNextTrack") { [weak self] in
                Task { @MainActor in
                    self?.endBgTask()
                }
            }
        }
    }

    private func endBgTask() {
        if bgTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(bgTaskID)
            bgTaskID = .invalid
        }
    }

    private func startStream(track: AudioTrack) {
        beginBgTask()
        cleanupPlayer()

        try? AVAudioSession.sharedInstance().setActive(true)
        let playbackURL = localFileURL(for: track) ?? URL(string: track.streamURL)
        guard let url = playbackURL else {
            endBgTask()
            return
        }
        isBuffering = true
        currentTime = 0
        duration = track.duration

        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 4
        player.automaticallyWaitsToMinimizeStalling = false
        player.replaceCurrentItem(with: item)

        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                switch item.status {
                case .readyToPlay:
                    self.isBuffering = false
                    let itemDur = item.duration.seconds
                    if itemDur.isFinite && itemDur > 0 {
                        self.duration = itemDur
                    }
                    self.player.playImmediately(atRate: self.playbackRate)
                    self.isPlaying = true
                    self.updateNowPlayingInfo()
                    self.endBgTask()
                case .failed:
                    self.isBuffering = false
                    self.isPlaying = false
                    self.endBgTask()
                default:
                    break
                }
            }
        }

        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite {
                    self.currentTime = sec
                    self.updateNowPlayingElapsedTime()
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleTrackEnded()
            }
        }
    }

    func togglePlayPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            player.rate = playbackRate
            isPlaying = true
        }
        updateNowPlayingElapsedTime()
    }

    func seek(to seconds: Double) {
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: target) { [weak self] _ in
            Task { @MainActor in
                self?.currentTime = seconds
                self?.updateNowPlayingElapsedTime()
            }
        }
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            player.rate = rate
        }
        updateNowPlayingElapsedTime()
    }

    func nextTrack() {
        guard !queue.isEmpty else {
            if isAutoplayEnabled { fetchAndPlayRelated() }
            return
        }
        if isShuffle {
            if let random = queue.filter({ $0.id != currentTrack?.id }).randomElement() ?? queue.first {
                play(track: random, inList: queue)
            }
            return
        }
        if let current = currentTrack, let idx = queue.firstIndex(where: { $0.id == current.id }) {
            let nextIdx = idx + 1
            if nextIdx < queue.count {
                play(track: queue[nextIdx], inList: queue)
            } else if repeatMode == .all {
                play(track: queue[0], inList: queue)
            } else if isAutoplayEnabled {
                fetchAndPlayRelated()
            }
        } else if let first = queue.first {
            play(track: first, inList: queue)
        }
    }

    func previousTrack() {
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty, let current = currentTrack,
              let idx = queue.firstIndex(where: { $0.id == current.id }) else { return }
        let prevIdx = idx - 1
        if prevIdx >= 0 {
            play(track: queue[prevIdx], inList: queue)
        } else if repeatMode == .all, let last = queue.last {
            play(track: last, inList: queue)
        } else {
            seek(to: 0)
        }
    }

    private func handleTrackEnded() {
        beginBgTask()
        switch repeatMode {
        case .one:
            seek(to: 0)
            player.play()
            player.rate = playbackRate
            isPlaying = true
        case .all:
            nextTrack()
        case .off:
            if let current = currentTrack, let idx = queue.firstIndex(where: { $0.id == current.id }), idx + 1 < queue.count {
                nextTrack()
            } else if isAutoplayEnabled {
                fetchAndPlayRelated()
            } else {
                isPlaying = false
                seek(to: 0)
            }
        }
    }

    private var isPrefetchingAutoplay = false

    private func prefetchAutoplayIfNeeded() {
        guard isAutoplayEnabled, let current = currentTrack else { return }
        // Keep at least 2 upcoming tracks buffered ahead in Queue for unlimited continuous play
        if let idx = queue.firstIndex(where: { $0.id == current.id }), (queue.count - 1 - idx) >= 2 {
            return
        }
        guard !isPrefetchingAutoplay else { return }
        isPrefetchingAutoplay = true

        Task {
            defer { self.isPrefetchingAutoplay = false }
            if let tracks = await requestRelatedTracks(for: current) {
                for nextTrack in tracks.prefix(4) {
                    if !self.queue.contains(where: { $0.id == nextTrack.id }) {
                        self.queue.append(nextTrack)
                    }
                }
            }
        }
    }

    private func fetchAndPlayRelated() {
        guard let current = currentTrack else { return }
        beginBgTask()
        isBuffering = true
        Task {
            if let tracks = await requestRelatedTracks(for: current), let nextTrack = tracks.first {
                self.queue.append(nextTrack)
                self.play(track: nextTrack, inList: self.queue)
            } else {
                self.isBuffering = false
                self.isPlaying = false
            }
        }
    }

    private func requestRelatedTracks(for current: AudioTrack) async -> [AudioTrack]? {
        let baseURL = (UserDefaults.standard.string(forKey: "omniaudio_backend_url") ?? "https://your-render-app.onrender.com")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard var components = URLComponents(string: "\(baseURL)/api/related") else { return nil }
        let recentIds = (history.prefix(15).map { $0.id } + queue.map { $0.id }).joined(separator: ",")
        components.queryItems = [
            URLQueryItem(name: "q", value: "\(current.title) \(current.artist)"),
            URLQueryItem(name: "exclude_id", value: current.id),
            URLQueryItem(name: "exclude_ids", value: recentIds)
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(ResolveResponse.self, from: data)
            let existing = Set(self.history.prefix(15).map { $0.id } + self.queue.map { $0.id })
            let fresh = (decoded.tracks ?? []).filter { !existing.contains($0.id) }
            return fresh.isEmpty ? decoded.tracks : fresh
        } catch {
            return nil
        }
    }

    func toggleFavorite(_ track: AudioTrack) {
        if let idx = favorites.firstIndex(where: { $0.id == track.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(track, at: 0)
        }
        saveLocalData()
    }

    func isFavorite(_ track: AudioTrack) -> Bool {
        favorites.contains(where: { $0.id == track.id })
    }

    func startSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        if minutes <= 0 {
            sleepTimerRemaining = nil
            return
        }
        sleepTimerRemaining = minutes * 60
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let remaining = self.sleepTimerRemaining else { return }
                if remaining <= 1 {
                    self.sleepTimer?.invalidate()
                    self.sleepTimerRemaining = nil
                    if self.isPlaying {
                        self.togglePlayPause()
                    }
                } else {
                    self.sleepTimerRemaining = remaining - 1
                }
            }
        }
    }

    private func addToHistory(_ track: AudioTrack) {
        history.removeAll(where: { $0.id == track.id })
        history.insert(track, at: 0)
        if history.count > 500 {
            history = Array(history.prefix(500))
        }
        saveLocalData()
    }

    private func saveLocalData() {
        if let hData = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(hData, forKey: historyKey)
        }
        if let fData = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(fData, forKey: favoritesKey)
        }
    }

    private func loadLocalData() {
        if let hData = UserDefaults.standard.data(forKey: historyKey),
           let h = try? JSONDecoder().decode([AudioTrack].self, from: hData) {
            history = h
        }
        if let fData = UserDefaults.standard.data(forKey: favoritesKey),
           let f = try? JSONDecoder().decode([AudioTrack].self, from: fData) {
            favorites = f
        }
        if let dData = UserDefaults.standard.data(forKey: downloadsKey),
           let d = try? JSONDecoder().decode([AudioTrack].self, from: dData) {
            downloadedTracks = d.filter { localFileURL(for: $0) != nil }
        }
    }

    // MARK: - Offline Downloads
    private var downloadsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("OmniAudioDownloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func safeFileBase(for id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return id.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.reduce("") { $0 + String($1) }
    }

    func localFileURL(for track: AudioTrack) -> URL? {
        let base = safeFileBase(for: track.id)
        for ext in ["m4a", "mp3", "mp4"] {
            let candidate = downloadsDirectory.appendingPathComponent("\(base).\(ext)")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    func isDownloaded(_ track: AudioTrack) -> Bool {
        localFileURL(for: track) != nil
    }

    private func downloadSourceURL(for track: AudioTrack) -> URL? {
        let backendBase = (UserDefaults.standard.string(forKey: "omniaudio_backend_url") ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let isYouTubeID = track.platform.lowercased() == "youtube"
            && track.id.count == 11
            && !backendBase.isEmpty
        if isYouTubeID, let freshURL = URL(string: "\(backendBase)/api/stream/\(track.id)?download=1") {
            return freshURL
        }
        return URL(string: track.streamURL)
    }

    func downloadTrack(_ track: AudioTrack) {
        guard !downloadingIDs.contains(track.id), !isDownloaded(track) else { return }
        guard let remoteURL = downloadSourceURL(for: track) else { return }

        downloadingIDs.insert(track.id)
        downloadProgress[track.id] = 0.0
        Task {
            do {
                var request = URLRequest(url: remoteURL)
                request.timeoutInterval = 300
                let (tempURL, response) = try await downloadWithProgress(request: request) { [weak self] prog in
                    Task { @MainActor in
                        self?.downloadProgress[track.id] = prog
                    }
                }
                defer { try? FileManager.default.removeItem(at: tempURL) }

                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    downloadingIDs.remove(track.id)
                    downloadProgress.removeValue(forKey: track.id)
                    return
                }
                let mime = http.mimeType?.lowercased() ?? ""
                if mime.contains("json") || mime.contains("html") || mime.contains("text") {
                    downloadingIDs.remove(track.id)
                    downloadProgress.removeValue(forKey: track.id)
                    return
                }
                let ext = (mime.contains("mpeg") || track.streamURL.lowercased().contains(".mp3")) ? "mp3" : "m4a"
                let destURL = downloadsDirectory.appendingPathComponent("\(safeFileBase(for: track.id)).\(ext)")
                if FileManager.default.fileExists(atPath: destURL.path) {
                    try? FileManager.default.removeItem(at: destURL)
                }
                let attrs = try FileManager.default.attributesOfItem(atPath: tempURL.path)
                let fileSize = (attrs[.size] as? Int64) ?? 0
                guard fileSize > 20_000 else {
                    downloadingIDs.remove(track.id)
                    downloadProgress.removeValue(forKey: track.id)
                    return
                }
                try FileManager.default.moveItem(at: tempURL, to: destURL)

                downloadProgress[track.id] = 1.0
                if !downloadedTracks.contains(where: { $0.id == track.id }) {
                    downloadedTracks.insert(track, at: 0)
                    saveDownloads()
                }
            } catch {
                print("Download error: \(error.localizedDescription)")
            }
            downloadingIDs.remove(track.id)
            downloadProgress.removeValue(forKey: track.id)
        }
    }

    private func downloadWithProgress(
        request: URLRequest,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> (URL, URLResponse?) {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = TrackDownloadDelegate(onProgress: onProgress, continuation: continuation)
            let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
            delegate.session = session
            let task = session.downloadTask(with: request)
            task.resume()
        }
    }

    func deleteDownload(_ track: AudioTrack) {
        if let url = localFileURL(for: track) {
            try? FileManager.default.removeItem(at: url)
        }
        downloadedTracks.removeAll { $0.id == track.id }
        saveDownloads()
    }

    private func saveDownloads() {
        if let data = try? JSONEncoder().encode(downloadedTracks) {
            UserDefaults.standard.set(data, forKey: downloadsKey)
        }
    }

    private func cleanupPlayer() {
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        statusObserver?.invalidate()
        statusObserver = nil
        if let endObs = endObserver {
            NotificationCenter.default.removeObserver(endObs)
            endObserver = nil
        }
        player.pause()
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextTrack() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousTrack() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let posEvent = event as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in self?.seek(to: posEvent.positionTime) }
                return .success
            }
            return .commandFailed
        }
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else { return }
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.platform,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0.0
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        if let thumbStr = track.thumbnailURL, let url = URL(string: thumbStr) {
            Task.detached {
                if let (data, _) = try? await URLSession.shared.data(from: url),
                   let image = UIImage(data: data) {
                    let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                    await MainActor.run {
                        var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? info
                        updated[MPMediaItemPropertyArtwork] = artwork
                        MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
                    }
                }
            }
        }
    }

    private func updateNowPlayingElapsedTime() {
        guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else { return }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? playbackRate : 0.0
        info[MPMediaItemPropertyPlaybackDuration] = duration
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}


private final class TrackDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<(URL, URLResponse?), Error>?
    private var hasResumed = false
    var session: URLSession?

    init(
        onProgress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<(URL, URLResponse?), Error>
    ) {
        self.onProgress = onProgress
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let progress = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0.0), 1.0)
            onProgress(progress)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let safeTemp = FileManager.default.temporaryDirectory.appendingPathComponent("dl_\(UUID().uuidString).tmp")
        do {
            try FileManager.default.copyItem(at: location, to: safeTemp)
            if !hasResumed {
                hasResumed = true
                continuation?.resume(returning: (safeTemp, downloadTask.response))
                continuation = nil
            }
        } catch {
            if !hasResumed {
                hasResumed = true
                continuation?.resume(throwing: error)
                continuation = nil
            }
        }
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error, !hasResumed {
            hasResumed = true
            continuation?.resume(throwing: error)
            continuation = nil
        }
        session.finishTasksAndInvalidate()
    }
}

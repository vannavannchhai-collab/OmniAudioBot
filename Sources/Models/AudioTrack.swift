import Foundation

enum AudioPlatform: String, Codable, CaseIterable, Identifiable {
    case all = "All"
    case youtube = "YouTube"
    case tiktok = "TikTok"
    case soundcloud = "SoundCloud"
    case facebook = "Facebook"
    case instagram = "Instagram"
    case direct = "Direct"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .all: return "sparkles"
        case .youtube: return "play.rectangle.fill"
        case .tiktok: return "music.note"
        case .soundcloud: return "cloud.fill"
        case .facebook: return "f.cursive.circle.fill"
        case .instagram: return "camera.fill"
        case .direct: return "link"
        }
    }

    var accentHex: String {
        switch self {
        case .all: return "00E5FF"
        case .youtube: return "FF3B5C"
        case .tiktok: return "25F4EE"
        case .soundcloud: return "FF7700"
        case .facebook: return "1877F2"
        case .instagram: return "E1306C"
        case .direct: return "7C4DFF"
        }
    }
}

struct AudioTrack: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let artist: String
    let platform: String
    let duration: Double
    let thumbnailURL: String?
    let streamURL: String
    let webpageURL: String

    var formattedDuration: String {
        guard duration > 0 && duration.isFinite else { return "--:--" }
        let total = Int(duration)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    static func == (lhs: AudioTrack, rhs: AudioTrack) -> Bool {
        lhs.id == rhs.id && lhs.streamURL == rhs.streamURL
    }
}

struct ResolveResponse: Codable {
    let status: String
    let queryType: String?
    let tracks: [AudioTrack]?
    let has_more: Bool?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case status
        case queryType = "query_type"
        case tracks
        case has_more
        case error
    }
}

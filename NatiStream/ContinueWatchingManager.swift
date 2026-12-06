import Foundation

final class ContinueWatchingManager: ObservableObject {
    static let shared = ContinueWatchingManager()
    @Published var items: [WatchProgress] = []
    private let key = "nati_continue_watching"

    private init() { load() }

    func saveProgress(media: NatiMedia, currentTime: Double, duration: Double, sourceURL: String, season: Int? = nil, episode: Int? = nil) {
        guard duration > 0 else { return }
        let progress = currentTime / duration

        if progress > 0.93 {
            if season != nil {
                return
            }
            items.removeAll { $0.tmdbId == media.tmdbId }
            save()
            return
        }
        if progress < 0.02 { return }

        let wp = WatchProgress(
            tmdbId: media.tmdbId,
            title: media.title,
            poster: media.poster,
            backdrop: media.backdrop,
            type: media.type,
            currentTime: currentTime,
            duration: duration,
            progress: progress,
            sourceURL: sourceURL,
            lastWatched: Date(),
            season: season,
            episode: episode
        )

        items.removeAll { $0.tmdbId == media.tmdbId }
        items.insert(wp, at: 0)
        if items.count > 30 { items = Array(items.prefix(30)) }
        save()
    }

    func markEpisodeComplete(media: NatiMedia, season: Int, episode: Int, nextSeason: Int, nextEpisode: Int, sourceURL: String) {
        items.removeAll { $0.tmdbId == media.tmdbId }
        let wp = WatchProgress(
            tmdbId: media.tmdbId,
            title: media.title,
            poster: media.poster,
            backdrop: media.backdrop,
            type: media.type,
            currentTime: 0,
            duration: 1,
            progress: 0,
            sourceURL: sourceURL,
            lastWatched: Date(),
            season: nextSeason,
            episode: nextEpisode
        )
        items.insert(wp, at: 0)
        save()
    }

    func getProgress(tmdbId: Int) -> WatchProgress? {
        items.first { $0.tmdbId == tmdbId }
    }

    func remove(tmdbId: Int) {
        items.removeAll { $0.tmdbId == tmdbId }
        save()
    }

    func addImported(_ newItems: [WatchProgress]) {
        for item in newItems {
            if !items.contains(where: { $0.tmdbId == item.tmdbId }) {
                items.append(item)
            }
        }
        items.sort { $0.lastWatched > $1.lastWatched }
        if items.count > 30 { items = Array(items.prefix(30)) }
        save()
    }

    func clear() {
        items = []
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([WatchProgress].self, from: data) {
            items = decoded
        }
    }
}

struct WatchProgress: Codable, Identifiable {
    let tmdbId: Int
    let title: String
    let poster: String?
    let backdrop: String?
    let type: String
    let currentTime: Double
    let duration: Double
    let progress: Double
    let sourceURL: String
    let lastWatched: Date
    var season: Int?
    var episode: Int?
    var id: Int { tmdbId }

    var remainingText: String {
        let remaining = Int(duration - currentTime)
        if remaining > 3600 {
            return "\(remaining / 3600)h \((remaining % 3600) / 60)min restantes"
        }
        if remaining < 60 {
            return "\(max(1, remaining))s restantes"
        }
        return "\(remaining / 60) min restantes"
    }

    var episodeText: String? {
        guard let s = season, let e = episode else { return nil }
        return "S\(s) E\(e)"
    }

    var posterURL: URL? {
        guard let poster = poster, !poster.isEmpty else { return nil }
        if poster.hasPrefix("http") { return URL(string: poster) }
        return URL(string: "https://image.tmdb.org/t/p/w500\(poster)")
    }

    var backdropURL: URL? {
        guard let backdrop = backdrop, !backdrop.isEmpty else { return nil }
        if backdrop.hasPrefix("http") { return URL(string: backdrop) }
        return URL(string: "https://image.tmdb.org/t/p/w780\(backdrop)")
    }
}

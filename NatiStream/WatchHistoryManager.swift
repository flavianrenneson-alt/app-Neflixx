import Foundation

final class WatchHistoryManager: ObservableObject {
    static let shared = WatchHistoryManager()
    @Published var items: [WatchHistoryItem] = []
    private let key = "meta_watch_history"
    private static let maxItems = 100

    private init() { load() }

    func addEntry(media: MetaMedia, season: Int? = nil, episode: Int? = nil) {
        let entry = WatchHistoryItem(
            tmdbId: media.tmdbId,
            title: media.title,
            poster: media.poster,
            type: media.type,
            watchDate: Date(),
            season: season,
            episode: episode
        )
        items.removeAll { $0.tmdbId == media.tmdbId && $0.season == season && $0.episode == episode }
        items.insert(entry, at: 0)
        if items.count > Self.maxItems { items = Array(items.prefix(Self.maxItems)) }
        save()
    }

    func remove(id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    var todayItems: [WatchHistoryItem] {
        items.filter { Calendar.current.isDateInToday($0.watchDate) }
    }

    var thisWeekItems: [WatchHistoryItem] {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return items.filter { $0.watchDate > weekAgo && !Calendar.current.isDateInToday($0.watchDate) }
    }

    var olderItems: [WatchHistoryItem] {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return items.filter { $0.watchDate <= weekAgo }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([WatchHistoryItem].self, from: data) {
            items = decoded
        }
    }
}

struct WatchHistoryItem: Codable, Identifiable {
    let tmdbId: Int
    let title: String
    let poster: String?
    let type: String
    let watchDate: Date
    var season: Int?
    var episode: Int?

    var id: String { "\(tmdbId)_\(season ?? 0)_\(episode ?? 0)_\(watchDate.timeIntervalSince1970)" }

    var posterURL: URL? {
        guard let poster = poster, !poster.isEmpty else { return nil }
        if poster.hasPrefix("http") { return URL(string: poster) }
        return URL(string: "https://image.tmdb.org/t/p/w500\(poster)")
    }

    var episodeText: String? {
        guard let s = season, let e = episode else { return nil }
        return "S\(s) E\(e)"
    }

    var dateText: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: watchDate, relativeTo: Date())
    }
}

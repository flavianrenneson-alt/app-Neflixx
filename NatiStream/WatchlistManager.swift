import Foundation

final class WatchlistManager: ObservableObject {
    static let shared = WatchlistManager()
    @Published var items: [WatchlistItem] = []
    private let key = "nati_watchlist"

    private init() { load() }

    func isInList(_ tmdbId: Int) -> Bool {
        items.contains { $0.tmdbId == tmdbId }
    }

    func toggle(_ media: NatiMedia) {
        if let idx = items.firstIndex(where: { $0.tmdbId == media.tmdbId }) {
            items.remove(at: idx)
        } else {
            let item = WatchlistItem(
                tmdbId: media.tmdbId,
                title: media.title,
                poster: media.poster,
                type: media.type,
                addedDate: Date()
            )
            items.insert(item, at: 0)
        }
        save()
    }

    func mediaList() -> [NatiMedia] {
        items.map { item in
            NatiMedia(
                tmdbId: item.tmdbId,
                title: item.title,
                originalTitle: nil,
                year: nil,
                releaseDate: nil,
                overview: nil,
                rating: nil,
                poster: item.poster,
                backdrop: nil,
                type: item.type,
                genreIds: nil
            )
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([WatchlistItem].self, from: data) {
            items = decoded
        }
    }
}

struct WatchlistItem: Codable, Identifiable {
    let tmdbId: Int
    let title: String
    let poster: String?
    let type: String
    let addedDate: Date
    var id: Int { tmdbId }
}

import Foundation

struct NatiMedia: Codable, Identifiable, Hashable {
    let tmdbId: Int
    let title: String
    let originalTitle: String?
    let year: String?
    let releaseDate: String?
    let overview: String?
    let rating: Double?
    let poster: String?
    let backdrop: String?
    let type: String
    let genreIds: [Int]?

    var id: Int { tmdbId }

    var posterURL: URL? {
        guard let poster = poster, !poster.isEmpty else { return nil }
        if poster.hasPrefix("http") { return URL(string: poster) }
        return URL(string: "https://image.tmdb.org/t/p/w500\(poster)")
    }

    var backdropURL: URL? {
        guard let backdrop = backdrop, !backdrop.isEmpty else { return nil }
        if backdrop.hasPrefix("http") { return URL(string: backdrop) }
        return URL(string: "https://image.tmdb.org/t/p/w1280\(backdrop)")
    }

    var isMovie: Bool { type == "movie" }

    func hash(into hasher: inout Hasher) { hasher.combine(tmdbId) }
    static func == (lhs: NatiMedia, rhs: NatiMedia) -> Bool { lhs.tmdbId == rhs.tmdbId }
}

struct TMDBResponse: Codable {
    let results: [NatiMedia]
    let page: Int?
    let totalPages: Int?
}

enum ContentType: String, CaseIterable, Codable {
    case film = "Film"
    case serie = "Série"
    case anime = "Animé"
}

struct DownloadedMedia: Codable, Identifiable {
    let id: String
    let title: String
    let type: ContentType
    let localPath: String
    let downloadDate: Date
    let fileSize: Int64
}

struct VideoSource {
    let url: String
    let type: String
    let host: String
    let title: String
    let quality: String
    let language: String
}

struct TVSeason: Codable {
    let number: Int
    let name: String?
    let episodeCount: Int
    let year: String?
}

struct TVDetails: Codable {
    let tmdbId: Int
    let title: String
    let seasons: [TVSeason]?
}

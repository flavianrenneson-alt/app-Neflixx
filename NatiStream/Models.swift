import Foundation

enum MediaSource: String, Codable {
    case natistream, metaflix, both
}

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
    var source: MediaSource? = nil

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

enum Genre {
    static let names: [Int: String] = [
        28: "Action", 12: "Aventure", 16: "Animation", 35: "Comedie",
        80: "Crime", 99: "Documentaire", 18: "Drame", 10751: "Famille",
        14: "Fantaisie", 36: "Histoire", 27: "Horreur", 10402: "Musique",
        9648: "Mystere", 10749: "Romance", 878: "Sci-Fi", 53: "Thriller",
        10752: "Guerre", 37: "Western",
        10759: "Action", 10762: "Enfants", 10765: "Sci-Fi & Fantasy",
        10766: "Soap", 10768: "Guerre & Politique"
    ]
}

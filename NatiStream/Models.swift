import Foundation

// MARK: - Main Media Model

struct MetaMedia: Codable, Identifiable, Hashable {
    let tmdbId: Int
    let title: String
    let type: String
    let poster: String?
    let backdrop: String?
    let overview: String?
    let rating: Double?
    let year: String?
    let releaseDate: String?
    let runtime: Int?
    let seasonCount: Int?
    let logoPath: String?
    let genreIds: [Int]?

    var id: Int { tmdbId }
    var isMovie: Bool { type == "movie" }

    var posterURL: URL? {
        guard let p = poster, !p.isEmpty else { return nil }
        if p.hasPrefix("http") { return URL(string: p) }
        return URL(string: "https://image.tmdb.org/t/p/w500\(p)")
    }

    var backdropURL: URL? {
        guard let b = backdrop, !b.isEmpty else { return nil }
        if b.hasPrefix("http") { return URL(string: b) }
        return URL(string: "https://image.tmdb.org/t/p/w1280\(b)")
    }

    var logoURL: URL? {
        guard let l = logoPath, !l.isEmpty else { return nil }
        if l.hasPrefix("http") { return URL(string: l) }
        return URL(string: "https://image.tmdb.org/t/p/w500\(l)")
    }

    func hash(into hasher: inout Hasher) { hasher.combine(tmdbId) }
    static func == (lhs: MetaMedia, rhs: MetaMedia) -> Bool { lhs.tmdbId == rhs.tmdbId }
}

// MARK: - Detail Models

struct MediaDetail: Codable {
    let id: Int
    let title: String?
    let name: String?
    let type: String
    let posterPath: String?
    let backdropPath: String?
    let overview: String?
    let voteAverage: Double?
    let runtime: Int?
    let releaseDate: String?
    let firstAirDate: String?
    let genres: [Genre]?
    let cast: [CastMember]?
    let directors: [Director]?
    let similar: [RawCatalogItem]?
    let saga: SagaRef?
    let trailer: Trailer?
    let logoPath: String?
    let seasons: [TVSeason]?
    let available: Bool?
    let cam: Bool?
    let numberOfSeasons: Int?
    let numberOfEpisodes: Int?

    enum CodingKeys: String, CodingKey {
        case id, type, title, name, overview, runtime, genres, cast, directors
        case similar, saga, trailer, seasons, available, cam
        case posterPath = "poster_path"
        case backdropPath = "backdrop_path"
        case voteAverage = "vote_average"
        case releaseDate = "release_date"
        case firstAirDate = "first_air_date"
        case logoPath = "logo_path"
        case numberOfSeasons = "number_of_seasons"
        case numberOfEpisodes = "number_of_episodes"
    }

    var displayTitle: String { title ?? name ?? "Sans titre" }

    var displayDate: String? { releaseDate ?? firstAirDate }

    var displayYear: String? {
        guard let d = displayDate, d.count >= 4 else { return nil }
        return String(d.prefix(4))
    }

    var posterURL: URL? {
        guard let p = posterPath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(p)")
    }

    var backdropURL: URL? {
        guard let b = backdropPath, !b.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w1280\(b)")
    }

    var logoURL: URL? {
        guard let l = logoPath, !l.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(l)")
    }

    func toMetaMedia() -> MetaMedia {
        MetaMedia(
            tmdbId: id,
            title: displayTitle,
            type: type,
            poster: posterPath,
            backdrop: backdropPath,
            overview: overview,
            rating: voteAverage,
            year: displayYear,
            releaseDate: displayDate,
            runtime: runtime,
            seasonCount: numberOfSeasons,
            logoPath: logoPath,
            genreIds: genres?.compactMap(\.id)
        )
    }
}

struct Genre: Codable, Identifiable {
    let id: Int?
    let slug: String?
    let label: String?
    let name: String?
    let movieCount: Int?
    let tvCount: Int?

    var displayName: String { label ?? name ?? slug ?? "" }
    var identifier: String { slug ?? "\(id ?? 0)" }

    static let names: [Int: String] = [
        28: "Action", 12: "Aventure", 16: "Animation", 35: "Comédie",
        80: "Crime", 99: "Documentaire", 18: "Drame", 10751: "Famille",
        14: "Fantastique", 36: "Histoire", 27: "Horreur", 10402: "Musique",
        9648: "Mystère", 10749: "Romance", 878: "Science-Fiction",
        10770: "Téléfilm", 53: "Thriller", 10752: "Guerre", 37: "Western",
        10759: "Action & Aventure", 10762: "Kids", 10763: "News",
        10764: "Réalité", 10765: "Sci-Fi & Fantastique", 10766: "Soap",
        10767: "Talk", 10768: "Guerre & Politique"
    ]

    enum CodingKeys: String, CodingKey {
        case id, slug, label, name
        case movieCount = "movie"
        case tvCount = "tv"
    }
}

struct CastMember: Codable, Identifiable {
    let id: Int
    let name: String
    let character: String?
    let profilePath: String?

    enum CodingKeys: String, CodingKey {
        case id, name, character
        case profilePath = "profile_path"
    }

    var profileURL: URL? {
        guard let p = profilePath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w185\(p)")
    }
}

struct Director: Codable, Identifiable {
    let id: Int
    let name: String
    let profilePath: String?

    enum CodingKeys: String, CodingKey {
        case id, name
        case profilePath = "profile_path"
    }
}

struct TVSeason: Codable, Identifiable {
    let seasonNumber: Int
    let name: String?
    let episodeCount: Int
    let posterPath: String?

    var id: Int { seasonNumber }

    enum CodingKeys: String, CodingKey {
        case seasonNumber = "season_number"
        case name
        case episodeCount = "episode_count"
        case posterPath = "poster_path"
    }

    var posterURL: URL? {
        guard let p = posterPath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w300\(p)")
    }
}

struct Trailer: Codable {
    let key: String
    let name: String?

    var youtubeURL: URL? {
        URL(string: "https://www.youtube.com/watch?v=\(key)")
    }
}

// MARK: - Saga

struct SagaRef: Codable {
    let id: Int?
    let name: String?
}

struct Saga: Codable, Identifiable {
    let id: Int
    let name: String
    let overview: String?
    let backdropPath: String?
    let posterPath: String?
    let count: Int?
    let firstYear: String?
    let lastYear: String?
    let posters: [SagaMovie]?

    enum CodingKeys: String, CodingKey {
        case id, name, overview, count, posters
        case backdropPath = "backdrop_path"
        case posterPath = "poster_path"
        case firstYear = "first_year"
        case lastYear = "last_year"
    }

    var backdropURL: URL? {
        guard let b = backdropPath, !b.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w1280\(b)")
    }

    var posterURL: URL? {
        guard let p = posterPath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(p)")
    }
}

struct SagaMovie: Codable, Identifiable {
    let id: Int
    let title: String
    let posterPath: String?

    enum CodingKeys: String, CodingKey {
        case id, title
        case posterPath = "poster_path"
    }

    var posterURL: URL? {
        guard let p = posterPath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w300\(p)")
    }
}

// MARK: - New Episodes

struct NewEpisode: Codable, Identifiable {
    let tmdbId: Int
    let title: String
    let posterPath: String?
    let day: String?
    let season: Int?
    let episodes: [Int]?
    let newSeason: Bool?

    var id: String { "\(tmdbId)_s\(season ?? 0)_e\(episodes?.first ?? 0)" }

    enum CodingKeys: String, CodingKey {
        case tmdbId = "id"
        case title, day, season, episodes
        case posterPath = "poster_path"
        case newSeason = "new_season"
    }

    var posterURL: URL? {
        guard let p = posterPath, !p.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(p)")
    }

    var episodeLabel: String? {
        guard let s = season, let eps = episodes, let e = eps.first else { return nil }
        return "S\(s)E\(e)"
    }
}

// MARK: - Home Section

struct HomeSection: Identifiable {
    let key: String
    let title: String
    let layout: String
    let items: [MetaMedia]
    var id: String { key }
}

// MARK: - Catalog Results

struct CatalogResult {
    let page: Int
    let totalPages: Int
    let total: Int
    let items: [MetaMedia]
}

struct CatalogSagaResult {
    let page: Int
    let totalPages: Int
    let total: Int
    let items: [Saga]
}

// MARK: - Downloads

enum ContentType: String, CaseIterable, Codable {
    case film = "Film"
    case serie = "Série"
}

struct DownloadedMedia: Codable, Identifiable {
    let id: String
    let title: String
    let type: ContentType
    let localPath: String
    let downloadDate: Date
    let fileSize: Int64
}

// MARK: - Video Source

struct VideoSource {
    let url: String
    let quality: String
    let language: String
}

// MARK: - Internal API Structs

struct RawCatalogItem: Codable {
    let id: Int
    let type: String?
    let title: String?
    let name: String?
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: String?
    let firstAirDate: String?
    let overview: String?
    let voteAverage: Double?
    let logoPath: String?
    let runtime: Int?
    let seasonCount: Int?
    let heroLabel: String?

    enum CodingKeys: String, CodingKey {
        case id, type, title, name, overview, runtime
        case posterPath = "poster_path"
        case backdropPath = "backdrop_path"
        case releaseDate = "release_date"
        case firstAirDate = "first_air_date"
        case voteAverage = "vote_average"
        case logoPath = "logo_path"
        case seasonCount = "season_count"
        case heroLabel = "hero_label"
    }

    var displayTitle: String { title ?? name ?? "" }
    var displayDate: String? { releaseDate ?? firstAirDate }

    func toMetaMedia() -> MetaMedia {
        let yr: String? = {
            guard let d = displayDate, d.count >= 4 else { return nil }
            return String(d.prefix(4))
        }()
        return MetaMedia(
            tmdbId: id,
            title: displayTitle,
            type: type ?? "movie",
            poster: posterPath,
            backdrop: backdropPath,
            overview: overview,
            rating: voteAverage,
            year: yr,
            releaseDate: displayDate,
            runtime: runtime,
            seasonCount: seasonCount,
            logoPath: logoPath,
            genreIds: nil
        )
    }
}

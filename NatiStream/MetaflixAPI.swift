import Foundation

struct MetaflixSection: Identifiable {
    let key: String
    let title: String
    let layout: String
    let items: [NatiMedia]
    var id: String { key }
}

struct MetaflixGenre: Codable, Identifiable {
    let slug: String
    let label: String
    let movieCount: Int
    let tvCount: Int
    var id: String { slug }

    enum CodingKeys: String, CodingKey {
        case slug, label
        case movieCount = "movie"
        case tvCount = "tv"
    }
}

struct MetaflixNewEpisode: Codable, Identifiable {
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
        guard let p = posterPath else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/w500\(p)")
    }
}

final class MetaflixAPI {
    static let shared = MetaflixAPI()
    private let base = "https://metaflix.fr"
    private let session: URLSession
    private let streamSession: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1",
            "Referer": "https://metaflix.fr/",
            "Origin": "https://metaflix.fr"
        ]
        config.timeoutIntervalForRequest = 15
        config.urlCache = URLCache(memoryCapacity: 20_000_000, diskCapacity: 50_000_000)
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)

        let streamConfig = URLSessionConfiguration.default
        streamConfig.httpAdditionalHeaders = config.httpAdditionalHeaders
        streamConfig.timeoutIntervalForRequest = 30
        streamConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        streamSession = URLSession(configuration: streamConfig)
    }

    // MARK: - Raw API models

    private struct RawItem: Codable {
        let id: Int
        let type: String
        let title: String
        let poster_path: String?
        let backdrop_path: String?
        let release_date: String?
        let overview: String?
        let vote_average: Double?
        let logo_path: String?
        let runtime: Int?
        let season_count: Int?
        let hero_label: String?
    }

    private struct RawSection: Codable {
        let key: String
        let title: String
        let layout: String
        let items: [RawItem]
    }

    private struct CatalogResponse: Codable {
        let page: Int
        let totalPages: Int
        let total: Int
        let items: [RawItem]
    }

    private struct ItemsResponse: Codable {
        let items: [RawItem]
    }

    private struct SearchResponse: Codable {
        let items: [RawItem]
    }

    private struct StreamResponse: Codable {
        let url: String?
    }

    // MARK: - Conversion

    private func toNatiMedia(_ item: RawItem) -> NatiMedia {
        let year: String? = {
            guard let rd = item.release_date, !rd.isEmpty else { return nil }
            return String(rd.prefix(4))
        }()

        return NatiMedia(
            tmdbId: item.id,
            title: item.title,
            originalTitle: nil,
            year: year,
            releaseDate: item.release_date,
            overview: item.overview,
            rating: item.vote_average,
            poster: item.poster_path,
            backdrop: item.backdrop_path,
            type: item.type,
            genreIds: nil
        )
    }

    // MARK: - Public API

    func fetchHome() async throws -> [MetaflixSection] {
        let url = URL(string: "\(base)/api/home")!
        let (data, _) = try await session.data(from: url)
        let raw = try JSONDecoder().decode([RawSection].self, from: data)
        return raw.map { section in
            MetaflixSection(
                key: section.key,
                title: section.title,
                layout: section.layout,
                items: section.items.map(toNatiMedia)
            )
        }
    }

    func fetchCatalog(kind: String, page: Int = 1) async throws -> (items: [NatiMedia], totalPages: Int) {
        let url = URL(string: "\(base)/api/catalog?kind=\(kind)&page=\(page)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(CatalogResponse.self, from: data)
        return (items: response.items.map(toNatiMedia), totalPages: response.totalPages)
    }

    func fetchFeatured(kind: String) async throws -> [NatiMedia] {
        let url = URL(string: "\(base)/api/catalog/featured?kind=\(kind)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(ItemsResponse.self, from: data)
        return response.items.map(toNatiMedia)
    }

    func search(query: String) async throws -> [NatiMedia] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let url = URL(string: "\(base)/api/search?q=\(encoded)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(SearchResponse.self, from: data)
        return response.items.map(toNatiMedia)
    }

    func fetchStreamURL(tmdbId: Int, type: String, season: Int? = nil, episode: Int? = nil) async throws -> URL? {
        var urlStr: String
        if type == "tv" {
            urlStr = "\(base)/api/stream/tv/\(tmdbId)"
            if let s = season, let e = episode {
                urlStr += "?s=\(s)&e=\(e)"
            }
        } else {
            urlStr = "\(base)/api/stream/movie/\(tmdbId)"
        }
        let url = URL(string: urlStr)!
        let (data, _) = try await streamSession.data(from: url)
        let response = try JSONDecoder().decode(StreamResponse.self, from: data)
        guard let urlString = response.url, !urlString.isEmpty else { return nil }
        return URL(string: urlString)
    }

    func fetchGenres() async throws -> [MetaflixGenre] {
        let url = URL(string: "\(base)/api/catalog/genres")!
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode([MetaflixGenre].self, from: data)
    }

    func fetchNewEpisodes() async throws -> [MetaflixNewEpisode] {
        let url = URL(string: "\(base)/api/catalog/new-episodes?v=1")!
        let (data, _) = try await session.data(from: url)
        struct Resp: Codable { let items: [MetaflixNewEpisode] }
        let response = try JSONDecoder().decode(Resp.self, from: data)
        return response.items
    }
}

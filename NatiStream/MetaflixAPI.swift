import Foundation

final class MetaflixAPI {
    static let shared = MetaflixAPI()
    private let base = "https://metaflix.fr"
    private let session: URLSession
    private let streamSession: URLSession

    private init() {
        let headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1",
            "Referer": "https://metaflix.fr/",
            "Origin": "https://metaflix.fr"
        ]

        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = headers
        config.timeoutIntervalForRequest = 15
        config.urlCache = URLCache(memoryCapacity: 20_000_000, diskCapacity: 50_000_000)
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)

        let streamConfig = URLSessionConfiguration.default
        streamConfig.httpAdditionalHeaders = headers
        streamConfig.timeoutIntervalForRequest = 30
        streamConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        streamSession = URLSession(configuration: streamConfig)
    }

    // MARK: - Private Response Structs

    private struct RawSection: Codable {
        let key: String
        let title: String
        let layout: String
        let items: [RawCatalogItem]
    }

    private struct CatalogResponse: Codable {
        let page: Int
        let totalPages: Int
        let total: Int
        let items: [RawCatalogItem]
    }

    private struct ItemsResponse: Codable {
        let items: [RawCatalogItem]
    }

    private struct SearchResponse: Codable {
        let items: [RawCatalogItem]
    }

    private struct StreamResponse: Codable {
        let url: String?
    }

    private struct NewEpisodesResponse: Codable {
        let items: [NewEpisode]
    }

    private struct SagaCatalogResponse: Codable {
        let page: Int
        let totalPages: Int
        let total: Int
        let items: [Saga]
    }

    // MARK: - Home

    func fetchHome() async throws -> [HomeSection] {
        let url = URL(string: "\(base)/api/home")!
        let (data, _) = try await session.data(from: url)
        let raw = try JSONDecoder().decode([RawSection].self, from: data)
        return raw.map { section in
            HomeSection(
                key: section.key,
                title: section.title,
                layout: section.layout,
                items: section.items.map { $0.toMetaMedia() }
            )
        }
    }

    // MARK: - Catalog

    func fetchCatalog(kind: String, genre: String? = nil, page: Int = 1) async throws -> CatalogResult {
        var urlStr = "\(base)/api/catalog?kind=\(kind)&page=\(page)"
        if let g = genre, !g.isEmpty {
            urlStr += "&genre=\(g)"
        }
        let url = URL(string: urlStr)!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(CatalogResponse.self, from: data)
        return CatalogResult(
            page: response.page,
            totalPages: response.totalPages,
            total: response.total,
            items: response.items.map { $0.toMetaMedia() }
        )
    }

    // MARK: - Featured

    func fetchFeatured(kind: String) async throws -> [MetaMedia] {
        let url = URL(string: "\(base)/api/catalog/featured?kind=\(kind)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(ItemsResponse.self, from: data)
        return response.items.map { $0.toMetaMedia() }
    }

    // MARK: - Sagas

    func fetchSagas(page: Int = 1) async throws -> CatalogSagaResult {
        let url = URL(string: "\(base)/api/catalog/sagas?page=\(page)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(SagaCatalogResponse.self, from: data)
        return CatalogSagaResult(
            page: response.page,
            totalPages: response.totalPages,
            total: response.total,
            items: response.items
        )
    }

    // MARK: - Genres

    func fetchGenres() async throws -> [Genre] {
        let url = URL(string: "\(base)/api/catalog/genres")!
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode([Genre].self, from: data)
    }

    // MARK: - New Episodes

    func fetchNewEpisodes() async throws -> [NewEpisode] {
        let url = URL(string: "\(base)/api/catalog/new-episodes?v=1")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(NewEpisodesResponse.self, from: data)
        return response.items
    }

    // MARK: - Search

    func search(query: String) async throws -> [MetaMedia] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let url = URL(string: "\(base)/api/search?q=\(encoded)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(SearchResponse.self, from: data)
        return response.items.map { $0.toMetaMedia() }
    }

    // MARK: - Detail

    func fetchDetail(tmdbId: Int, type: String) async throws -> MediaDetail {
        let url = URL(string: "\(base)/api/title/\(type)/\(tmdbId)")!
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode(MediaDetail.self, from: data)
    }

    // MARK: - Stream

    func fetchStreamURL(tmdbId: Int, type: String, season: Int? = nil, episode: Int? = nil) async throws -> URL? {
        var urlStr = "\(base)/api/stream/\(type)/\(tmdbId)"
        if type == "tv", let s = season, let e = episode {
            urlStr += "?season=\(s)&episode=\(e)"
        }
        guard let url = URL(string: urlStr) else { return nil }

        for attempt in 0..<2 {
            do {
                let (data, response) = try await streamSession.data(from: url)
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    if attempt == 0 {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                    continue
                }
                let decoded = try JSONDecoder().decode(StreamResponse.self, from: data)
                if let urlString = decoded.url, !urlString.isEmpty, let result = URL(string: urlString) {
                    return result
                }
            } catch {
                if attempt == 0 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        return nil
    }
}

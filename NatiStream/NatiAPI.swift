import Foundation

final class NatiAPI {
    static let shared = NatiAPI()
    private let base = "https://natistream.fr"
    private let session: URLSession
    private let sourceSession: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        config.timeoutIntervalForRequest = 15
        config.urlCache = URLCache(memoryCapacity: 20_000_000, diskCapacity: 50_000_000)
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)

        let sourceConfig = URLSessionConfiguration.default
        sourceConfig.httpAdditionalHeaders = config.httpAdditionalHeaders
        sourceConfig.timeoutIntervalForRequest = 45
        sourceConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        sourceSession = URLSession(configuration: sourceConfig)
    }

    func fetchTrending(type: String) async throws -> [NatiMedia] {
        let url = URL(string: "\(base)/api/tmdb/list/trending?type=\(type)")!
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(TMDBResponse.self, from: data)
        return response.results
    }

    func fetchDiscover(type: String, genre: Int, page: Int = 1, lang: String? = nil) async throws -> TMDBResponse {
        var urlStr = "\(base)/api/tmdb/discover?type=\(type)&genre=\(genre)&page=\(page)"
        if let lang = lang { urlStr += "&lang=\(lang)" }
        let url = URL(string: urlStr)!
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode(TMDBResponse.self, from: data)
    }

    func search(query: String) async throws -> [NatiMedia] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let url = URL(string: "\(base)/api/tmdb/search?q=\(encoded)")!
        let (data, _) = try await session.data(from: url)
        if let arr = try? JSONDecoder().decode([NatiMedia].self, from: data) {
            return arr
        }
        if let response = try? JSONDecoder().decode(TMDBResponse.self, from: data) {
            return response.results
        }
        return []
    }

    func fetchSimilar(tmdbId: Int, type: String) async throws -> [NatiMedia] {
        let url = URL(string: "\(base)/api/tmdb/similar/\(type)/\(tmdbId)")!
        let (data, _) = try await session.data(from: url)
        if let arr = try? JSONDecoder().decode([NatiMedia].self, from: data) {
            return arr
        }
        if let response = try? JSONDecoder().decode(TMDBResponse.self, from: data) {
            return response.results
        }
        return []
    }

    func fetchTVDetails(tmdbId: Int) async throws -> TVDetails {
        let url = URL(string: "\(base)/api/tmdb/tv/\(tmdbId)")!
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode(TVDetails.self, from: data)
    }

    func fetchVideoSources(tmdbId: Int, type: String, season: Int? = nil, episode: Int? = nil) async throws -> [VideoSource] {
        var allSources: [VideoSource] = []
        var nextPage: Int? = nil
        var attempts = 0
        var previousURLs = Set<String>()

        repeat {
            let batch = try await fetchSourcePage(tmdbId: tmdbId, type: type, season: season, episode: episode, next: nextPage)
            let newURLs = Set(batch.sources.map { $0.url })

            if !newURLs.isEmpty && newURLs == previousURLs {
                break
            }
            previousURLs = newURLs

            for src in batch.sources {
                if !allSources.contains(where: { $0.url == src.url }) {
                    allSources.append(src)
                }
            }

            if batch.hasMore && batch.next != nil && batch.next != nextPage {
                nextPage = batch.next
            } else {
                nextPage = nil
            }
            attempts += 1
        } while nextPage != nil && attempts < 5

        if allSources.count < 3 {
            let retryBatch = try await fetchSourcePage(tmdbId: tmdbId, type: type, season: season, episode: episode, next: nil, retry: true)
            for src in retryBatch.sources {
                if !allSources.contains(where: { $0.url == src.url }) {
                    allSources.append(src)
                }
            }
        }

        let sorted = allSources.sorted { a, b in
            let qualityOrder = ["2160p": 0, "4K": 0, "1080p": 1, "720p": 2, "480p": 3]
            let aQ = qualityOrder.first(where: { a.quality.uppercased().contains($0.key.uppercased()) })?.value ?? 4
            let bQ = qualityOrder.first(where: { b.quality.uppercased().contains($0.key.uppercased()) })?.value ?? 4
            if aQ != bQ { return aQ < bQ }
            let aFr = a.language.lowercased().contains("fr") || a.language.lowercased().contains("multi")
            let bFr = b.language.lowercased().contains("fr") || b.language.lowercased().contains("multi")
            if aFr != bFr { return aFr }
            return false
        }
        return sorted
    }

    private struct SourcePageResult {
        let sources: [VideoSource]
        let hasMore: Bool
        let next: Int?
    }

    private func fetchSourcePage(tmdbId: Int, type: String, season: Int?, episode: Int?, next: Int?, retry: Bool = false) async throws -> SourcePageResult {
        var urlStr = "\(base)/api/sources/stream?tmdbId=\(tmdbId)&type=\(type)"
        if type == "tv", let s = season, let e = episode {
            urlStr += "&season=\(s)&episode=\(e)"
        }
        if let next = next {
            urlStr += "&next=\(next)"
        }
        if retry {
            urlStr += "&retry=1"
        }
        let url = URL(string: urlStr)!

        var request = URLRequest(url: url)
        request.setValue("https://natistream.fr/", forHTTPHeaderField: "Referer")
        request.setValue("https://natistream.fr", forHTTPHeaderField: "Origin")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        let (data, _) = try await sourceSession.data(for: request)
        guard let text = String(data: data, encoding: .utf8) else {
            return SourcePageResult(sources: [], hasMore: false, next: nil)
        }

        return parseSSE(text)
    }

    private func parseSSE(_ text: String) -> SourcePageResult {
        var sources: [VideoSource] = []
        var hasMore = false
        var nextVal: Int? = nil

        let blocks = text.components(separatedBy: "\n\n")
        for block in blocks {
            let lines = block.components(separatedBy: "\n")
            var eventName = ""
            var dataStr = ""

            for line in lines {
                if line.hasPrefix("event:") {
                    eventName = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    let val = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    dataStr += val
                }
            }

            if eventName == "sources" && !dataStr.isEmpty {
                if let jsonData = dataStr.data(using: .utf8),
                   let items = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                    for item in items {
                        if let itemUrl = item["url"] as? String, !itemUrl.isEmpty {
                            let serverStr: String
                            if let host = item["host"] as? String, !host.isEmpty {
                                serverStr = host
                            } else if let urlHost = URL(string: itemUrl)?.host?.lowercased() {
                                let parts = urlHost.split(separator: ".")
                                if parts.count >= 2 {
                                    serverStr = String(parts[parts.count - 2])
                                } else {
                                    serverStr = urlHost
                                }
                            } else if let server = item["server"] as? Int {
                                serverStr = "Serveur \(server)"
                            } else {
                                serverStr = ""
                            }
                            let src = VideoSource(
                                url: itemUrl,
                                type: item["type"] as? String ?? "unknown",
                                host: serverStr,
                                title: item["title"] as? String ?? "",
                                quality: item["quality"] as? String ?? "",
                                language: item["language"] as? String ?? ""
                            )
                            sources.append(src)
                        }
                    }
                }
            } else if eventName == "done" && !dataStr.isEmpty {
                if let jsonData = dataStr.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                    hasMore = obj["hasMore"] as? Bool ?? false
                    nextVal = obj["next"] as? Int
                }
            }
        }

        return SourcePageResult(sources: sources, hasMore: hasMore, next: nextVal)
    }
}

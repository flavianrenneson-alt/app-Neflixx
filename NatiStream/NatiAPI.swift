import Foundation

final class NatiAPI {
    static let shared = NatiAPI()
    private let base = "https://natistream.fr"
    private let session: URLSession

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

    func fetchVideoSources(tmdbId: Int, type: String, season: Int? = nil, episode: Int? = nil) async throws -> [VideoSource] {
        var allSources: [VideoSource] = []
        var nextPage: Int? = nil
        var attempts = 0

        repeat {
            let batch = try await fetchSourcePage(tmdbId: tmdbId, type: type, season: season, episode: episode, next: nextPage)
            for src in batch.sources {
                if !allSources.contains(where: { $0.url == src.url }) {
                    allSources.append(src)
                }
            }
            if batch.hasMore && allSources.isEmpty && batch.next != nil {
                nextPage = batch.next
            } else {
                nextPage = nil
            }
            attempts += 1
        } while nextPage != nil && attempts < 3

        return allSources
    }

    private struct SourcePageResult {
        let sources: [VideoSource]
        let hasMore: Bool
        let next: Int?
    }

    private func fetchSourcePage(tmdbId: Int, type: String, season: Int?, episode: Int?, next: Int?) async throws -> SourcePageResult {
        var urlStr = "\(base)/api/sources/stream?tmdbId=\(tmdbId)&type=\(type)"
        if type == "tv", let s = season, let e = episode {
            urlStr += "&season=\(s)&episode=\(e)"
        }
        if let next = next {
            urlStr += "&next=\(next)"
        }
        let url = URL(string: urlStr)!

        var request = URLRequest(url: url)
        request.setValue("https://natistream.fr/", forHTTPHeaderField: "Referer")
        request.setValue("https://natistream.fr", forHTTPHeaderField: "Origin")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30

        let (bytes, _) = try await session.bytes(for: request)
        var sources: [VideoSource] = []
        var currentEvent = ""
        var dataBuffer = ""
        var done = false
        var hasMore = false
        var nextVal: Int? = nil

        for try await line in bytes.lines {
            if done { break }

            if line.hasPrefix("event:") {
                let evt = line.replacingOccurrences(of: "event:", with: "").trimmingCharacters(in: .whitespaces)
                if evt == "done" || evt == "end" || evt == "error" {
                    currentEvent = evt
                    dataBuffer = ""
                    if evt == "error" { done = true }
                    continue
                }
                currentEvent = evt
                dataBuffer = ""
            } else if line.hasPrefix("data:") {
                dataBuffer += line.replacingOccurrences(of: "data:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.isEmpty {
                if currentEvent == "sources" && !dataBuffer.isEmpty {
                    if let jsonData = dataBuffer.data(using: .utf8),
                       let items = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                        for item in items {
                            if let itemUrl = item["url"] as? String, !itemUrl.isEmpty {
                                let src = VideoSource(
                                    url: itemUrl,
                                    type: item["type"] as? String ?? "unknown",
                                    host: item["host"] as? String ?? (item["server"] as? Int).map { "Serveur \($0)" } ?? "",
                                    title: item["title"] as? String ?? "",
                                    quality: item["quality"] as? String ?? "",
                                    language: item["language"] as? String ?? ""
                                )
                                sources.append(src)
                            }
                        }
                    }
                } else if (currentEvent == "done" || currentEvent == "end") && !dataBuffer.isEmpty {
                    if let jsonData = dataBuffer.data(using: .utf8),
                       let doneObj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                        hasMore = doneObj["hasMore"] as? Bool ?? false
                        nextVal = doneObj["next"] as? Int
                    }
                    done = true
                }
                currentEvent = ""
                dataBuffer = ""
            }
        }

        return SourcePageResult(sources: sources, hasMore: hasMore, next: nextVal)
    }
}

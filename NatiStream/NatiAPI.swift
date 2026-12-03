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
        let url = URL(string: "\(base)/api/search?q=\(encoded)")!
        let (data, _) = try await session.data(from: url)
        if let response = try? JSONDecoder().decode(TMDBResponse.self, from: data) {
            return response.results
        }
        return try JSONDecoder().decode([NatiMedia].self, from: data)
    }

    func fetchVideoSources(tmdbId: Int, type: String, season: Int? = nil, episode: Int? = nil) async throws -> [VideoSource] {
        var urlStr = "\(base)/api/sources/stream?tmdbId=\(tmdbId)&type=\(type)"
        if type == "tv", let s = season, let e = episode {
            urlStr += "&season=\(s)&episode=\(e)"
        }
        let url = URL(string: urlStr)!

        var request = URLRequest(url: url)
        request.setValue("https://natistream.fr/", forHTTPHeaderField: "Referer")
        request.setValue("https://natistream.fr", forHTTPHeaderField: "Origin")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        let (bytes, _) = try await session.bytes(for: request)
        var sources: [VideoSource] = []
        var currentEvent = ""
        var dataBuffer = ""

        for try await line in bytes.lines {
            if line.hasPrefix("event:") {
                currentEvent = line.replacingOccurrences(of: "event:", with: "").trimmingCharacters(in: .whitespaces)
                dataBuffer = ""
            } else if line.hasPrefix("data:") {
                dataBuffer = line.replacingOccurrences(of: "data:", with: "").trimmingCharacters(in: .whitespaces)
                if currentEvent == "sources", !dataBuffer.isEmpty {
                    if let jsonData = dataBuffer.data(using: .utf8),
                       let items = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                        for item in items {
                            if let itemUrl = item["url"] as? String {
                                let src = VideoSource(
                                    url: itemUrl,
                                    type: item["type"] as? String ?? "",
                                    host: item["host"] as? String ?? ""
                                )
                                sources.append(src)
                            }
                        }
                    }
                }
            } else if line.isEmpty {
                currentEvent = ""
                dataBuffer = ""
            }

            if !sources.isEmpty { break }
        }

        return sources
    }
}

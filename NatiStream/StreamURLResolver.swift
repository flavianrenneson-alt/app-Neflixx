import Foundation

final class StreamURLResolver {
    static let shared = StreamURLResolver()

    private let adDomains: Set<String> = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "adnxs.com", "taboola.com", "outbrain.com", "popads.net",
        "popcash.net", "propellerads.com", "exoclick.com",
        "trafficjunky.com", "clickadu.com", "adsterra.com",
        "criteo.com", "criteo.net", "pubmatic.com", "openx.net",
        "monetag.com", "profitablegatecpm.com", "highcpmrevenuegate.com",
        "highrevenuenetwork.com", "surfrivalry.com", "acscdn.com",
        "pushance.com", "pushnami.com", "onesignal.com",
        "amazon-adsystem.com", "media.net", "smartadserver.com",
        "rubiconproject.com", "bidswitch.net", "casalemedia.com",
        "demdex.net", "moatads.com", "serving-sys.com",
        "sharethrough.com", "smaato.net", "turn.com",
        "zedo.com", "richaudience.com", "teads.tv",
        "triplelift.com", "yieldlab.net", "notix.io",
        "gravitec.net", "sendpulse.com", "vdo.ai",
        "vidoomy.com", "cpmstar.com", "revenuehits.com",
    ]

    private init() {}

    func isAdURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return adDomains.contains(where: { host.contains($0) })
    }

    func headersForStream(_ url: URL) -> [String: String] {
        let host = url.host?.lowercased() ?? ""
        var headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"
        ]
        if host.contains("goliath") || host.contains("metaflix") {
            headers["Referer"] = "https://metaflix.fr/"
            headers["Origin"] = "https://metaflix.fr"
        } else if host.contains("natistream") {
            headers["Referer"] = "https://natistream.fr/"
            headers["Origin"] = "https://natistream.fr"
        }
        return headers
    }

    func resolveStreamURL(_ url: URL) async throws -> URL {
        if isAdURL(url) { throw StreamError.adURL }

        let config = URLSessionConfiguration.ephemeral
        config.httpAdditionalHeaders = headersForStream(url)
        config.timeoutIntervalForRequest = 15

        let delegate = RedirectCatcher()
        let resolveSession = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { resolveSession.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"

        let (_, response) = try await resolveSession.data(for: request)
        let finalURL = delegate.finalURL ?? url

        if isAdURL(finalURL) { throw StreamError.adURL }

        if let httpResponse = response as? HTTPURLResponse {
            let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
            let validTypes = ["video/", "application/x-mpegurl", "application/vnd.apple.mpegurl",
                              "application/octet-stream", "binary/octet-stream", "application/mp4"]
            let isVideo = validTypes.contains(where: { contentType.contains($0) })
            let urlStr = finalURL.absoluteString.lowercased()
            let isVideoURL = urlStr.contains(".mp4") || urlStr.contains(".m3u8") ||
                             urlStr.contains(".mkv") || urlStr.contains(".webm") ||
                             urlStr.contains("/hls/") || urlStr.contains("/manifest/")
            if !isVideo && !isVideoURL && httpResponse.statusCode == 200 {
                throw StreamError.notVideo
            }
        }

        return finalURL
    }

    enum StreamError: LocalizedError {
        case adURL, notVideo
        var errorDescription: String? {
            switch self {
            case .adURL: return "URL publicitaire bloquée"
            case .notVideo: return "URL non-vidéo détectée"
            }
        }
    }
}

private class RedirectCatcher: NSObject, URLSessionTaskDelegate {
    var finalURL: URL?

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if let url = request.url, StreamURLResolver.shared.isAdURL(url) {
            completionHandler(nil)
            return
        }
        finalURL = request.url
        completionHandler(request)
    }
}

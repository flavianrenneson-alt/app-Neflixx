import Foundation
import AVFoundation
import UIKit

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []
    @Published var lastCompletedId: String?
    @Published var lastError: String?
    @Published var downloadQueue: [QueuedDownload] = []

    var bgCompletionHandlers: [String: () -> Void] = [:]

    private static let bgId = "com.metaflix.bgdl"
    private static let hlsBgId = "com.metaflix.hlsdl"
    private static let maxConcurrentDownloads = 3
    private var bgSession: URLSession!
    private var hlsSession: AVAssetDownloadURLSession!
    private var hlsInfo: [String: HLSInfo] = [:]
    private var hlsLocations: [String: URL] = [:]
    private var speedTrackers: [String: SpeedTracker] = [:]
    private var retryCount: [String: Int] = [:]

    struct HLSInfo: Codable {
        let downloadId: String
        let title: String
        let typeName: String
    }

    struct DirectInfo: Codable {
        let title: String
        let typeName: String
    }

    struct QueuedDownload: Identifiable {
        let id: String
        let url: URL
        let title: String
        let type: ContentType
        let addedDate: Date
    }

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("MetaflixDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: Self.bgId)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://metaflix.fr/",
            "Origin": "https://metaflix.fr"
        ]
        bgSession = URLSession(configuration: config, delegate: self, delegateQueue: .main)

        let hlsConfig = URLSessionConfiguration.background(withIdentifier: Self.hlsBgId)
        hlsConfig.isDiscretionary = false
        hlsConfig.sessionSendsLaunchEvents = true
        hlsSession = AVAssetDownloadURLSession(configuration: hlsConfig, assetDownloadDelegate: self, delegateQueue: .main)

        loadCompleted()
        loadHLSInfo()
        restoreActiveDownloads()
    }

    static func headersForURL(_ url: URL) -> [String: String] {
        let host = url.host?.lowercased() ?? ""
        var headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15"
        ]
        if host.contains("goliath") || host.contains("metaflix") {
            headers["Referer"] = "https://metaflix.fr/"
            headers["Origin"] = "https://metaflix.fr"
        }
        return headers
    }

    // MARK: - Restore on app launch

    private func restoreActiveDownloads() {
        bgSession.getAllTasks { [weak self] tasks in
            guard let self = self else { return }
            for task in tasks where task.state == .running || task.state == .suspended {
                guard let desc = task.taskDescription, desc.hasPrefix("direct:") else { continue }
                let id = String(desc.dropFirst("direct:".count))
                guard !self.activeDownloads.contains(where: { $0.id == id }) else { continue }
                if let info = self.loadDirectInfo(id: id) {
                    let type = ContentType(rawValue: info.typeName) ?? .film
                    let dl = ActiveDownload(id: id, title: info.title, type: type,
                                            url: URL(string: "about:blank")!,
                                            progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0,
                                            isPaused: task.state == .suspended, isConverting: false)
                    self.activeDownloads.append(dl)
                }
            }
        }
        hlsSession.getAllTasks { [weak self] tasks in
            guard let self = self else { return }
            for task in tasks where task.state == .running || task.state == .suspended {
                guard let desc = task.taskDescription, desc.hasPrefix("hls:") else { continue }
                let id = String(desc.dropFirst("hls:".count))
                guard !self.activeDownloads.contains(where: { $0.id == id }) else { continue }
                if let info = self.hlsInfo[id] {
                    let type = ContentType(rawValue: info.typeName) ?? .film
                    let dl = ActiveDownload(id: id, title: info.title, type: type,
                                            url: URL(string: "about:blank")!,
                                            progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0,
                                            isPaused: task.state == .suspended, isConverting: false)
                    self.activeDownloads.append(dl)
                }
            }
        }
    }

    // MARK: - Start download

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }
        guard !activeDownloads.contains(where: { $0.title == title }) else { return }
        guard !completedMedia.contains(where: { $0.title == title }) else { return }

        if activeDownloads.count >= Self.maxConcurrentDownloads {
            let queued = QueuedDownload(id: UUID().uuidString, url: url, title: title, type: type, addedDate: Date())
            downloadQueue.append(queued)
            return
        }

        let id = UUID().uuidString
        let dl = ActiveDownload(id: id, title: title, type: type, url: url,
                                progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0,
                                isPaused: false, isConverting: false)
        activeDownloads.append(dl)
        speedTrackers[id] = SpeedTracker()

        if isHLS(url) {
            startHLSDownload(id: id, url: url, title: title, type: type)
        } else {
            startDirectDownload(id: id, url: url, title: title, type: type)
        }
    }

    private func startNextQueued() {
        guard activeDownloads.count < Self.maxConcurrentDownloads,
              !downloadQueue.isEmpty else { return }
        let next = downloadQueue.removeFirst()
        startDownload(url: next.url, title: next.title, type: next.type)
    }

    func removeFromQueue(id: String) {
        downloadQueue.removeAll { $0.id == id }
    }

    func pauseDownload(id: String) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        activeDownloads[idx].isPaused = true
        bgSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "direct:\(id)" { t.suspend() }
        }
        hlsSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "hls:\(id)" { t.suspend() }
        }
    }

    func resumeDownload(id: String) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        activeDownloads[idx].isPaused = false
        bgSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "direct:\(id)" { t.resume() }
        }
        hlsSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "hls:\(id)" { t.resume() }
        }
    }

    private func isHLS(_ url: URL) -> Bool {
        let p = url.absoluteString.lowercased()
        return p.contains(".m3u8") || p.contains("/hls/") ||
               p.contains("type=hls") || p.contains("format=hls") || p.contains("/manifest/")
    }

    // MARK: - Direct MP4 download

    private func startDirectDownload(id: String, url: URL, title: String, type: ContentType) {
        var req = URLRequest(url: url)
        let headers = Self.headersForURL(url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let task = bgSession.downloadTask(with: req)
        task.taskDescription = "direct:\(id)"
        saveDirectInfo(id: id, title: title, typeName: type.rawValue)
        task.resume()
    }

    // MARK: - HLS download

    private func startHLSDownload(id: String, url: URL, title: String, type: ContentType) {
        let headers = Self.headersForURL(url)
        var options: [String: Any] = [:]
        if !headers.isEmpty { options["AVURLAssetHTTPHeaderFieldsKey"] = headers }
        let asset = AVURLAsset(url: url, options: options.isEmpty ? nil : options)

        guard let task = hlsSession.makeAssetDownloadTask(asset: asset,
                                                            assetTitle: title,
                                                            assetArtworkData: nil,
                                                            options: nil) else {
            handleError(id: id)
            return
        }
        task.taskDescription = "hls:\(id)"
        hlsInfo[id] = HLSInfo(downloadId: id, title: title, typeName: type.rawValue)
        saveHLSInfo()
        task.resume()
    }

    // MARK: - Convert .movpkg to MP4

    private func convertToMP4(movpkgURL: URL, downloadId: String) {
        var bgTaskId: UIBackgroundTaskIdentifier = .invalid
        bgTaskId = UIApplication.shared.beginBackgroundTask {
            UIApplication.shared.endBackgroundTask(bgTaskId)
        }

        DispatchQueue.main.async {
            if let idx = self.activeDownloads.firstIndex(where: { $0.id == downloadId }) {
                self.activeDownloads[idx].isConverting = true
            }
        }

        Task {
            let mp4Path = self.downloadsDir.appendingPathComponent("\(downloadId).mp4")
            let asset = AVURLAsset(url: movpkgURL)

            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                asset.loadValuesAsynchronously(forKeys: ["playable", "tracks"]) { c.resume() }
            }

            let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
            let preset: String
            if presets.contains(AVAssetExportPresetPassthrough) { preset = AVAssetExportPresetPassthrough }
            else if presets.contains(AVAssetExportPresetHighestQuality) { preset = AVAssetExportPresetHighestQuality }
            else {
                await MainActor.run {
                    self.finishDownload(id: downloadId, localPath: movpkgURL.lastPathComponent)
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                }
                return
            }

            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                await MainActor.run {
                    self.finishDownload(id: downloadId, localPath: movpkgURL.lastPathComponent)
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                }
                return
            }

            try? FileManager.default.removeItem(at: mp4Path)
            session.outputURL = mp4Path
            session.outputFileType = .mp4

            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                session.exportAsynchronously { c.resume() }
            }

            let finalPath: String
            if session.status == .completed {
                try? FileManager.default.removeItem(at: movpkgURL)
                finalPath = "\(downloadId).mp4"
            } else {
                finalPath = movpkgURL.lastPathComponent
            }

            await MainActor.run {
                self.finishDownload(id: downloadId, localPath: finalPath)
                UIApplication.shared.endBackgroundTask(bgTaskId)
            }
        }
    }

    // MARK: - Completion

    private func finishDownload(id: String, localPath: String) {
        let fullURL: URL
        if localPath.hasPrefix("/") { fullURL = URL(fileURLWithPath: localPath) }
        else { fullURL = downloadsDir.appendingPathComponent(localPath) }
        let size = (try? FileManager.default.attributesOfItem(atPath: fullURL.path)[.size] as? Int64) ?? 0

        if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
            let dl = activeDownloads[idx]
            let media = DownloadedMedia(id: id, title: dl.title, type: dl.type,
                                        localPath: localPath, downloadDate: Date(), fileSize: size)
            activeDownloads.remove(at: idx)
            speedTrackers.removeValue(forKey: id)
            completedMedia.insert(media, at: 0)
            lastCompletedId = id
            saveCompleted()
        } else if let info = hlsInfo[id] {
            let type = ContentType(rawValue: info.typeName) ?? .film
            let media = DownloadedMedia(id: id, title: info.title, type: type,
                                        localPath: localPath, downloadDate: Date(), fileSize: size)
            completedMedia.insert(media, at: 0)
            lastCompletedId = id
            saveCompleted()
        } else if let info = loadDirectInfo(id: id) {
            let type = ContentType(rawValue: info.typeName) ?? .film
            let media = DownloadedMedia(id: id, title: info.title, type: type,
                                        localPath: localPath, downloadDate: Date(), fileSize: size)
            completedMedia.insert(media, at: 0)
            lastCompletedId = id
            saveCompleted()
        }

        hlsInfo.removeValue(forKey: id)
        hlsLocations.removeValue(forKey: id)
        saveHLSInfo()
        clearDirectInfo(id: id)
        retryCount.removeValue(forKey: id)
        startNextQueued()
    }

    // MARK: - Cancel / Delete

    func cancelDownload(id: String) {
        bgSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "direct:\(id)" { t.cancel() }
        }
        hlsSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == "hls:\(id)" { t.cancel() }
        }

        hlsInfo.removeValue(forKey: id)
        saveHLSInfo()
        try? FileManager.default.removeItem(at: downloadsDir.appendingPathComponent("\(id).mp4"))
        if let movpkgURL = hlsLocations[id] {
            try? FileManager.default.removeItem(at: movpkgURL)
        }
        hlsLocations.removeValue(forKey: id)

        let enumerator = FileManager.default.enumerator(at: downloadsDir, includingPropertiesForKeys: nil)
        while let fileURL = enumerator?.nextObject() as? URL {
            if fileURL.lastPathComponent.contains(id) && fileURL.pathExtension == "movpkg" {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }

        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        retryCount.removeValue(forKey: id)
        clearDirectInfo(id: id)
        startNextQueued()
    }

    func deleteMedia(_ media: DownloadedMedia) {
        let u: URL
        if media.localPath.hasPrefix("/") { u = URL(fileURLWithPath: media.localPath) }
        else { u = downloadsDir.appendingPathComponent(media.localPath) }
        try? FileManager.default.removeItem(at: u)
        completedMedia.removeAll { $0.id == media.id }
        saveCompleted()
    }

    func localURL(for media: DownloadedMedia) -> URL {
        if media.localPath.hasPrefix("/") { return URL(fileURLWithPath: media.localPath) }
        return downloadsDir.appendingPathComponent(media.localPath)
    }

    var totalStorageUsed: Int64 { completedMedia.reduce(0) { $0 + $1.fileSize } }

    // MARK: - Error & Retry

    private static let maxRetries = 3

    private func handleError(id: String) {
        let currentRetry = retryCount[id] ?? 0
        if currentRetry < Self.maxRetries,
           let dl = activeDownloads.first(where: { $0.id == id }) {
            retryCount[id] = currentRetry + 1
            let delay = Double(currentRetry + 1) * 2.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self else { return }
                self.activeDownloads.removeAll { $0.id == id }
                self.speedTrackers.removeValue(forKey: id)
                self.startDownloadWithId(id: id, url: dl.url, title: dl.title, type: dl.type)
            }
            return
        }

        let title = activeDownloads.first(where: { $0.id == id })?.title ?? hlsInfo[id]?.title ?? ""
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        hlsInfo.removeValue(forKey: id)
        hlsLocations.removeValue(forKey: id)
        saveHLSInfo()
        clearDirectInfo(id: id)
        retryCount.removeValue(forKey: id)
        lastError = title.isEmpty ? "Echec du telechargement" : "Echec : \(title)"
        startNextQueued()
    }

    private func startDownloadWithId(id: String, url: URL, title: String, type: ContentType) {
        let dl = ActiveDownload(id: id, title: title, type: type, url: url,
                                progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0,
                                isPaused: false, isConverting: false)
        activeDownloads.append(dl)
        speedTrackers[id] = SpeedTracker()

        if isHLS(url) {
            startHLSDownload(id: id, url: url, title: title, type: type)
        } else {
            startDirectDownload(id: id, url: url, title: title, type: type)
        }
    }

    // MARK: - Persistence

    private func saveCompleted() {
        if let data = try? JSONEncoder().encode(completedMedia) {
            UserDefaults.standard.set(data, forKey: "meta_completedMedia")
        }
    }

    private func loadCompleted() {
        if let data = UserDefaults.standard.data(forKey: "meta_completedMedia"),
           let m = try? JSONDecoder().decode([DownloadedMedia].self, from: data) {
            completedMedia = m
        }
    }

    private func saveHLSInfo() {
        if let data = try? JSONEncoder().encode(hlsInfo) {
            UserDefaults.standard.set(data, forKey: "meta_hlsDownloadInfo")
        }
    }

    private func loadHLSInfo() {
        if let data = UserDefaults.standard.data(forKey: "meta_hlsDownloadInfo"),
           let s = try? JSONDecoder().decode([String: HLSInfo].self, from: data) {
            hlsInfo = s
        }
    }

    private func saveDirectInfo(id: String, title: String, typeName: String) {
        var all = loadAllDirectInfo()
        all[id] = DirectInfo(title: title, typeName: typeName)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: "meta_directDownloadInfo")
        }
    }

    private func loadDirectInfo(id: String) -> DirectInfo? {
        loadAllDirectInfo()[id]
    }

    private func loadAllDirectInfo() -> [String: DirectInfo] {
        guard let data = UserDefaults.standard.data(forKey: "meta_directDownloadInfo"),
              let all = try? JSONDecoder().decode([String: DirectInfo].self, from: data) else { return [:] }
        return all
    }

    private func clearDirectInfo(id: String) {
        var all = loadAllDirectInfo()
        all.removeValue(forKey: id)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: "meta_directDownloadInfo")
        }
    }
}

// MARK: - URLSessionDownloadDelegate (direct MP4)
extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard session === bgSession else { return }
        guard let desc = downloadTask.taskDescription, desc.hasPrefix("direct:") else { return }
        let id = String(desc.dropFirst("direct:".count))
        let name = "\(id).mp4"
        let dest = downloadsDir.appendingPathComponent(name)
        try? FileManager.default.moveItem(at: location, to: dest)
        finishDownload(id: id, localPath: name)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard session === bgSession else { return }
        guard let desc = downloadTask.taskDescription, desc.hasPrefix("direct:") else { return }
        let id = String(desc.dropFirst("direct:".count))
        speedTrackers[id]?.addSample(bytes: bytesWritten)
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
            activeDownloads[idx].progress = progress
            activeDownloads[idx].speed = speedTrackers[id]?.currentSpeed ?? 0
            activeDownloads[idx].totalBytes = totalBytesExpectedToWrite
            activeDownloads[idx].downloadedBytes = totalBytesWritten
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error as NSError?, error.code != NSURLErrorCancelled else { return }
        guard let desc = task.taskDescription else { return }

        if desc.hasPrefix("direct:") {
            handleError(id: String(desc.dropFirst("direct:".count)))
        } else if desc.hasPrefix("hls:") {
            handleError(id: String(desc.dropFirst("hls:".count)))
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let id = session.configuration.identifier ?? ""
            self.bgCompletionHandlers[id]?()
            self.bgCompletionHandlers.removeValue(forKey: id)
        }
    }
}

// MARK: - AVAssetDownloadDelegate (HLS)
extension DownloadManager: AVAssetDownloadDelegate {
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        guard let desc = assetDownloadTask.taskDescription, desc.hasPrefix("hls:") else { return }
        let id = String(desc.dropFirst("hls:".count))
        hlsLocations[id] = location
        convertToMP4(movpkgURL: location, downloadId: id)
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange, totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        guard let desc = assetDownloadTask.taskDescription, desc.hasPrefix("hls:") else { return }
        let id = String(desc.dropFirst("hls:".count))

        var loaded = 0.0
        for range in loadedTimeRanges {
            loaded += range.timeRangeValue.duration.seconds
        }
        let expected = timeRangeExpectedToLoad.duration.seconds
        let progress = expected > 0 ? min(loaded / expected, 1.0) : 0

        let bytesEstimate = Int64(loaded * 500_000)
        speedTrackers[id]?.addSample(bytes: Int64(timeRange.duration.seconds * 500_000))

        if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
            activeDownloads[idx].progress = progress
            activeDownloads[idx].speed = speedTrackers[id]?.currentSpeed ?? 0
            activeDownloads[idx].downloadedBytes = bytesEstimate
            if expected > 0 {
                activeDownloads[idx].totalBytes = Int64(expected * 500_000)
            }
        }
    }
}

// MARK: - Models

struct ActiveDownload: Identifiable {
    let id: String
    let title: String
    let type: ContentType
    let url: URL
    var progress: Double
    var speed: Double
    var totalBytes: Int64
    var downloadedBytes: Int64
    var isPaused: Bool
    var isConverting: Bool

    var speedText: String {
        if isPaused { return "En pause" }
        if isConverting { return "Conversion..." }
        if speed <= 0 { return "" }
        if speed > 1_000_000 { return String(format: "%.1f MB/s", speed / 1_000_000) }
        if speed > 1000 { return String(format: "%.0f KB/s", speed / 1000) }
        return ""
    }

    var sizeText: String {
        if isConverting { return "Conversion en MP4..." }
        if totalBytes <= 0 && downloadedBytes <= 0 { return "\(Int(progress * 100))%" }
        let dl = ByteCountFormatter.string(fromByteCount: downloadedBytes, countStyle: .file)
        if totalBytes > 0 {
            let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            return "\(dl) / \(total)"
        }
        return dl
    }

    var etaText: String {
        guard speed > 0 && totalBytes > 0 && !isPaused && !isConverting else { return "" }
        let remaining = Double(totalBytes - downloadedBytes) / speed
        if remaining > 3600 { return String(format: "%.0fh %02.0fm", remaining / 3600, (remaining.truncatingRemainder(dividingBy: 3600)) / 60) }
        if remaining > 60 { return String(format: "%.0fm %02.0fs", remaining / 60, remaining.truncatingRemainder(dividingBy: 60)) }
        return String(format: "%.0fs", remaining)
    }
}

private class SpeedTracker {
    private var samples: [(date: Date, bytes: Int64)] = []

    func addSample(bytes: Int64) {
        let now = Date()
        samples.append((date: now, bytes: bytes))
        samples = samples.filter { now.timeIntervalSince($0.date) < 3 }
    }

    var currentSpeed: Double {
        guard samples.count >= 2, let first = samples.first, let last = samples.last else { return 0 }
        let interval = last.date.timeIntervalSince(first.date)
        guard interval > 0 else { return 0 }
        return Double(samples.reduce(Int64(0)) { $0 + $1.bytes }) / interval
    }
}

import Foundation
import AVFoundation

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []

    private var regularSession: URLSession!
    private var hlsSession: AVAssetDownloadURLSession!
    private var speedTrackers: [String: SpeedTracker] = [:]
    private var hlsTasks: [Int: String] = [:]
    private var regularTasks: [Int: String] = [:]

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()

        let bgConfig = URLSessionConfiguration.background(withIdentifier: "fr.natistream.downloads")
        bgConfig.isDiscretionary = false
        bgConfig.sessionSendsLaunchEvents = true
        bgConfig.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        regularSession = URLSession(configuration: bgConfig, delegate: self, delegateQueue: .main)

        let hlsConfig = URLSessionConfiguration.background(withIdentifier: "fr.natistream.hlsdownloads")
        hlsConfig.isDiscretionary = false
        hlsConfig.sessionSendsLaunchEvents = true
        hlsConfig.httpAdditionalHeaders = bgConfig.httpAdditionalHeaders
        hlsSession = AVAssetDownloadURLSession(configuration: hlsConfig, assetDownloadDelegate: self, delegateQueue: .main)

        loadCompleted()
    }

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }

        let id = UUID().uuidString
        let download = ActiveDownload(id: id, title: title, type: type, url: url, progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
        activeDownloads.append(download)
        speedTrackers[id] = SpeedTracker()

        if isHLSURL(url) {
            startHLSDownload(id: id, url: url, title: title)
        } else {
            startRegularDownload(id: id, url: url)
        }
    }

    private func isHLSURL(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        let query = (url.query ?? "").lowercased()
        return path.hasSuffix(".m3u8") || path.contains(".m3u8") || query.contains(".m3u8")
    }

    private func startHLSDownload(id: String, url: URL, title: String) {
        let referer = PlayerView.refererForURL(url)
        let origin = PlayerView.originForURL(url)
        let headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": referer,
            "Origin": origin
        ]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let sanitized = title.replacingOccurrences(of: "[^a-zA-Z0-9 ]", with: "", options: .regularExpression)

        if let task = hlsSession.makeAssetDownloadTask(asset: asset, assetTitle: sanitized, assetArtworkData: nil, options: [AVAssetDownloadTaskMinimumRequiredMediaBitrateKey: 2_000_000]) {
            task.taskDescription = id
            hlsTasks[task.taskIdentifier] = id
            task.resume()
        } else {
            startRegularDownload(id: id, url: url)
        }
    }

    private func startRegularDownload(id: String, url: URL) {
        var request = URLRequest(url: url)
        request.setValue(PlayerView.refererForURL(url), forHTTPHeaderField: "Referer")
        request.setValue(PlayerView.originForURL(url), forHTTPHeaderField: "Origin")

        let task = regularSession.downloadTask(with: request)
        task.taskDescription = id
        regularTasks[task.taskIdentifier] = id
        task.resume()
    }

    func cancelDownload(id: String) {
        regularSession.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
        hlsSession.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
    }

    func deleteMedia(_ media: DownloadedMedia) {
        let fileURL: URL
        if media.localPath.hasPrefix("/") || media.localPath.hasPrefix("file:") {
            fileURL = URL(fileURLWithPath: media.localPath)
        } else {
            fileURL = downloadsDir.appendingPathComponent(media.localPath)
        }
        try? FileManager.default.removeItem(at: fileURL)
        completedMedia.removeAll { $0.id == media.id }
        saveCompleted()
    }

    func localURL(for media: DownloadedMedia) -> URL {
        if media.localPath.hasPrefix("/") {
            return URL(fileURLWithPath: media.localPath)
        }
        return downloadsDir.appendingPathComponent(media.localPath)
    }

    var totalStorageUsed: Int64 {
        completedMedia.reduce(0) { $0 + $1.fileSize }
    }

    private func completeDownload(id: String, location: URL, isHLS: Bool) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        let download = activeDownloads[idx]

        let localPath: String
        let fileSize: Int64

        if isHLS {
            localPath = location.path
            fileSize = folderSize(at: location)
        } else {
            let filename = "\(id).mp4"
            let dest = downloadsDir.appendingPathComponent(filename)
            try? FileManager.default.moveItem(at: location, to: dest)
            localPath = filename
            fileSize = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? 0
        }

        let media = DownloadedMedia(
            id: id,
            title: download.title,
            type: download.type,
            localPath: localPath,
            downloadDate: Date(),
            fileSize: fileSize
        )

        completedMedia.insert(media, at: 0)
        activeDownloads.remove(at: idx)
        speedTrackers.removeValue(forKey: id)
        saveCompleted()
    }

    private func folderSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    private func updateProgress(id: String, progress: Double, bytesWritten: Int64, totalBytes: Int64, downloadedBytes: Int64) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        speedTrackers[id]?.addSample(bytes: bytesWritten)
        let speed = speedTrackers[id]?.currentSpeed ?? 0
        activeDownloads[idx].progress = progress
        activeDownloads[idx].speed = speed
        activeDownloads[idx].totalBytes = totalBytes
        activeDownloads[idx].downloadedBytes = downloadedBytes
    }

    private func handleError(id: String) {
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
    }

    private func saveCompleted() {
        if let data = try? JSONEncoder().encode(completedMedia) {
            UserDefaults.standard.set(data, forKey: "completedMedia")
        }
    }

    private func loadCompleted() {
        if let data = UserDefaults.standard.data(forKey: "completedMedia"),
           let media = try? JSONDecoder().decode([DownloadedMedia].self, from: data) {
            completedMedia = media
        }
    }
}

// MARK: - URLSessionDownloadDelegate (MP4 + shared error handling)
extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        completeDownload(id: id, location: location, isHLS: false)
        regularTasks.removeValue(forKey: downloadTask.taskIdentifier)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        updateProgress(id: id, progress: progress, bytesWritten: bytesWritten, totalBytes: totalBytesExpectedToWrite, downloadedBytes: totalBytesWritten)
    }

    @objc func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        if let error = error as NSError?, error.code != NSURLErrorCancelled {
            handleError(id: id)
        }
        regularTasks.removeValue(forKey: task.taskIdentifier)
        hlsTasks.removeValue(forKey: task.taskIdentifier)
    }
}

// MARK: - AVAssetDownloadDelegate (HLS)
extension DownloadManager: AVAssetDownloadDelegate {
    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = assetDownloadTask.taskDescription else { return }
        completeDownload(id: id, location: location, isHLS: true)
        hlsTasks.removeValue(forKey: assetDownloadTask.taskIdentifier)
    }

    func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange, totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        guard let id = assetDownloadTask.taskDescription else { return }

        var loaded = 0.0
        for value in loadedTimeRanges {
            let range = value.timeRangeValue
            loaded += range.duration.seconds
        }
        let expected = timeRangeExpectedToLoad.duration.seconds
        let progress = expected > 0 ? min(loaded / expected, 1.0) : 0

        let estimatedTotal: Int64 = 500_000_000
        let downloadedEst = Int64(progress * Double(estimatedTotal))

        updateProgress(id: id, progress: progress, bytesWritten: Int64(loaded * 100_000), totalBytes: estimatedTotal, downloadedBytes: downloadedEst)
    }
}

struct ActiveDownload: Identifiable {
    let id: String
    let title: String
    let type: ContentType
    let url: URL
    var progress: Double
    var speed: Double
    var totalBytes: Int64
    var downloadedBytes: Int64

    var speedText: String {
        if speed > 1_000_000 {
            return String(format: "%.1f MB/s", speed / 1_000_000)
        } else if speed > 1000 {
            return String(format: "%.0f KB/s", speed / 1000)
        }
        return ""
    }

    var sizeText: String {
        let dl = ByteCountFormatter.string(fromByteCount: downloadedBytes, countStyle: .file)
        if totalBytes > 0 {
            let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            return "\(dl) / \(total)"
        }
        return dl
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
        guard samples.count >= 2,
              let first = samples.first,
              let last = samples.last else { return 0 }
        let interval = last.date.timeIntervalSince(first.date)
        guard interval > 0 else { return 0 }
        let totalBytes = samples.reduce(Int64(0)) { $0 + $1.bytes }
        return Double(totalBytes) / interval
    }
}

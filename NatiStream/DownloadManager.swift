import Foundation
import AVFoundation

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []
    @Published var lastCompletedId: String?
    @Published var lastError: String?

    private var downloadSession: URLSession!
    private var exportSessions: [String: AVAssetExportSession] = [:]
    private var progressTimers: [String: Timer] = [:]
    private var downloadTasks: [Int: String] = [:]
    private var speedTrackers: [String: SpeedTracker] = [:]
    private var downloadMeta: [String: (title: String, type: ContentType)] = [:]

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()

        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 7200
        downloadSession = URLSession(configuration: config, delegate: self, delegateQueue: .main)

        loadCompleted()
        cleanOrphanedHLSFolders()
    }

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }

        let id = UUID().uuidString
        let download = ActiveDownload(id: id, title: title, type: type, url: url, progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
        activeDownloads.append(download)
        speedTrackers[id] = SpeedTracker()
        downloadMeta[id] = (title: title, type: type)

        if isHLSURL(url) {
            startHLSExport(id: id, url: url)
        } else {
            startRegularDownload(id: id, url: url)
        }
    }

    private func isHLSURL(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        let query = (url.query ?? "").lowercased()
        return path.hasSuffix(".m3u8") || path.contains(".m3u8") || query.contains(".m3u8")
    }

    // MARK: - HLS → MP4 export

    private func startHLSExport(id: String, url: URL) {
        let headers = PlayerView.headersForURL(url)
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])

        asset.loadValuesAsynchronously(forKeys: ["playable", "tracks", "duration"]) { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard self.activeDownloads.contains(where: { $0.id == id }) else { return }

                var error: NSError?
                let status = asset.statusOfValue(forKey: "playable", error: &error)
                guard status == .loaded else {
                    self.handleError(id: id)
                    return
                }

                let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
                let preset: String
                if presets.contains(AVAssetExportPresetHighestQuality) {
                    preset = AVAssetExportPresetHighestQuality
                } else if presets.contains(AVAssetExportPresetMediumQuality) {
                    preset = AVAssetExportPresetMediumQuality
                } else if presets.contains(AVAssetExportPresetPassthrough) {
                    preset = AVAssetExportPresetPassthrough
                } else {
                    self.handleError(id: id)
                    return
                }

                guard let exportSession = AVAssetExportSession(asset: asset, presetName: preset) else {
                    self.handleError(id: id)
                    return
                }

                let filename = "\(id).mp4"
                let dest = self.downloadsDir.appendingPathComponent(filename)
                try? FileManager.default.removeItem(at: dest)
                exportSession.outputURL = dest
                exportSession.outputFileType = .mp4
                exportSession.shouldOptimizeForNetworkUse = true

                self.exportSessions[id] = exportSession

                let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    let progress = Double(exportSession.progress)
                    if let idx = self.activeDownloads.firstIndex(where: { $0.id == id }) {
                        self.activeDownloads[idx].progress = progress
                    }
                }
                self.progressTimers[id] = timer

                exportSession.exportAsynchronously { [weak self] in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        self.progressTimers[id]?.invalidate()
                        self.progressTimers.removeValue(forKey: id)
                        self.exportSessions.removeValue(forKey: id)

                        if exportSession.status == .completed {
                            self.finishDownload(id: id, localPath: filename)
                        } else {
                            self.handleError(id: id)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Regular MP4 download

    private func startRegularDownload(id: String, url: URL) {
        var request = URLRequest(url: url)
        let headers = PlayerView.headersForURL(url)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let task = downloadSession.downloadTask(with: request)
        task.taskDescription = id
        downloadTasks[task.taskIdentifier] = id
        task.resume()
    }

    // MARK: - Completion

    private func finishDownload(id: String, localPath: String) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        let download = activeDownloads[idx]

        let fullPath: URL
        if localPath.hasPrefix("/") {
            fullPath = URL(fileURLWithPath: localPath)
        } else {
            fullPath = downloadsDir.appendingPathComponent(localPath)
        }
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: fullPath.path)[.size] as? Int64) ?? 0

        let media = DownloadedMedia(
            id: id,
            title: download.title,
            type: download.type,
            localPath: localPath,
            downloadDate: Date(),
            fileSize: fileSize
        )

        activeDownloads.remove(at: idx)
        speedTrackers.removeValue(forKey: id)
        downloadMeta.removeValue(forKey: id)
        completedMedia.insert(media, at: 0)
        lastCompletedId = id
        saveCompleted()
    }

    // MARK: - Cancel / Delete

    func cancelDownload(id: String) {
        downloadSession.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
        exportSessions[id]?.cancelExport()
        exportSessions.removeValue(forKey: id)
        progressTimers[id]?.invalidate()
        progressTimers.removeValue(forKey: id)
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        downloadMeta.removeValue(forKey: id)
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

    // MARK: - Error

    private func handleError(id: String) {
        let title = activeDownloads.first(where: { $0.id == id })?.title ?? "Inconnu"
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        downloadMeta.removeValue(forKey: id)
        lastError = "Echec du telechargement : \(title)"
    }

    // MARK: - Persistence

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

    private func cleanOrphanedHLSFolders() {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: downloadsDir, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for item in contents {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                try? fm.removeItem(at: item)
            }
        }
    }
}

// MARK: - URLSessionDownloadDelegate
extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        downloadTasks.removeValue(forKey: downloadTask.taskIdentifier)

        let filename = "\(id).mp4"
        let dest = downloadsDir.appendingPathComponent(filename)
        try? FileManager.default.moveItem(at: location, to: dest)
        finishDownload(id: id, localPath: filename)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        speedTrackers[id]?.addSample(bytes: bytesWritten)
        let speed = speedTrackers[id]?.currentSpeed ?? 0
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0

        if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
            activeDownloads[idx].progress = progress
            activeDownloads[idx].speed = speed
            activeDownloads[idx].totalBytes = totalBytesExpectedToWrite
            activeDownloads[idx].downloadedBytes = totalBytesWritten
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        downloadTasks.removeValue(forKey: task.taskIdentifier)
        if let error = error as NSError?, error.code != NSURLErrorCancelled {
            handleError(id: id)
        }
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
        if speed < 0 { return "" }
        if speed > 1_000_000 {
            return String(format: "%.1f MB/s", speed / 1_000_000)
        } else if speed > 1000 {
            return String(format: "%.0f KB/s", speed / 1000)
        }
        return ""
    }

    var sizeText: String {
        if totalBytes <= 0 && downloadedBytes <= 0 {
            return "\(Int(progress * 100))%"
        }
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

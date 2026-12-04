import Foundation

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []

    private var session: URLSession!
    private var tasks: [Int: String] = [:]
    private var speedTrackers: [String: SpeedTracker] = [:]

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: "fr.natistream.downloads.\(Int(Date().timeIntervalSince1970))")
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        loadCompleted()
    }

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }

        let id = UUID().uuidString
        let download = ActiveDownload(id: id, title: title, type: type, url: url, progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
        activeDownloads.append(download)
        speedTrackers[id] = SpeedTracker()

        var request = URLRequest(url: url)
        request.setValue("https://natistream.fr/", forHTTPHeaderField: "Referer")
        request.setValue("https://natistream.fr", forHTTPHeaderField: "Origin")

        let task = session.downloadTask(with: request)
        task.taskDescription = id
        tasks[task.taskIdentifier] = id
        task.resume()
    }

    func cancelDownload(id: String) {
        session.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
    }

    func deleteMedia(_ media: DownloadedMedia) {
        let fileURL = downloadsDir.appendingPathComponent(media.localPath)
        try? FileManager.default.removeItem(at: fileURL)
        completedMedia.removeAll { $0.id == media.id }
        saveCompleted()
    }

    func localURL(for media: DownloadedMedia) -> URL {
        downloadsDir.appendingPathComponent(media.localPath)
    }

    var totalStorageUsed: Int64 {
        completedMedia.reduce(0) { $0 + $1.fileSize }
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

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription,
              let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }

        let download = activeDownloads[idx]
        let filename = "\(id).mp4"
        let dest = downloadsDir.appendingPathComponent(filename)

        try? FileManager.default.moveItem(at: location, to: dest)

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? 0

        let media = DownloadedMedia(
            id: id,
            title: download.title,
            type: download.type,
            localPath: filename,
            downloadDate: Date(),
            fileSize: fileSize
        )

        completedMedia.insert(media, at: 0)
        activeDownloads.remove(at: idx)
        tasks.removeValue(forKey: downloadTask.taskIdentifier)
        speedTrackers.removeValue(forKey: id)
        saveCompleted()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription,
              let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }

        let progress: Double
        if totalBytesExpectedToWrite > 0 {
            progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        } else {
            progress = 0
        }

        speedTrackers[id]?.addSample(bytes: bytesWritten)
        let speed = speedTrackers[id]?.currentSpeed ?? 0

        activeDownloads[idx].progress = progress
        activeDownloads[idx].speed = speed
        activeDownloads[idx].totalBytes = totalBytesExpectedToWrite
        activeDownloads[idx].downloadedBytes = totalBytesWritten
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        if error != nil {
            activeDownloads.removeAll { $0.id == id }
            tasks.removeValue(forKey: task.taskIdentifier)
            speedTrackers.removeValue(forKey: id)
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

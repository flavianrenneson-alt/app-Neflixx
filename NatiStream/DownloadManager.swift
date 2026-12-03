import Foundation

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []

    private var session: URLSession!
    private var tasks: [Int: ActiveDownload] = [:]

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: "fr.natistream.downloads")
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        loadCompleted()
    }

    func startDownload(url: URL, title: String, type: ContentType) {
        let id = UUID().uuidString
        let download = ActiveDownload(id: id, title: title, type: type, url: url, progress: 0)
        activeDownloads.append(download)

        let task = session.downloadTask(with: url)
        task.taskDescription = id
        tasks[task.taskIdentifier] = download
        task.resume()
    }

    func cancelDownload(id: String) {
        session.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
        activeDownloads.removeAll { $0.id == id }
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
        let ext = download.url.pathExtension.isEmpty ? "mp4" : download.url.pathExtension
        let filename = "\(id).\(ext)"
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
        activeDownloads[idx].progress = progress
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        if error != nil {
            activeDownloads.removeAll { $0.id == id }
            tasks.removeValue(forKey: task.taskIdentifier)
        }
    }
}

struct ActiveDownload: Identifiable {
    let id: String
    let title: String
    let type: ContentType
    let url: URL
    var progress: Double
}

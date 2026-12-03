import Foundation
import SwiftUI
import Combine

class DownloadManager: ObservableObject {
    @Published var downloads: [DownloadItem] = []
    @Published var completedDownloads: [DownloadedMedia] = []

    private let fileManager = FileManager.default
    private var activeTasks: [String: URLSessionDownloadTask] = [:]
    private let storageKey = "natistream_downloads"

    struct DownloadItem: Identifiable {
        let id: String
        let title: String
        let type: ContentType
        var progress: Double = 0
        var isCompleted: Bool = false
        var error: String?
    }

    init() {
        loadCompletedDownloads()
    }

    var downloadsDirectory: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func startDownload(url: URL, title: String, posterURL: String, type: ContentType) {
        let id = UUID().uuidString
        let item = DownloadItem(id: id, title: title, type: type)

        DispatchQueue.main.async {
            self.downloads.append(item)
        }

        let session = URLSession(configuration: .default, delegate: DownloadDelegate(manager: self, itemId: id), delegateQueue: nil)
        let task = session.downloadTask(with: url)
        activeTasks[id] = task
        task.resume()
    }

    func updateProgress(for id: String, progress: Double) {
        DispatchQueue.main.async {
            if let index = self.downloads.firstIndex(where: { $0.id == id }) {
                self.downloads[index].progress = progress
            }
        }
    }

    func completeDownload(for id: String, tempURL: URL) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        let item = downloads[index]
        let fileName = "\(item.title.replacingOccurrences(of: " ", with: "_"))_\(id.prefix(8)).mp4"
        let destURL = downloadsDirectory.appendingPathComponent(fileName)

        do {
            try fileManager.moveItem(at: tempURL, to: destURL)

            let attrs = try fileManager.attributesOfItem(atPath: destURL.path)
            let fileSize = attrs[.size] as? Int64 ?? 0

            let media = DownloadedMedia(
                id: id,
                title: item.title,
                posterURL: "",
                type: item.type,
                localPath: destURL.path,
                downloadDate: Date(),
                fileSize: fileSize
            )

            DispatchQueue.main.async {
                self.downloads[index].isCompleted = true
                self.completedDownloads.append(media)
                self.saveCompletedDownloads()
            }
        } catch {
            DispatchQueue.main.async {
                self.downloads[index].error = error.localizedDescription
            }
        }
        activeTasks.removeValue(forKey: id)
    }

    func failDownload(for id: String, error: Error) {
        DispatchQueue.main.async {
            if let index = self.downloads.firstIndex(where: { $0.id == id }) {
                self.downloads[index].error = error.localizedDescription
            }
        }
        activeTasks.removeValue(forKey: id)
    }

    func cancelDownload(id: String) {
        activeTasks[id]?.cancel()
        activeTasks.removeValue(forKey: id)
        DispatchQueue.main.async {
            self.downloads.removeAll { $0.id == id }
        }
    }

    func deleteDownload(_ media: DownloadedMedia) {
        try? fileManager.removeItem(atPath: media.localPath)
        DispatchQueue.main.async {
            self.completedDownloads.removeAll { $0.id == media.id }
            self.saveCompletedDownloads()
        }
    }

    private func saveCompletedDownloads() {
        if let data = try? JSONEncoder().encode(completedDownloads) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadCompletedDownloads() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode([DownloadedMedia].self, from: data) else { return }
        completedDownloads = saved.filter { fileManager.fileExists(atPath: $0.localPath) }
    }

    func formattedSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
    let manager: DownloadManager
    let itemId: String

    init(manager: DownloadManager, itemId: String) {
        self.manager = manager
        self.itemId = itemId
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        manager.completeDownload(for: itemId, tempURL: location)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let progress = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0
        manager.updateProgress(for: itemId, progress: progress)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            manager.failDownload(for: itemId, error: error)
        }
    }
}

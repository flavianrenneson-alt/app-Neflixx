import Foundation
import AVFoundation

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []
    @Published var lastCompletedId: String?
    @Published var lastError: String?

    private var downloadSession: URLSession!
    private var downloadTasks: [Int: String] = [:]
    private var hlsTasks: [String: Task<Void, Never>] = [:]
    private var speedTrackers: [String: SpeedTracker] = [:]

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
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15"
        ]
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 7200
        downloadSession = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        loadCompleted()
        cleanOldFolders()
    }

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }

        let id = UUID().uuidString
        let dl = ActiveDownload(id: id, title: title, type: type, url: url, progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
        activeDownloads.append(dl)
        speedTrackers[id] = SpeedTracker()

        if isHLS(url) {
            startHLSDownload(id: id, url: url)
        } else {
            startDirectDownload(id: id, url: url)
        }
    }

    private func isHLS(_ url: URL) -> Bool {
        let p = url.path.lowercased()
        let q = (url.query ?? "").lowercased()
        return p.hasSuffix(".m3u8") || p.contains(".m3u8") || q.contains("m3u8")
    }

    // MARK: - Direct MP4 download

    private func startDirectDownload(id: String, url: URL) {
        var request = URLRequest(url: url)
        let headers = PlayerView.headersForURL(url)
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let task = downloadSession.downloadTask(with: request)
        task.taskDescription = id
        downloadTasks[task.taskIdentifier] = id
        task.resume()
    }

    // MARK: - HLS segment download

    private func startHLSDownload(id: String, url: URL) {
        let headers = PlayerView.headersForURL(url)

        let task = Task {
            do {
                let m3u8 = try await self.fetchString(url, headers: headers)
                let base = url.deletingLastPathComponent()

                var segments: [URL]

                if m3u8.contains("#EXT-X-STREAM-INF") {
                    guard let variant = self.bestVariantURL(m3u8, base: base, origin: url) else {
                        throw DLError.noVariant
                    }
                    let variantHeaders = PlayerView.headersForURL(variant)
                    let varM3u8 = try await self.fetchString(variant, headers: variantHeaders)
                    segments = self.segmentURLs(varM3u8, base: variant.deletingLastPathComponent())
                } else {
                    segments = self.segmentURLs(m3u8, base: base)
                }

                guard !segments.isEmpty else { throw DLError.noSegments }

                let tsName = "\(id).ts"
                let tsPath = self.downloadsDir.appendingPathComponent(tsName)
                FileManager.default.createFile(atPath: tsPath.path, contents: nil)
                let handle = try FileHandle(forWritingTo: tsPath)
                var totalBytes: Int64 = 0

                for (i, seg) in segments.enumerated() {
                    try Task.checkCancellation()

                    let segHeaders = PlayerView.headersForURL(seg)
                    let data = try await self.fetchData(seg, headers: segHeaders)
                    handle.seekToEndOfFile()
                    handle.write(data)
                    totalBytes += Int64(data.count)

                    let progress = Double(i + 1) / Double(segments.count)
                    await MainActor.run {
                        if let idx = self.activeDownloads.firstIndex(where: { $0.id == id }) {
                            self.activeDownloads[idx].progress = progress
                            self.activeDownloads[idx].downloadedBytes = totalBytes
                        }
                    }
                }
                handle.closeFile()

                let mp4Name = "\(id).mp4"
                let mp4Path = self.downloadsDir.appendingPathComponent(mp4Name)
                let converted = await self.tsToMP4(src: tsPath, dst: mp4Path)

                let finalName: String
                if converted {
                    try? FileManager.default.removeItem(at: tsPath)
                    finalName = mp4Name
                } else {
                    finalName = tsName
                }

                await MainActor.run { self.finishDownload(id: id, localPath: finalName) }

            } catch is CancellationError {
                let ts = self.downloadsDir.appendingPathComponent("\(id).ts")
                let mp4 = self.downloadsDir.appendingPathComponent("\(id).mp4")
                try? FileManager.default.removeItem(at: ts)
                try? FileManager.default.removeItem(at: mp4)
            } catch {
                await MainActor.run { self.handleError(id: id) }
            }

            await MainActor.run { self.hlsTasks.removeValue(forKey: id) }
        }

        hlsTasks[id] = task
    }

    // MARK: - M3U8 parsing

    private func bestVariantURL(_ playlist: String, base: URL, origin: URL) -> URL? {
        let lines = playlist.components(separatedBy: "\n")
        var bestBW = 0
        var bestStr: String?

        for (i, line) in lines.enumerated() {
            guard line.hasPrefix("#EXT-X-STREAM-INF") else { continue }
            if let r = line.range(of: "BANDWIDTH=") {
                let after = String(line[r.upperBound...])
                let bw = Int(after.components(separatedBy: CharacterSet(charactersIn: ",\n\r "))[0]) ?? 0
                if bw > bestBW {
                    bestBW = bw
                    for j in (i+1)..<lines.count {
                        let n = lines[j].trimmingCharacters(in: .whitespacesAndNewlines)
                        if !n.isEmpty && !n.hasPrefix("#") { bestStr = n; break }
                    }
                }
            }
        }

        guard let s = bestStr?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if s.hasPrefix("http") { return URL(string: s) }
        return URL(string: s, relativeTo: origin)?.absoluteURL ?? base.appendingPathComponent(s)
    }

    private func segmentURLs(_ playlist: String, base: URL) -> [URL] {
        var urls: [URL] = []
        for line in playlist.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty || t.hasPrefix("#") { continue }
            if t.hasPrefix("http"), let u = URL(string: t) { urls.append(u) }
            else { urls.append(base.appendingPathComponent(t)) }
        }
        return urls
    }

    // MARK: - Network helpers

    private func fetchString(_ url: URL, headers: [String: String]) async throws -> String {
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let str = String(data: data, encoding: .utf8) else { throw DLError.badData }
        return str
    }

    private func fetchData(_ url: URL, headers: [String: String]) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 120
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, _) = try await URLSession.shared.data(for: req)
        return data
    }

    // MARK: - TS → MP4 conversion

    private func tsToMP4(src: URL, dst: URL) async -> Bool {
        let asset = AVURLAsset(url: src)

        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            asset.loadValuesAsynchronously(forKeys: ["playable", "tracks"]) { c.resume() }
        }

        guard asset.statusOfValue(forKey: "playable", error: nil) == .loaded else { return false }

        let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        let preset: String
        if presets.contains(AVAssetExportPresetPassthrough) { preset = AVAssetExportPresetPassthrough }
        else if presets.contains(AVAssetExportPresetHighestQuality) { preset = AVAssetExportPresetHighestQuality }
        else { return false }

        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { return false }
        try? FileManager.default.removeItem(at: dst)
        session.outputURL = dst
        session.outputFileType = .mp4

        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { c.resume() }
        }

        return session.status == .completed
    }

    // MARK: - Completion

    private func finishDownload(id: String, localPath: String) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == id }) else { return }
        let dl = activeDownloads[idx]

        let fullURL: URL
        if localPath.hasPrefix("/") { fullURL = URL(fileURLWithPath: localPath) }
        else { fullURL = downloadsDir.appendingPathComponent(localPath) }

        let size = (try? FileManager.default.attributesOfItem(atPath: fullURL.path)[.size] as? Int64) ?? 0

        let media = DownloadedMedia(id: id, title: dl.title, type: dl.type, localPath: localPath, downloadDate: Date(), fileSize: size)
        activeDownloads.remove(at: idx)
        speedTrackers.removeValue(forKey: id)
        completedMedia.insert(media, at: 0)
        lastCompletedId = id
        saveCompleted()
    }

    // MARK: - Cancel / Delete

    func cancelDownload(id: String) {
        hlsTasks[id]?.cancel()
        hlsTasks.removeValue(forKey: id)

        downloadSession.getAllTasks { tasks in
            for t in tasks where t.taskDescription == id { t.cancel() }
        }

        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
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

    // MARK: - Error

    private func handleError(id: String) {
        let title = activeDownloads.first(where: { $0.id == id })?.title ?? ""
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        lastError = title.isEmpty ? "Echec du telechargement" : "Echec : \(title)"
    }

    // MARK: - Persistence

    private func saveCompleted() {
        if let data = try? JSONEncoder().encode(completedMedia) {
            UserDefaults.standard.set(data, forKey: "completedMedia")
        }
    }

    private func loadCompleted() {
        if let data = UserDefaults.standard.data(forKey: "completedMedia"),
           let m = try? JSONDecoder().decode([DownloadedMedia].self, from: data) {
            completedMedia = m
        }
    }

    private func cleanOldFolders() {
        guard let items = try? FileManager.default.contentsOfDirectory(at: downloadsDir, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for item in items {
            if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }

    private enum DLError: Error { case noVariant, noSegments, badData }
}

// MARK: - URLSessionDownloadDelegate (MP4 direct)
extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        downloadTasks.removeValue(forKey: downloadTask.taskIdentifier)

        let name = "\(id).mp4"
        let dest = downloadsDir.appendingPathComponent(name)
        try? FileManager.default.moveItem(at: location, to: dest)
        finishDownload(id: id, localPath: name)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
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
        guard let id = task.taskDescription else { return }
        downloadTasks.removeValue(forKey: task.taskIdentifier)
        if let e = error as NSError?, e.code != NSURLErrorCancelled {
            handleError(id: id)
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

    var speedText: String {
        if speed <= 0 { return "" }
        if speed > 1_000_000 { return String(format: "%.1f MB/s", speed / 1_000_000) }
        if speed > 1000 { return String(format: "%.0f KB/s", speed / 1000) }
        return ""
    }

    var sizeText: String {
        if totalBytes <= 0 && downloadedBytes <= 0 { return "\(Int(progress * 100))%" }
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
        guard samples.count >= 2, let first = samples.first, let last = samples.last else { return 0 }
        let interval = last.date.timeIntervalSince(first.date)
        guard interval > 0 else { return 0 }
        return Double(samples.reduce(Int64(0)) { $0 + $1.bytes }) / interval
    }
}

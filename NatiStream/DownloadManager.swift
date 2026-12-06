import Foundation
import AVFoundation
import UIKit
import UserNotifications
import ActivityKit

class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [ActiveDownload] = []
    @Published var completedMedia: [DownloadedMedia] = []
    @Published var lastCompletedId: String?
    @Published var lastError: String?

    var bgCompletionHandler: (() -> Void)?

    private static let bgId = "com.natistream.bgdl"
    private var bgSession: URLSession!
    private var hlsState: [String: HLSState] = [:]
    private var speedTrackers: [String: SpeedTracker] = [:]
    private var lastNotifiedPct: [String: Int] = [:]

    struct HLSState: Codable {
        let downloadId: String
        let title: String
        let typeName: String
        let segmentURLs: [String]
        var completedCount: Int
        var totalDownloaded: Int64
        let segDir: String
    }

    struct DirectInfo: Codable {
        let title: String
        let typeName: String
    }

    private var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("NatiStreamDownloads")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: Self.bgId)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15"
        ]
        bgSession = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        loadCompleted()
        loadHLSState()
        restoreActiveDownloads()
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    // MARK: - Restore on app launch

    private func restoreActiveDownloads() {
        bgSession.getAllTasks { [weak self] tasks in
            guard let self = self else { return }

            var activeIds = Set<String>()
            for task in tasks where task.state == .running || task.state == .suspended {
                guard let desc = task.taskDescription else { continue }
                if desc.hasPrefix("direct:") {
                    activeIds.insert(String(desc.dropFirst("direct:".count)))
                } else if desc.hasPrefix("seg:") {
                    let parts = desc.components(separatedBy: ":")
                    if parts.count >= 2 { activeIds.insert(parts[1]) }
                }
            }

            for id in activeIds {
                guard !self.activeDownloads.contains(where: { $0.id == id }) else { continue }
                if let state = self.hlsState[id] {
                    let type = ContentType(rawValue: state.typeName) ?? .film
                    let progress = Double(state.completedCount) / Double(max(1, state.segmentURLs.count))
                    let dl = ActiveDownload(id: id, title: state.title, type: type,
                                            url: URL(string: "about:blank")!,
                                            progress: progress, speed: 0, totalBytes: 0,
                                            downloadedBytes: state.totalDownloaded)
                    self.activeDownloads.append(dl)
                } else if let info = self.loadDirectInfo(id: id) {
                    let type = ContentType(rawValue: info.typeName) ?? .film
                    let dl = ActiveDownload(id: id, title: info.title, type: type,
                                            url: URL(string: "about:blank")!,
                                            progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
                    self.activeDownloads.append(dl)
                }
            }

            for (id, state) in self.hlsState {
                if state.completedCount >= state.segmentURLs.count {
                    self.concatenateAndConvert(downloadId: id)
                }
            }
        }
    }

    // MARK: - Start download

    func startDownload(url: URL, title: String, type: ContentType) {
        guard !activeDownloads.contains(where: { $0.url == url }) else { return }

        let id = UUID().uuidString
        let dl = ActiveDownload(id: id, title: title, type: type, url: url,
                                progress: 0, speed: 0, totalBytes: 0, downloadedBytes: 0)
        activeDownloads.append(dl)
        speedTrackers[id] = SpeedTracker()

        postNotification(id: id, title: "Telechargement en cours", body: title, sound: false)
        if #available(iOS 16.2, *) { startLiveActivity(id: id, title: title) }

        if isHLS(url) {
            startHLSDownload(id: id, url: url, title: title, type: type)
        } else {
            startDirectDownload(id: id, url: url, title: title, type: type)
        }
    }

    private func isHLS(_ url: URL) -> Bool {
        let p = url.path.lowercased()
        let q = (url.query ?? "").lowercased()
        return p.hasSuffix(".m3u8") || p.contains(".m3u8") || q.contains("m3u8")
    }

    // MARK: - Direct MP4 download

    private func startDirectDownload(id: String, url: URL, title: String, type: ContentType) {
        var req = URLRequest(url: url)
        let headers = PlayerView.headersForURL(url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let task = bgSession.downloadTask(with: req)
        task.taskDescription = "direct:\(id)"
        saveDirectInfo(id: id, title: title, typeName: type.rawValue)
        task.resume()
    }

    // MARK: - HLS segment download

    private func startHLSDownload(id: String, url: URL, title: String, type: ContentType) {
        Task {
            do {
                let headers = PlayerView.headersForURL(url)
                let m3u8 = try await fetchString(url, headers: headers)
                let base = url.deletingLastPathComponent()

                var segments: [URL]
                if m3u8.contains("#EXT-X-STREAM-INF") {
                    guard let variant = bestVariantURL(m3u8, base: base, origin: url) else {
                        await MainActor.run { handleError(id: id) }
                        return
                    }
                    let varHeaders = PlayerView.headersForURL(variant)
                    let varM3u8 = try await fetchString(variant, headers: varHeaders)
                    segments = segmentURLs(varM3u8, base: variant.deletingLastPathComponent())
                } else {
                    segments = segmentURLs(m3u8, base: base)
                }

                guard !segments.isEmpty else {
                    await MainActor.run { handleError(id: id) }
                    return
                }

                let segDir = "segs_\(id)"
                let segDirURL = self.downloadsDir.appendingPathComponent(segDir)
                try FileManager.default.createDirectory(at: segDirURL, withIntermediateDirectories: true)

                let state = HLSState(
                    downloadId: id, title: title, typeName: type.rawValue,
                    segmentURLs: segments.map { $0.absoluteString },
                    completedCount: 0, totalDownloaded: 0, segDir: segDir
                )

                await MainActor.run {
                    self.hlsState[id] = state
                    self.saveHLSState()
                    self.startNextSegment(downloadId: id)
                }
            } catch {
                await MainActor.run { self.handleError(id: id) }
            }
        }
    }

    private func startNextSegment(downloadId: String) {
        guard let state = hlsState[downloadId] else { return }
        let idx = state.completedCount
        guard idx < state.segmentURLs.count else {
            concatenateAndConvert(downloadId: downloadId)
            return
        }

        guard let url = URL(string: state.segmentURLs[idx]) else {
            handleError(id: downloadId)
            return
        }

        var req = URLRequest(url: url)
        let headers = PlayerView.headersForURL(url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let task = bgSession.downloadTask(with: req)
        task.taskDescription = "seg:\(downloadId):\(idx)"
        task.resume()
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

    // MARK: - Network helper (m3u8 parsing only)

    private func fetchString(_ url: URL, headers: [String: String]) async throws -> String {
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let str = String(data: data, encoding: .utf8) else { throw DLError.badData }
        return str
    }

    // MARK: - Concatenate + convert

    private func concatenateAndConvert(downloadId: String) {
        guard let state = hlsState[downloadId] else { return }

        var bgTaskId: UIBackgroundTaskIdentifier = .invalid
        bgTaskId = UIApplication.shared.beginBackgroundTask {
            UIApplication.shared.endBackgroundTask(bgTaskId)
        }

        Task {
            let segDirURL = self.downloadsDir.appendingPathComponent(state.segDir)
            let tsPath = self.downloadsDir.appendingPathComponent("\(downloadId).ts")
            let mp4Path = self.downloadsDir.appendingPathComponent("\(downloadId).mp4")

            FileManager.default.createFile(atPath: tsPath.path, contents: nil)
            guard let handle = try? FileHandle(forWritingTo: tsPath) else {
                await MainActor.run {
                    self.handleError(id: downloadId)
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                }
                return
            }

            for i in 0..<state.segmentURLs.count {
                let segFile = segDirURL.appendingPathComponent(String(format: "%05d.ts", i))
                if let data = try? Data(contentsOf: segFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                }
            }
            handle.closeFile()

            try? FileManager.default.removeItem(at: segDirURL)

            if #available(iOS 16.2, *) { await MainActor.run { self.updateLiveActivity(id: downloadId, progress: 1.0, status: "converting") } }
            let converted = await self.tsToMP4(src: tsPath, dst: mp4Path)
            let finalName: String
            if converted {
                try? FileManager.default.removeItem(at: tsPath)
                finalName = "\(downloadId).mp4"
            } else {
                finalName = "\(downloadId).ts"
            }

            await MainActor.run {
                self.hlsState.removeValue(forKey: downloadId)
                self.saveHLSState()
                self.finishDownload(id: downloadId, localPath: finalName)
                UIApplication.shared.endBackgroundTask(bgTaskId)
            }
        }
    }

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
        let fullURL: URL
        if localPath.hasPrefix("/") { fullURL = URL(fileURLWithPath: localPath) }
        else { fullURL = downloadsDir.appendingPathComponent(localPath) }
        let size = (try? FileManager.default.attributesOfItem(atPath: fullURL.path)[.size] as? Int64) ?? 0

        removeNotification(id: id)
        lastNotifiedPct.removeValue(forKey: id)

        if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
            let dl = activeDownloads[idx]
            let media = DownloadedMedia(id: id, title: dl.title, type: dl.type,
                                        localPath: localPath, downloadDate: Date(), fileSize: size)
            activeDownloads.remove(at: idx)
            speedTrackers.removeValue(forKey: id)
            completedMedia.insert(media, at: 0)
            lastCompletedId = id
            saveCompleted()
        } else if let state = hlsState[id] {
            let type = ContentType(rawValue: state.typeName) ?? .film
            let media = DownloadedMedia(id: id, title: state.title, type: type,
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

        let doneTitle = completedMedia.first(where: { $0.id == id })?.title ?? ""
        if !doneTitle.isEmpty {
            postNotification(id: "done-\(id)", title: "Telechargement termine !", body: "\(doneTitle) est pret", sound: true)
        }
        if #available(iOS 16.2, *) { endLiveActivity(id: id, status: "done") }
        clearDirectInfo(id: id)
    }

    // MARK: - Cancel / Delete

    func cancelDownload(id: String) {
        bgSession.getAllTasks { tasks in
            for t in tasks {
                guard let desc = t.taskDescription else { continue }
                if desc == "direct:\(id)" || desc.hasPrefix("seg:\(id):") {
                    t.cancel()
                }
            }
        }

        if let state = hlsState[id] {
            let segDir = downloadsDir.appendingPathComponent(state.segDir)
            try? FileManager.default.removeItem(at: segDir)
            hlsState.removeValue(forKey: id)
            saveHLSState()
        }

        try? FileManager.default.removeItem(at: downloadsDir.appendingPathComponent("\(id).ts"))
        try? FileManager.default.removeItem(at: downloadsDir.appendingPathComponent("\(id).mp4"))

        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)
        clearDirectInfo(id: id)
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
        let title = activeDownloads.first(where: { $0.id == id })?.title ?? hlsState[id]?.title ?? ""
        removeNotification(id: id)
        lastNotifiedPct.removeValue(forKey: id)
        if #available(iOS 16.2, *) { endLiveActivity(id: id, status: "error") }
        if !title.isEmpty {
            postNotification(id: "err-\(id)", title: "Echec du telechargement", body: title, sound: true)
        }
        activeDownloads.removeAll { $0.id == id }
        speedTrackers.removeValue(forKey: id)

        if let state = hlsState[id] {
            let segDir = downloadsDir.appendingPathComponent(state.segDir)
            try? FileManager.default.removeItem(at: segDir)
            hlsState.removeValue(forKey: id)
            saveHLSState()
        }
        clearDirectInfo(id: id)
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

    private func saveHLSState() {
        if let data = try? JSONEncoder().encode(hlsState) {
            UserDefaults.standard.set(data, forKey: "hlsDownloadState")
        }
    }

    private func loadHLSState() {
        if let data = UserDefaults.standard.data(forKey: "hlsDownloadState"),
           let s = try? JSONDecoder().decode([String: HLSState].self, from: data) {
            hlsState = s
        }
    }

    private func saveDirectInfo(id: String, title: String, typeName: String) {
        var all = loadAllDirectInfo()
        all[id] = DirectInfo(title: title, typeName: typeName)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: "directDownloadInfo")
        }
    }

    private func loadDirectInfo(id: String) -> DirectInfo? {
        loadAllDirectInfo()[id]
    }

    private func loadAllDirectInfo() -> [String: DirectInfo] {
        guard let data = UserDefaults.standard.data(forKey: "directDownloadInfo"),
              let all = try? JSONDecoder().decode([String: DirectInfo].self, from: data) else { return [:] }
        return all
    }

    private func clearDirectInfo(id: String) {
        var all = loadAllDirectInfo()
        all.removeValue(forKey: id)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: "directDownloadInfo")
        }
    }

    private enum DLError: Error { case badData }
}

// MARK: - URLSessionDownloadDelegate
extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let desc = downloadTask.taskDescription else { return }

        if desc.hasPrefix("direct:") {
            let id = String(desc.dropFirst("direct:".count))
            let name = "\(id).mp4"
            let dest = downloadsDir.appendingPathComponent(name)
            try? FileManager.default.moveItem(at: location, to: dest)
            finishDownload(id: id, localPath: name)

        } else if desc.hasPrefix("seg:") {
            let parts = desc.components(separatedBy: ":")
            guard parts.count == 3, let index = Int(parts[2]) else { return }
            let downloadId = parts[1]
            guard var state = hlsState[downloadId] else { return }

            let segDir = downloadsDir.appendingPathComponent(state.segDir)
            try? FileManager.default.createDirectory(at: segDir, withIntermediateDirectories: true)
            let segFile = segDir.appendingPathComponent(String(format: "%05d.ts", index))
            try? FileManager.default.moveItem(at: location, to: segFile)

            let size = (try? FileManager.default.attributesOfItem(atPath: segFile.path)[.size] as? Int64) ?? 0
            state.completedCount = index + 1
            state.totalDownloaded += size
            hlsState[downloadId] = state
            saveHLSState()

            let progress = Double(index + 1) / Double(max(1, state.segmentURLs.count))
            if let idx = activeDownloads.firstIndex(where: { $0.id == downloadId }) {
                activeDownloads[idx].progress = progress
                activeDownloads[idx].downloadedBytes = state.totalDownloaded
            }
            notifyProgress(id: downloadId, title: state.title, progress: progress)

            if index + 1 >= state.segmentURLs.count {
                concatenateAndConvert(downloadId: downloadId)
            } else {
                startNextSegment(downloadId: downloadId)
            }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let desc = downloadTask.taskDescription else { return }

        if desc.hasPrefix("direct:") {
            let id = String(desc.dropFirst("direct:".count))
            speedTrackers[id]?.addSample(bytes: bytesWritten)
            let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
            if let idx = activeDownloads.firstIndex(where: { $0.id == id }) {
                activeDownloads[idx].progress = progress
                activeDownloads[idx].speed = speedTrackers[id]?.currentSpeed ?? 0
                activeDownloads[idx].totalBytes = totalBytesExpectedToWrite
                activeDownloads[idx].downloadedBytes = totalBytesWritten
                let title = activeDownloads[idx].title
                notifyProgress(id: id, title: title, progress: progress)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let desc = task.taskDescription, let error = error as NSError? else { return }
        guard error.code != NSURLErrorCancelled else { return }

        if desc.hasPrefix("direct:") {
            let id = String(desc.dropFirst("direct:".count))
            handleError(id: id)
        } else if desc.hasPrefix("seg:") {
            let parts = desc.components(separatedBy: ":")
            if parts.count >= 2 { handleError(id: parts[1]) }
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            self?.bgCompletionHandler?()
            self?.bgCompletionHandler = nil
        }
    }
}

// MARK: - Notifications & Live Activity
extension DownloadManager: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func postNotification(id: String, title: String, body: String, sound: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        let request = UNNotificationRequest(identifier: "dl-\(id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func removeNotification(id: String) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["dl-\(id)"])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["dl-\(id)"])
    }

    func notifyProgress(id: String, title: String, progress: Double) {
        let pct = Int(progress * 100)
        let last = lastNotifiedPct[id] ?? -1
        if pct / 10 > last / 10 {
            lastNotifiedPct[id] = pct
            postNotification(id: id, title: "Telechargement — \(pct)%", body: title, sound: false)
        }
        if #available(iOS 16.2, *) { updateLiveActivity(id: id, progress: progress, status: "downloading") }
    }

    // MARK: Live Activity

    @available(iOS 16.2, *)
    func startLiveActivity(id: String, title: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attrs = DownloadActivityAttributes(title: title, downloadId: id)
        let state = DownloadActivityAttributes.ContentState(progress: 0, status: "downloading")
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(7200))
        _ = try? Activity.request(attributes: attrs, content: content)
    }

    @available(iOS 16.2, *)
    func updateLiveActivity(id: String, progress: Double, status: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = DownloadActivityAttributes.ContentState(progress: progress, status: status)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(7200))
        Task {
            for activity in Activity<DownloadActivityAttributes>.activities where activity.attributes.downloadId == id {
                await activity.update(content)
                break
            }
        }
    }

    @available(iOS 16.2, *)
    func endLiveActivity(id: String, status: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let progress: Double = status == "done" ? 1.0 : 0
        let state = DownloadActivityAttributes.ContentState(progress: progress, status: status)
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            for activity in Activity<DownloadActivityAttributes>.activities where activity.attributes.downloadId == id {
                await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(5)))
                break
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

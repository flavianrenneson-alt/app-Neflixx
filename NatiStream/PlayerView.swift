import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    let videoURL: URL
    let title: String
    var media: MetaMedia?
    var sourceURL: String?
    var season: Int?
    var episode: Int?
    var hasNextEpisode: Bool = false
    var onNextEpisode: (() -> Void)?
    var onTryNextSource: (() -> Void)?
    let onDismiss: () -> Void
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var player: AVPlayer?
    @State private var timeObserver: Any?
    @State private var statusObserver: NSKeyValueObservation?
    @State private var errorMessage: String?
    @State private var isLoading = true
    @State private var showNextEpisode = false
    @State private var secondsRemaining: Int = 0
    @State private var autoNextTimer: Timer?
    @State private var loadingTimeoutTask: Task<Void, Never>?
    @State private var autoFallbackTask: Task<Void, Never>?
    @State private var autoFallbackCountdown: Int = 0
    @State private var isTornDown = false
    @AppStorage("auto_next_delay") private var autoNextDelay = 30
    @State private var retriedOnce = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player, errorMessage == nil {
                VideoPlayerWrapper(player: player, onDismiss: { dismissPlayer() }, hasNextEpisode: hasNextEpisode, onNextEpisode: hasNextEpisode ? { goToNextEpisode() } : nil)
                    .ignoresSafeArea()
            }

            if isLoading && errorMessage == nil {
                VStack(spacing: 12) {
                    ProgressView().tint(.white).scaleEffect(1.5)
                    Text("Chargement de la source...")
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.5))
                    Text(videoURL.host ?? "")
                        .font(.system(size: 11))
                        .foregroundColor(Color(white: 0.25))
                }
            }

            if let error = errorMessage {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 40))
                        .foregroundColor(Color(red: 0.3, green: 0.6, blue: 1.0))
                    Text("Lecture impossible")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.5))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)

                    Button { retryCurrentSource() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 13))
                            Text("Reessayer")
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 30)
                        .padding(.vertical, 10)
                        .background(Color.white)
                        .clipShape(Capsule())
                    }

                    if onTryNextSource != nil {
                        Button { tryNextSource() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "forward.fill").font(.system(size: 12))
                                Text(autoFallbackCountdown > 0
                                     ? "Source suivante (\(autoFallbackCountdown)s)"
                                     : "Source suivante")
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 8)
                            .background(Color(white: 0.15))
                            .clipShape(Capsule())
                        }
                    }

                    Button { dismissPlayer() } label: {
                        Text("Retour")
                            .font(.system(size: 14))
                            .foregroundColor(Color(white: 0.4))
                            .padding(.top, 4)
                    }
                }
            }

            if showNextEpisode && hasNextEpisode {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button { goToNextEpisode() } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "forward.fill").font(.system(size: 14))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Episode suivant")
                                        .font(.system(size: 14, weight: .bold))
                                    if secondsRemaining > 0 {
                                        Text("dans \(secondsRemaining)s")
                                            .font(.system(size: 11))
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                }
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(Color(white: 0.15).opacity(0.95))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .padding(.trailing, 20)
                        .padding(.bottom, 100)
                    }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onAppear { setupPlayer() }
        .onDisappear { teardownPlayer() }
        .statusBarHidden(true)
    }

    private func setupPlayer() {
        isTornDown = false

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? audioSession.setActive(true)

        let headers = Self.headersForURL(videoURL)
        let asset = AVURLAsset(url: videoURL, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        item.preferredMaximumResolution = CGSize(width: 3840, height: 2160)
        item.preferredForwardBufferDuration = 30

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.allowsExternalPlayback = true
        avPlayer.preventsDisplaySleepDuringVideoPlayback = true
        avPlayer.automaticallyWaitsToMinimizeStalling = true
        if #available(iOS 16.0, *) { avPlayer.defaultRate = 1.0 }

        statusObserver = item.observe(\.status, options: [.new]) { playerItem, _ in
            DispatchQueue.main.async {
                switch playerItem.status {
                case .readyToPlay:
                    self.isLoading = false
                    self.loadingTimeoutTask?.cancel()
                case .failed:
                    let code = (playerItem.error as NSError?)?.code ?? 0
                    if !self.retriedOnce && (code == -12646 || code == -12938 || code == -12937) {
                        self.retriedOnce = true
                        self.teardownPlayer()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            self.isLoading = true
                            self.setupPlayer()
                        }
                        return
                    }
                    let desc = playerItem.error?.localizedDescription ?? "Source indisponible"
                    self.errorMessage = desc
                    self.isLoading = false
                    self.loadingTimeoutTask?.cancel()
                    self.scheduleAutoFallback()
                default: break
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item, queue: .main
        ) { _ in
            if self.hasNextEpisode {
                self.goToNextEpisode()
            } else {
                self.dismissPlayer()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item, queue: .main
        ) { notif in
            let code = ((notif.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError)?.code) ?? 0
            if !self.retriedOnce && (code == -12646 || code == -12938 || code == -12937) {
                self.retriedOnce = true
                let currentTime = self.player?.currentTime()
                self.teardownPlayer()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.isLoading = true
                    self.setupPlayer()
                    if let t = currentTime, t.isValid && t.seconds > 1 {
                        self.player?.seek(to: t)
                    }
                }
                return
            }
            if self.errorMessage == nil {
                self.errorMessage = "La lecture a echoue en cours de visionnage"
                self.scheduleAutoFallback()
            }
        }

        if let media = media, let wp = ContinueWatchingManager.shared.getProgress(tmdbId: media.tmdbId) {
            if season == wp.season && episode == wp.episode && wp.currentTime > 5 {
                avPlayer.seek(to: CMTime(seconds: wp.currentTime, preferredTimescale: 600))
            }
        }

        let interval = CMTime(seconds: 2, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            guard let media = self.media,
                  let sourceURL = self.sourceURL,
                  let duration = avPlayer.currentItem?.duration,
                  duration.isNumeric else { return }
            let currentSec = time.seconds
            let durationSec = duration.seconds
            guard durationSec > 0 else { return }

            ContinueWatchingManager.shared.saveProgress(
                media: media,
                currentTime: currentSec,
                duration: durationSec,
                sourceURL: sourceURL,
                season: self.season,
                episode: self.episode
            )

            let remaining = durationSec - currentSec
            if self.hasNextEpisode && remaining <= Double(self.autoNextDelay) && remaining > 0 {
                self.secondsRemaining = Int(remaining)
                if !self.showNextEpisode {
                    withAnimation(.easeInOut(duration: 0.3)) { self.showNextEpisode = true }
                }
            }
        }

        loadingTimeoutTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard !Task.isCancelled else { return }
            if isLoading && errorMessage == nil {
                errorMessage = "La source ne repond pas"
                isLoading = false
                scheduleAutoFallback()
            }
        }

        self.player = avPlayer
        avPlayer.play()

        if let media = media {
            WatchHistoryManager.shared.addEntry(media: media, season: season, episode: episode)
        }
    }

    private func retryCurrentSource() {
        autoFallbackTask?.cancel()
        autoFallbackCountdown = 0
        teardownPlayer()
        errorMessage = nil
        isLoading = true
        showNextEpisode = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.setupPlayer()
        }
    }

    private func tryNextSource() {
        autoFallbackTask?.cancel()
        autoFallbackCountdown = 0
        saveProgressNow()
        teardownPlayer()
        onTryNextSource?()
    }

    private func scheduleAutoFallback() {
        guard onTryNextSource != nil else { return }
        autoFallbackCountdown = 5
        autoFallbackTask = Task { @MainActor in
            for i in stride(from: 5, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                autoFallbackCountdown = i
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            guard !Task.isCancelled else { return }
            autoFallbackCountdown = 0
            tryNextSource()
        }
    }

    private func goToNextEpisode() {
        saveProgressNow()
        teardownPlayer()
        onNextEpisode?()
    }

    static let noRefererHosts = ["mugiwara", "hscow"]

    static func headersForURL(_ url: URL) -> [String: String] {
        let host = url.host?.lowercased() ?? ""

        if noRefererHosts.contains(where: { host.contains($0) }) {
            return [
                "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15"
            ]
        }

        let referer: String
        if host.contains("uqload") {
            referer = "https://uqload.vc/"
        } else if host.contains("mixdrop") {
            referer = "https://mixdrop.ag/"
        } else if host.contains("vidoza") || host.contains("vidzy") {
            referer = "https://vidoza.net/"
        } else if host.contains("doodstream") || host.contains("dood") {
            referer = "https://doodstream.com/"
        } else if host.contains("streamtape") {
            referer = "https://streamtape.com/"
        } else if host.contains("voe") {
            referer = "https://voe.sx/"
        } else if host.contains("filemoon") {
            referer = "https://filemoon.sx/"
        } else if host.contains("vidmoly") {
            referer = "https://vidmoly.to/"
        } else if host.contains("upstream") {
            referer = "https://upstream.to/"
        } else if host.contains("streamsb") || host.contains("sbplay") || host.contains("cloudemb") || host.contains("tubesb") {
            referer = "https://streamsb.net/"
        } else if host.contains("supervideo") {
            referer = "https://supervideo.tv/"
        } else if host.contains("finepulfe") {
            referer = "https://finepulfe.xyz/"
        } else if host.contains("vmget") || host.contains("vgetx") {
            referer = "https://metaflix.fr/"
        } else if host.contains("goliath") {
            referer = "https://metaflix.fr/"
        } else if !host.isEmpty {
            let parts = host.split(separator: ".")
            if parts.count >= 2 {
                let domain = parts.suffix(2).joined(separator: ".")
                referer = "https://\(domain)/"
            } else {
                referer = "https://\(host)/"
            }
        } else {
            referer = "https://metaflix.fr/"
        }

        let origin = String(referer.dropLast())
        return [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": referer,
            "Origin": origin
        ]
    }

    private func dismissPlayer() {
        saveProgressNow()
        onDismiss()
    }

    private func saveProgressNow() {
        guard let media = media,
              let sourceURL = sourceURL,
              let player = player,
              let duration = player.currentItem?.duration,
              duration.isNumeric else { return }
        ContinueWatchingManager.shared.saveProgress(
            media: media,
            currentTime: player.currentTime().seconds,
            duration: duration.seconds,
            sourceURL: sourceURL,
            season: season,
            episode: episode
        )
    }

    private func teardownPlayer() {
        guard !isTornDown else { return }
        isTornDown = true
        loadingTimeoutTask?.cancel()
        loadingTimeoutTask = nil
        autoFallbackTask?.cancel()
        autoFallbackTask = nil
        autoNextTimer?.invalidate()
        autoNextTimer = nil
        statusObserver?.invalidate()
        statusObserver = nil
        if let item = player?.currentItem {
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: item)
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemFailedToPlayToEndTime, object: item)
        }
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }
}

struct VideoPlayerWrapper: UIViewControllerRepresentable {
    let player: AVPlayer
    let onDismiss: () -> Void
    var hasNextEpisode: Bool = false
    var onNextEpisode: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(onDismiss: onDismiss, onNextEpisode: onNextEpisode)
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.allowsPictureInPicturePlayback = true
        vc.showsPlaybackControls = true
        vc.videoGravity = .resizeAspect
        vc.delegate = context.coordinator

        if #available(iOS 16.0, *) {
            vc.speeds = [
                AVPlaybackSpeed(rate: 0.5, localizedName: "0.5x"),
                AVPlaybackSpeed(rate: 0.75, localizedName: "0.75x"),
                AVPlaybackSpeed(rate: 1.0, localizedName: "Normal"),
                AVPlaybackSpeed(rate: 1.25, localizedName: "1.25x"),
                AVPlaybackSpeed(rate: 1.5, localizedName: "1.5x"),
                AVPlaybackSpeed(rate: 2.0, localizedName: "2x"),
            ]
        }

        if hasNextEpisode {
            let btn = UIButton(type: .system)
            let config = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
            btn.setImage(UIImage(systemName: "forward.end.fill", withConfiguration: config), for: .normal)
            btn.setTitle(" Ep. suivant", for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            btn.tintColor = .white
            btn.backgroundColor = UIColor(white: 0.15, alpha: 0.9)
            btn.layer.cornerRadius = 8
            btn.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
            btn.addTarget(context.coordinator, action: #selector(Coordinator.nextEpisodeTapped), for: .touchUpInside)
            btn.translatesAutoresizingMaskIntoConstraints = false

            vc.contentOverlayView?.addSubview(btn)
            if let overlay = vc.contentOverlayView {
                NSLayoutConstraint.activate([
                    btn.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -20),
                    btn.bottomAnchor.constraint(equalTo: overlay.safeAreaLayoutGuide.bottomAnchor, constant: -60)
                ])
            }
            context.coordinator.nextEpisodeButton = btn
        }

        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        context.coordinator.nextEpisodeButton?.isHidden = !hasNextEpisode
    }

    class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        let onDismiss: () -> Void
        var onNextEpisode: (() -> Void)?
        var nextEpisodeButton: UIButton?

        init(onDismiss: @escaping () -> Void, onNextEpisode: (() -> Void)?) {
            self.onDismiss = onDismiss
            self.onNextEpisode = onNextEpisode
        }

        @objc func nextEpisodeTapped() {
            onNextEpisode?()
        }

        func playerViewController(_ playerViewController: AVPlayerViewController, willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator) {
            onDismiss()
        }
    }
}

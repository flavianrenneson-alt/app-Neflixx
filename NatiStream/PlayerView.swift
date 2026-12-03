import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    let videoURL: URL
    let title: String
    var media: NatiMedia?
    var sourceURL: String?
    let onDismiss: () -> Void
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var player: AVPlayer?
    @State private var timeObserver: Any?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player {
                VideoPlayerWrapper(player: player)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.5)
                    Text("Chargement...")
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.5))
                }
            }

            VStack {
                HStack {
                    Button(action: dismissPlayer) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                    Spacer()
                    Button {
                        downloadManager.startDownload(url: videoURL, title: title, type: .film)
                    } label: {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
            }
        }
        .onAppear { setupPlayer() }
        .onDisappear { teardownPlayer() }
        .statusBarHidden(true)
    }

    private func setupPlayer() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? session.setActive(true)

        let headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        let asset = AVURLAsset(url: videoURL, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        item.preferredMaximumResolution = CGSize(width: 1920, height: 1080)
        item.preferredForwardBufferDuration = 30

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.allowsExternalPlayback = true
        avPlayer.preventsDisplaySleepDuringVideoPlayback = true
        avPlayer.automaticallyWaitsToMinimizeStalling = true

        if #available(iOS 16.0, *) {
            avPlayer.defaultRate = 1.0
        }

        if let media = media, let wp = ContinueWatchingManager.shared.getProgress(tmdbId: media.tmdbId) {
            let seekTime = CMTime(seconds: wp.currentTime, preferredTimescale: 600)
            avPlayer.seek(to: seekTime)
        }

        let interval = CMTime(seconds: 5, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [self] time in
            guard let media = media,
                  let sourceURL = sourceURL,
                  let duration = avPlayer.currentItem?.duration,
                  duration.isNumeric else { return }
            let currentSec = time.seconds
            let durationSec = duration.seconds
            guard durationSec > 0 else { return }
            ContinueWatchingManager.shared.saveProgress(
                media: media,
                currentTime: currentSec,
                duration: durationSec,
                sourceURL: sourceURL
            )
        }

        self.player = avPlayer
        avPlayer.play()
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
            sourceURL: sourceURL
        )
    }

    private func teardownPlayer() {
        saveProgressNow()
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

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.allowsPictureInPicturePlayback = true
        vc.showsPlaybackControls = true
        vc.videoGravity = .resizeAspect
        vc.entersFullScreenWhenPlaybackBegins = true
        vc.exitsFullScreenWhenPlaybackEnds = false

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

        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
    }
}

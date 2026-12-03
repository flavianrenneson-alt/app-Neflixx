import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    let videoURL: URL
    let title: String
    let onDismiss: () -> Void
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var player: AVPlayer?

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
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }

                    Spacer()

                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Spacer()

                    Button(action: {
                        downloadManager.startDownload(url: videoURL, title: title, type: .film)
                    }) {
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

        let headers = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15",
            "Referer": "https://natistream.fr/",
            "Origin": "https://natistream.fr"
        ]
        let asset = AVURLAsset(url: videoURL, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)

        // Max resolution — le site propose jusqu'a 1080p
        item.preferredMaximumResolution = CGSize(width: 1920, height: 1080)
        item.preferredForwardBufferDuration = 30

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.allowsExternalPlayback = true
        avPlayer.preventsDisplaySleepDuringVideoPlayback = true
        avPlayer.automaticallyWaitsToMinimizeStalling = true

        if #available(iOS 16.0, *) {
            avPlayer.defaultRate = 1.0
        }

        self.player = avPlayer
        avPlayer.play()
    }

    private func teardownPlayer() {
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

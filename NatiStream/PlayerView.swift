import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    let url: URL
    var onDismiss: () -> Void
    @State private var detectedVideoURL: URL?
    @State private var showNativePlayer = false
    @State private var showControls = true
    @EnvironmentObject var downloadManager: DownloadManager

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if showNativePlayer, let videoURL = detectedVideoURL {
                NativeVideoPlayer(url: videoURL, onDismiss: onDismiss)
                    .ignoresSafeArea()
                    .transition(.opacity)
            } else {
                SimpleNatiWebView(
                    url: url,
                    onVideoDetected: { videoURL in
                        detectedVideoURL = videoURL
                    }
                )
                .ignoresSafeArea()
            }

            // Overlay de contrôle
            VStack {
                HStack(spacing: 16) {
                    Button(action: onDismiss) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(.ultraThinMaterial.opacity(0.8))
                            .clipShape(Circle())
                    }

                    Spacer()

                    if let videoURL = detectedVideoURL {
                        // Bouton lecteur natif 4K
                        Button(action: { withAnimation { showNativePlayer = true } }) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles.tv")
                                Text("4K")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .clipShape(Capsule())
                        }

                        // Bouton télécharger
                        Button(action: {
                            downloadManager.startDownload(
                                url: videoURL,
                                title: "NatiStream",
                                posterURL: "",
                                type: .film
                            )
                        }) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 26))
                                .foregroundColor(.white)
                                .shadow(radius: 4)
                        }
                    }
                }
                .padding(.top, 54)
                .padding(.horizontal, 16)

                Spacer()
            }
            .opacity(showControls ? 1 : 0)
            .animation(.easeInOut(duration: 0.3), value: showControls)
        }
        .onTapGesture {
            showControls.toggle()
            if showControls {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    showControls = false
                }
            }
        }
        .statusBarHidden()
    }
}

// MARK: - Lecteur vidéo natif haute qualité

struct NativeVideoPlayer: UIViewControllerRepresentable {
    let url: URL
    var onDismiss: () -> Void

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()

        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15"
            ]
        ])

        let item = AVPlayerItem(asset: asset)
        item.preferredMaximumResolution = CGSize(width: 3840, height: 2160) // 4K
        item.preferredForwardBufferDuration = 30

        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = true

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {}

        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.entersFullScreenWhenPlaybackBegins = true
        controller.exitsFullScreenWhenPlaybackEnds = false
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect

        if #available(iOS 16.0, *) {
            controller.allowsVideoFrameAnalysis = true
            controller.speeds = [
                .init(rate: 0.5, localizedName: "0.5x"),
                .init(rate: 0.75, localizedName: "0.75x"),
                .init(rate: 1.0, localizedName: "Normal"),
                .init(rate: 1.25, localizedName: "1.25x"),
                .init(rate: 1.5, localizedName: "1.5x"),
                .init(rate: 2.0, localizedName: "2x")
            ]
        }

        player.play()
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}

// MARK: - Lecteur pour fichiers locaux (téléchargés)

struct LocalVideoPlayer: View {
    let url: URL
    var onDismiss: () -> Void
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            }

            VStack {
                HStack {
                    Button(action: {
                        player?.pause()
                        onDismiss()
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .padding(12)
                            .background(.ultraThinMaterial.opacity(0.8))
                            .clipShape(Circle())
                    }
                    .padding(.top, 54)
                    .padding(.leading, 16)
                    Spacer()
                }
                Spacer()
            }
        }
        .onAppear {
            let item = AVPlayerItem(url: url)
            item.preferredMaximumResolution = CGSize(width: 3840, height: 2160)
            let p = AVPlayer(playerItem: item)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
        }
        .statusBarHidden()
    }
}

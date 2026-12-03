import SwiftUI
import AVKit

struct PlayerView: View {
    let videoURL: URL
    let title: String
    let onDismiss: () -> Void
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var player: AVPlayer?
    @State private var showControls = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = player {
                VideoPlayerWrapper(player: player)
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.5)
            }

            if showControls {
                VStack {
                    HStack {
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .padding(10)
                                .background(Color.black.opacity(0.5))
                                .clipShape(Circle())
                        }

                        Spacer()

                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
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
        }
        .onAppear { setupPlayer() }
        .onDisappear { player?.pause(); player = nil }
        .onTapGesture { withAnimation { showControls.toggle() } }
        .statusBarHidden(true)
    }

    private func setupPlayer() {
        let asset = AVURLAsset(url: videoURL)
        let item = AVPlayerItem(asset: asset)
        item.preferredMaximumResolution = CGSize(width: 3840, height: 2160)

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.allowsExternalPlayback = true
        avPlayer.preventsDisplaySleepDuringVideoPlayback = true

        if #available(iOS 16.0, *) {
            avPlayer.defaultRate = 1.0
        }

        self.player = avPlayer
        avPlayer.play()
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

import SwiftUI

struct HomeView: View {
    @StateObject private var webStore = WebViewStore()
    @State private var showPlayer = false
    @State private var showToast = false
    @EnvironmentObject var downloadManager: DownloadManager

    private let baseURL = URL(string: "https://natistream.fr")!

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                    NatiWebView(url: baseURL, store: webStore)
                        .ignoresSafeArea(edges: .bottom)
                }

                if webStore.detectedVideoURL != nil {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            downloadFAB
                                .padding(.trailing, 20)
                                .padding(.bottom, 90)
                        }
                    }
                }

                if showToast {
                    VStack {
                        Spacer()
                        toastBanner
                            .padding(.bottom, 160)
                    }
                    .transition(.opacity)
                }
            }
            .navigationBarHidden(true)
            .fullScreenCover(isPresented: $showPlayer) {
                if let videoURL = webStore.detectedVideoURL {
                    PlayerView(videoURL: videoURL, title: webStore.pageTitle, onDismiss: { showPlayer = false })
                        .environmentObject(downloadManager)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 0) {
                Text("NATI")
                    .font(.system(size: 24, weight: .black))
                    .foregroundColor(Color(red: 0.9, green: 0.1, blue: 0.1))
                Text("STREAM")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
            }

            Spacer()

            Button(action: { webStore.goBack() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(white: 0.7))
            }
            .padding(.trailing, 8)

            Button(action: { webStore.reload() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(white: 0.7))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.black)
    }

    private var downloadFAB: some View {
        HStack(spacing: 8) {
            Button(action: {
                showPlayer = true
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                    Text("4K")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white)
                .clipShape(Capsule())
            }

            Button(action: { triggerDownload() }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.to.line.compact")
                        .font(.system(size: 14, weight: .bold))
                    Text("Télécharger")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(red: 0.85, green: 0.08, blue: 0.08))
                .clipShape(Capsule())
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 10, y: 4)
    }

    private var toastBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
            Text("Téléchargement lancé")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(white: 0.15))
        .clipShape(Capsule())
    }

    private func triggerDownload() {
        guard let url = webStore.detectedVideoURL else { return }
        let title = webStore.pageTitle.isEmpty ? "NatiStream" : webStore.pageTitle
        downloadManager.startDownload(url: url, title: title, type: .film)
        withAnimation { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { showToast = false }
        }
    }
}

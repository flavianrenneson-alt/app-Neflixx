import SwiftUI
import WebKit

struct HomeView: View {
    @State private var showPlayer = false
    @State private var playerURL: URL?
    @State private var detectedVideoURL: URL?
    @State private var webView: WKWebView?
    @State private var currentTitle = ""
    @State private var showDownloadToast = false
    @EnvironmentObject var downloadManager: DownloadManager

    private let baseURL = URL(string: "https://natistream.fr")!

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header Netflix-style
                header

                // WebView du site
                NatiWebView(
                    url: baseURL,
                    onNavigationChange: { url in
                        let path = url.absoluteString
                        if path.contains("/film/") || path.contains("/serie/") || path.contains("/anime/") || path.contains("/episode/") {
                            playerURL = url
                        }
                    },
                    onVideoDetected: { url in
                        withAnimation { detectedVideoURL = url }
                    },
                    onTitleChange: { title in
                        currentTitle = title
                    },
                    webViewRef: $webView
                )
                .ignoresSafeArea(edges: .bottom)
            }

            // Bouton flottant de téléchargement
            if detectedVideoURL != nil {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        downloadFAB
                            .padding(.trailing, 20)
                            .padding(.bottom, 90)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Toast de confirmation
            if showDownloadToast {
                VStack {
                    Spacer()
                    toastView
                        .padding(.bottom, 160)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let url = playerURL {
                PlayerView(url: url, onDismiss: {
                    showPlayer = false
                })
                .environmentObject(downloadManager)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            // Logo NatiStream
            Text("NATI")
                .font(.system(size: 24, weight: .black, design: .default))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.9, green: 0.1, blue: 0.1), Color(red: 0.8, green: 0.05, blue: 0.05)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            + Text("STREAM")
                .font(.system(size: 24, weight: .light, design: .default))
                .foregroundColor(.white.opacity(0.9))

            Spacer()

            // Bouton rafraîchir
            Button(action: { webView?.reload() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(white: 0.7))
            }
            .padding(.trailing, 4)

            // Bouton retour
            Button(action: { webView?.goBack() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(white: 0.7))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.black)
    }

    private var downloadFAB: some View {
        Button(action: { triggerDownload() }) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.to.line.compact")
                    .font(.system(size: 16, weight: .bold))
                Text("Télécharger")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.85, green: 0.08, blue: 0.08), Color(red: 0.65, green: 0.05, blue: 0.05)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
            .shadow(color: Color.red.opacity(0.4), radius: 12, y: 4)
        }
    }

    private var toastView: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
            Text("Téléchargement lancé")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }

    private func triggerDownload() {
        guard let url = detectedVideoURL else { return }
        let title = currentTitle.isEmpty ? "NatiStream" : currentTitle
        downloadManager.startDownload(url: url, title: title, posterURL: "", type: .film)
        withAnimation { showDownloadToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { showDownloadToast = false }
        }
    }
}

import SwiftUI
import WebKit

struct WebViewPlayer: View {
    let url: URL
    @State private var detectedVideoURL: URL?
    @State private var webView: WKWebView?
    @State private var pageTitle = ""
    @EnvironmentObject var downloadManager: DownloadManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            NatiWebView(
                url: url,
                onNavigationChange: { _ in },
                onVideoDetected: { videoURL in
                    withAnimation { detectedVideoURL = videoURL }
                },
                onTitleChange: { title in
                    pageTitle = title
                },
                webViewRef: $webView
            )
            .ignoresSafeArea(edges: .bottom)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if let videoURL = detectedVideoURL {
                    HStack(spacing: 12) {
                        Button(action: {
                            downloadManager.startDownload(
                                url: videoURL,
                                title: pageTitle.isEmpty ? "Vidéo" : pageTitle,
                                posterURL: "",
                                type: .film
                            )
                        }) {
                            Image(systemName: "arrow.down.circle")
                                .foregroundColor(.white)
                        }
                    }
                }
            }
        }
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

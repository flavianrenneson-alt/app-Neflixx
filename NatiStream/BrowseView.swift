import SwiftUI
import WebKit

struct BrowseView: View {
    @State private var selectedCategory: ContentType = .film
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
                // Header
                HStack {
                    Text("Explorer")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                // Catégories Netflix-style
                categoryPicker

                // WebView
                NatiWebView(
                    url: baseURL,
                    onVideoDetected: { url in
                        withAnimation { detectedVideoURL = url }
                    },
                    onTitleChange: { title in
                        currentTitle = title
                    },
                    webViewRef: $webView
                )
            }

            // FAB téléchargement
            if detectedVideoURL != nil {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { triggerDownload() }) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.white, Color.red)
                                .shadow(color: .red.opacity(0.4), radius: 12)
                        }
                        .padding(.trailing, 20)
                        .padding(.bottom, 90)
                    }
                }
            }

            if showDownloadToast {
                VStack {
                    Spacer()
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
                    .padding(.bottom, 160)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ContentType.allCases, id: \.self) { type in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedCategory = type
                        }
                        navigateToCategory(type)
                    } label: {
                        Text(type.rawValue)
                            .font(.system(size: 13, weight: selectedCategory == type ? .bold : .medium))
                            .foregroundColor(selectedCategory == type ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(
                                selectedCategory == type
                                ? Color.white
                                : Color.white.opacity(0.08)
                            )
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(selectedCategory == type ? 0 : 0.15), lineWidth: 1)
                            )
                    }
                }

                // Plateformes
                Button {
                    let js = "document.querySelector('a[href*=\"plateformes\"], a[href*=\"platform\"]')?.click();"
                    webView?.evaluateJavaScript(js)
                } label: {
                    HStack(spacing: 4) {
                        Text("Plateformes")
                            .font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color.black)
    }

    private func navigateToCategory(_ type: ContentType) {
        let js: String
        switch type {
        case .film:
            js = "document.querySelector('a[href*=\"film\"], nav a:nth-child(2)')?.click();"
        case .serie:
            js = "document.querySelector('a[href*=\"serie\"], nav a:nth-child(3)')?.click();"
        case .anime:
            js = "document.querySelector('a[href*=\"anime\"], nav a:nth-child(4)')?.click();"
        }
        webView?.evaluateJavaScript(js)
    }

    private func triggerDownload() {
        guard let url = detectedVideoURL else { return }
        let title = currentTitle.isEmpty ? "NatiStream" : currentTitle
        downloadManager.startDownload(url: url, title: title, posterURL: "", type: selectedCategory)
        withAnimation { showDownloadToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { showDownloadToast = false }
        }
    }
}

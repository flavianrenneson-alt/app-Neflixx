import SwiftUI

struct BrowseView: View {
    @StateObject private var webStore = WebViewStore()
    @State private var selectedCategory: ContentType = .film
    @State private var showToast = false
    @EnvironmentObject var downloadManager: DownloadManager

    private let baseURL = URL(string: "https://natistream.fr")!

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("Explorer")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                categoryPicker

                NatiWebView(url: baseURL, store: webStore)
            }

            if webStore.detectedVideoURL != nil {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { triggerDownload() }) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 48))
                                .foregroundColor(.red)
                                .shadow(color: .red.opacity(0.4), radius: 12)
                        }
                        .padding(.trailing, 20)
                        .padding(.bottom, 90)
                    }
                }
            }

            if showToast {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("Téléchargement lancé").font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .background(Color(white: 0.15)).clipShape(Capsule())
                    .padding(.bottom, 160)
                }
                .transition(.opacity)
            }
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ContentType.allCases, id: \.self) { type in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { selectedCategory = type }
                        navigateTo(type)
                    } label: {
                        Text(type.rawValue)
                            .font(.system(size: 13, weight: selectedCategory == type ? .bold : .medium))
                            .foregroundColor(selectedCategory == type ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(selectedCategory == type ? Color.white : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(Color.white.opacity(selectedCategory == type ? 0 : 0.15), lineWidth: 1)
                            )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color.black)
    }

    private func navigateTo(_ type: ContentType) {
        let js: String
        switch type {
        case .film:
            js = "document.querySelector('a[href*=\"film\"]')?.click();"
        case .serie:
            js = "document.querySelector('a[href*=\"serie\"]')?.click();"
        case .anime:
            js = "document.querySelector('a[href*=\"anime\"]')?.click();"
        }
        webStore.evaluateJS(js)
    }

    private func triggerDownload() {
        guard let url = webStore.detectedVideoURL else { return }
        let title = webStore.pageTitle.isEmpty ? "NatiStream" : webStore.pageTitle
        downloadManager.startDownload(url: url, title: title, type: selectedCategory)
        withAnimation { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { showToast = false }
        }
    }
}

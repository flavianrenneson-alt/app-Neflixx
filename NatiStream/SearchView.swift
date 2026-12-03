import SwiftUI
import WebKit

struct SearchView: View {
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var detectedVideoURL: URL?
    @State private var webView: WKWebView?
    @State private var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    @EnvironmentObject var downloadManager: DownloadManager

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("Recherche")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                // Barre de recherche
                searchBar

                if isSearching {
                    NatiWebView(
                        url: searchURL,
                        onVideoDetected: { url in
                            withAnimation { detectedVideoURL = url }
                        },
                        webViewRef: $webView
                    )
                } else {
                    if recentSearches.isEmpty {
                        emptyState
                    } else {
                        recentSearchesList
                    }
                }
            }

            // FAB téléchargement
            if detectedVideoURL != nil {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: {
                            if let url = detectedVideoURL {
                                downloadManager.startDownload(url: url, title: searchText, posterURL: "", type: .film)
                            }
                        }) {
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
        }
    }

    private var searchURL: URL {
        let encoded = searchText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://natistream.fr/?s=\(encoded)")!
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Color(white: 0.5))
                    .font(.system(size: 16))

                TextField("", text: $searchText, prompt: Text("Films, séries, animés…").foregroundColor(Color(white: 0.4)))
                    .foregroundColor(.white)
                    .font(.system(size: 15))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit { performSearch() }

                if !searchText.isEmpty {
                    Button(action: { clearSearch() }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color(white: 0.5))
                            .font(.system(size: 16))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color(white: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if isSearching {
                Button("Annuler") { clearSearch() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 56, weight: .thin))
                .foregroundColor(Color(white: 0.25))
            Text("Trouvez vos films et séries\npréférés")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Color(white: 0.4))
                .multilineTextAlignment(.center)
            Spacer()
            Spacer()
        }
    }

    private var recentSearchesList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Recherches récentes")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button("Effacer") {
                    recentSearches = []
                    UserDefaults.standard.set([], forKey: "recentSearches")
                }
                .font(.system(size: 13))
                .foregroundColor(Color(white: 0.5))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ForEach(recentSearches, id: \.self) { search in
                Button {
                    searchText = search
                    performSearch()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundColor(Color(white: 0.4))
                            .font(.system(size: 14))
                        Text(search)
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.8))
                        Spacer()
                        Image(systemName: "arrow.up.left")
                            .foregroundColor(Color(white: 0.3))
                            .font(.system(size: 12))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            Spacer()
        }
    }

    private func performSearch() {
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isSearching = true

        // Sauvegarder dans les recherches récentes
        var searches = recentSearches
        searches.removeAll { $0 == searchText }
        searches.insert(searchText, at: 0)
        if searches.count > 10 { searches = Array(searches.prefix(10)) }
        recentSearches = searches
        UserDefaults.standard.set(searches, forKey: "recentSearches")
    }

    private func clearSearch() {
        searchText = ""
        isSearching = false
        detectedVideoURL = nil
    }
}

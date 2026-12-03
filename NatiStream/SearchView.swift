import SwiftUI

struct SearchView: View {
    @StateObject private var webStore = WebViewStore()
    @State private var searchText = ""
    @State private var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    @State private var isSearching = false
    @EnvironmentObject var downloadManager: DownloadManager

    private let baseURL = URL(string: "https://natistream.fr")!

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                searchBar

                if isSearching {
                    NatiWebView(url: baseURL, store: webStore)
                } else {
                    recentSearchesList
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Color(white: 0.5))
                    .font(.system(size: 15))

                TextField("Rechercher un film, série, anime...", text: $searchText)
                    .foregroundColor(.white)
                    .font(.system(size: 15))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit { performSearch() }

                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                        isSearching = false
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color(white: 0.5))
                            .font(.system(size: 15))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(white: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var recentSearchesList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !recentSearches.isEmpty {
                HStack {
                    Text("Recherches récentes")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Button("Effacer") {
                        recentSearches = []
                        UserDefaults.standard.removeObject(forKey: "recentSearches")
                    }
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.5))
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)

                ForEach(recentSearches, id: \.self) { term in
                    Button {
                        searchText = term
                        performSearch()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundColor(Color(white: 0.4))
                                .font(.system(size: 14))
                            Text(term)
                                .foregroundColor(.white.opacity(0.85))
                                .font(.system(size: 15))
                            Spacer()
                            Image(systemName: "arrow.up.left")
                                .foregroundColor(Color(white: 0.3))
                                .font(.system(size: 12))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundColor(Color(white: 0.25))
                    Text("Cherchez vos films et séries préférés")
                        .font(.system(size: 15))
                        .foregroundColor(Color(white: 0.4))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
            Spacer()
        }
    }

    private func performSearch() {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }

        if !recentSearches.contains(term) {
            recentSearches.insert(term, at: 0)
            if recentSearches.count > 10 { recentSearches = Array(recentSearches.prefix(10)) }
            UserDefaults.standard.set(recentSearches, forKey: "recentSearches")
        }

        isSearching = true
        let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? term
        let js = "document.querySelector('input[type=\"search\"], input[name=\"s\"], input[placeholder*=\"echerch\"]').value = '\(encoded)'; document.querySelector('form').submit();"
        webStore.evaluateJS(js)
    }
}

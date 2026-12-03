import SwiftUI

struct SearchView: View {
    @State private var searchText = ""
    @State private var results: [NatiMedia] = []
    @State private var isSearching = false
    @State private var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    @State private var selectedMedia: NatiMedia?
    @State private var searchTask: Task<Void, Never>?
    @EnvironmentObject var downloadManager: DownloadManager

    private let genres: [(String, Color)] = [
        ("Action", Color(red: 0.9, green: 0.22, blue: 0.21)),
        ("Sci-Fi", Color(red: 0.12, green: 0.53, blue: 0.9)),
        ("Aventure", Color(red: 0.26, green: 0.63, blue: 0.28)),
        ("Horreur", Color(red: 0.56, green: 0.14, blue: 0.67)),
        ("Comédie", Color(red: 0.96, green: 0.32, blue: 0.12)),
        ("Drame", Color(red: 0.0, green: 0.54, blue: 0.48)),
        ("Animation", Color(red: 0.99, green: 0.85, blue: 0.21)),
        ("Thriller", Color(red: 0.33, green: 0.43, blue: 0.48)),
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

            VStack(spacing: 0) {
                searchBar

                if !results.isEmpty {
                    resultGrid
                } else if !searchText.isEmpty && isSearching {
                    loadingState
                } else if !searchText.isEmpty {
                    emptyResults
                } else {
                    defaultContent
                }
            }
        }
        .sheet(item: $selectedMedia) { media in
            MediaDetailView(media: media)
                .environmentObject(downloadManager)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Color(white: 0.5))
                .font(.system(size: 15))

            TextField("Rechercher un film, série, animé...", text: $searchText)
                .foregroundColor(.white)
                .font(.system(size: 15))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { performSearch() }
                .onChange(of: searchText) { newValue in
                    debounceSearch(newValue)
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    results = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Color(white: 0.5))
                        .font(.system(size: 15))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var resultGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(results) { media in
                    Button { selectedMedia = media } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            AsyncImage(url: media.posterURL) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().aspectRatio(contentMode: .fill)
                                default:
                                    Rectangle().fill(Color(white: 0.12))
                                        .overlay(
                                            Image(systemName: "film")
                                                .font(.system(size: 20))
                                                .foregroundColor(Color(white: 0.25))
                                        )
                                }
                            }
                            .aspectRatio(2/3, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            Text(media.title)
                                .font(.system(size: 11))
                                .foregroundColor(Color(white: 0.6))
                                .lineLimit(1)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        }
    }

    private var loadingState: some View {
        VStack {
            Spacer()
            ProgressView().tint(.white)
            Text("Recherche...")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.5))
                .padding(.top, 8)
            Spacer()
        }
    }

    private var emptyResults: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(Color(white: 0.2))
            Text("Aucun résultat")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Color(white: 0.4))
            Spacer()
        }
    }

    private var defaultContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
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
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }
                }

                Text("Explorer par genre")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(genres, id: \.0) { name, color in
                        Button {
                            searchText = name
                            performSearch()
                        } label: {
                            Text(name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .frame(height: 70)
                                .background(color.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
    }

    private func debounceSearch(_ query: String) {
        searchTask?.cancel()
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            results = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !Task.isCancelled { performSearch() }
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
        Task {
            do {
                let items = try await NatiAPI.shared.search(query: term)
                results = items
            } catch {
                results = []
            }
            isSearching = false
        }
    }
}

import SwiftUI

struct SearchView: View {
    @State private var searchText = ""
    @State private var results: [NatiMedia] = []
    @State private var isSearching = false
    @State private var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    @State private var selectedMedia: NatiMedia?
    @State private var searchTask: Task<Void, Never>?
    @State private var trendingItems: [NatiMedia] = []
    @EnvironmentObject var downloadManager: DownloadManager
    @StateObject private var watchlist = WatchlistManager.shared
    @StateObject private var continueWatching = ContinueWatchingManager.shared

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("NATI")
                        .font(.system(size: 20, weight: .black))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                    Text("STREAM")
                        .font(.system(size: 20, weight: .light))
                        .foregroundColor(.white.opacity(0.9))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 4)

                searchBar

                if isSearching && results.isEmpty {
                    Spacer()
                    ProgressView().tint(.white)
                    Text("Recherche...").font(.system(size: 13)).foregroundColor(Color(white: 0.4)).padding(.top, 6)
                    Spacer()
                } else if !results.isEmpty {
                    resultGrid
                } else if !searchText.isEmpty && !isSearching {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 30))
                            .foregroundColor(Color(white: 0.2))
                        Text("Aucun resultat pour \"\(searchText)\"")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Color(white: 0.3))
                    }
                    Spacer()
                } else {
                    defaultContent
                }
            }
        }
        .task { await loadTrending() }
        .sheet(item: $selectedMedia) { media in
            MediaDetailView(media: media)
                .environmentObject(downloadManager)
                .environmentObject(watchlist)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Color(white: 0.4))
                .font(.system(size: 14))

            TextField("Film, serie, anime...", text: $searchText)
                .foregroundColor(.white)
                .font(.system(size: 14))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { doSearch() }
                .onChange(of: searchText) { newValue in
                    debounce(newValue)
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    results = []
                    searchTask?.cancel()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Color(white: 0.4))
                        .font(.system(size: 14))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Color(white: 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var resultGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(results) { media in
                    Button { selectedMedia = media } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            ZStack(alignment: .topTrailing) {
                                AsyncImage(url: media.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .aspectRatio(2/3, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                if watchlist.isInList(media.tmdbId) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(.white)
                                        .background(Circle().fill(Color.black.opacity(0.5)).padding(-2))
                                        .padding(3)
                                }
                            }

                            Text(media.title)
                                .font(.system(size: 11))
                                .foregroundColor(Color(white: 0.5))
                                .lineLimit(1)

                            HStack(spacing: 4) {
                                if let rating = media.rating {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(Color(red: 0.9, green: 0.75, blue: 0.1))
                                    Text(String(format: "%.1f", rating))
                                        .font(.system(size: 10))
                                        .foregroundColor(Color(white: 0.4))
                                }
                                if let year = media.year {
                                    Text(year)
                                        .font(.system(size: 10))
                                        .foregroundColor(Color(white: 0.3))
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 90)
        }
    }

    private var defaultContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                if !recentSearches.isEmpty {
                    HStack {
                        Text("Recentes")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Button("Effacer") {
                            recentSearches = []
                            UserDefaults.standard.removeObject(forKey: "recentSearches")
                        }
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                    }
                    .padding(.horizontal, 16)

                    ForEach(recentSearches, id: \.self) { term in
                        Button {
                            searchText = term
                            doSearch()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "clock")
                                    .foregroundColor(Color(white: 0.3))
                                    .font(.system(size: 13))
                                Text(term)
                                    .foregroundColor(.white.opacity(0.8))
                                    .font(.system(size: 14))
                                Spacer()
                                Image(systemName: "arrow.up.left")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(white: 0.2))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }
                    }
                }

                Text("Explorer par genre")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    genreTile("Action", Color(red: 0.85, green: 0.2, blue: 0.18), "bolt.fill")
                    genreTile("Sci-Fi", Color(red: 0.1, green: 0.45, blue: 0.85), "sparkles")
                    genreTile("Horreur", Color(red: 0.5, green: 0.12, blue: 0.6), "theatermasks")
                    genreTile("Comedie", Color(red: 0.9, green: 0.3, blue: 0.1), "face.smiling")
                    genreTile("Drame", Color(red: 0.0, green: 0.45, blue: 0.4), "heart.fill")
                    genreTile("Animation", Color(red: 0.9, green: 0.75, blue: 0.15), "wand.and.stars")
                    genreTile("Romance", Color(red: 0.85, green: 0.2, blue: 0.5), "heart.circle.fill")
                    genreTile("Thriller", Color(red: 0.3, green: 0.3, blue: 0.3), "eye.fill")
                }
                .padding(.horizontal, 16)

                if !trendingItems.isEmpty {
                    Text("Populaires")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(trendingItems.prefix(9)) { media in
                            Button { selectedMedia = media } label: {
                                AsyncImage(url: media.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .aspectRatio(2/3, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 90)
        }
    }

    private func genreTile(_ name: String, _ color: Color, _ icon: String) -> some View {
        Button {
            searchText = name
            doSearch()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.9))
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .frame(height: 52)
            .background(
                LinearGradient(colors: [color, color.opacity(0.6)], startPoint: .leading, endPoint: .trailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func debounce(_ query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { doSearch() }
        }
    }

    private func doSearch() {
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
                await MainActor.run {
                    results = items
                    isSearching = false
                }
            } catch {
                await MainActor.run {
                    results = []
                    isSearching = false
                }
            }
        }
    }

    private func loadTrending() async {
        guard trendingItems.isEmpty else { return }
        trendingItems = (try? await NatiAPI.shared.fetchTrending(type: "movie")) ?? []
    }
}

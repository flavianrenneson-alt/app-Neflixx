import SwiftUI

struct MetaflixView: View {
    @State private var homeSections: [MetaflixSection] = []
    @State private var featuredMovies: [NatiMedia] = []
    @State private var catalogMovies: [NatiMedia] = []
    @State private var catalogSeries: [NatiMedia] = []
    @State private var newEpisodes: [MetaflixNewEpisode] = []
    @State private var selectedCategory = "movie"
    @State private var isLoading = true
    @State private var loadError = false
    @State private var selectedMedia: NatiMedia?
    @State private var heroIndex = 0
    @State private var heroTimer: Timer?
    @StateObject private var watchlist = WatchlistManager.shared
    @StateObject private var continueWatching = ContinueWatchingManager.shared
    @EnvironmentObject var downloadManager: DownloadManager

    private let accent = Color(red: 0.3, green: 0.6, blue: 1.0)
    private let categories = [("Films", "movie"), ("Séries", "tv")]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if isLoading {
                    shimmerView
                } else if loadError && homeSections.isEmpty {
                    errorView
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            header
                            categoryPills
                            heroSection
                            allCarousels
                        }
                        .padding(.bottom, 90)
                    }
                    .refreshable { await loadContent() }
                }
            }
            .navigationBarHidden(true)
            .task { await loadContent() }
            .onAppear { startHeroTimer() }
            .onDisappear { heroTimer?.invalidate() }
            .sheet(item: $selectedMedia) { media in
                MediaDetailView(media: media)
                    .environmentObject(downloadManager)
                    .environmentObject(watchlist)
                    .environmentObject(continueWatching)
            }
        }
    }

    private func startHeroTimer() {
        heroTimer?.invalidate()
        heroTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
            let count = min(currentHeroItems.count, 5)
            guard count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.5)) {
                heroIndex = (heroIndex + 1) % count
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 0) {
                Text("META")
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(accent)
                Text("FLIX")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
            }
            Spacer()
            Circle()
                .fill(accent)
                .frame(width: 26, height: 26)
                .overlay(
                    Text("M")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var categoryPills: some View {
        HStack(spacing: 8) {
            ForEach(categories, id: \.1) { name, type in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        selectedCategory = type
                        heroIndex = 0
                    }
                } label: {
                    Text(name)
                        .font(.system(size: 13, weight: selectedCategory == type ? .bold : .medium))
                        .foregroundColor(selectedCategory == type ? .black : .white.opacity(0.8))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(selectedCategory == type ? Color.white : Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private var currentHeroItems: [NatiMedia] {
        if !featuredMovies.isEmpty { return featuredMovies }
        return selectedCategory == "tv" ? catalogSeries : catalogMovies
    }

    @ViewBuilder
    private var heroSection: some View {
        let items = currentHeroItems
        let safeIndex = items.isEmpty ? 0 : min(heroIndex, items.count - 1)
        if !items.isEmpty {
            let featured = items[safeIndex]
            Button { selectedMedia = featured } label: {
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: featured.backdropURL ?? featured.posterURL) { phase in
                        if let image = phase.image {
                            image.resizable().aspectRatio(16/9, contentMode: .fit)
                        } else {
                            ShimmerView().aspectRatio(16/9, contentMode: .fit)
                        }
                    }

                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(featured.title)
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(.white)
                            .lineLimit(2)

                        HStack(spacing: 6) {
                            if let rating = featured.rating, rating > 0 {
                                Text(String(format: "%.1f", rating))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                            }
                            if let year = featured.year {
                                Text(year)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color(white: 0.6))
                            }
                            Text("Metaflix")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(accent)
                        }

                        HStack(spacing: 8) {
                            HStack(spacing: 5) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 12))
                                Text("Lecture")
                                    .font(.system(size: 14, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 5))

                            Button {
                                watchlist.toggle(featured)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: watchlist.isInList(featured.tmdbId) ? "checkmark" : "plus")
                                        .font(.system(size: 12))
                                    Text("Ma liste")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        }
                    }
                    .padding(14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)
            .id(featured.tmdbId)

            if min(items.count, 5) > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<min(items.count, 5), id: \.self) { idx in
                        Circle()
                            .fill(idx == safeIndex ? Color.white : Color(white: 0.3))
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.top, 6)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var allCarousels: some View {
        VStack(spacing: 20) {
            if !newEpisodes.isEmpty {
                newEpisodesCarousel
            }

            ForEach(homeSections) { section in
                if !section.items.isEmpty && section.key != "hero" {
                    carousel(title: section.title, items: section.items)
                }
            }

            switch selectedCategory {
            case "tv":
                if !catalogSeries.isEmpty {
                    top10Carousel(title: "Top 10 Séries", items: Array(catalogSeries.prefix(10)))
                    carousel(title: "Séries populaires", items: catalogSeries)
                }
            default:
                if !catalogMovies.isEmpty {
                    top10Carousel(title: "Top 10 Films", items: Array(catalogMovies.prefix(10)))
                    carousel(title: "Films populaires", items: catalogMovies)
                }
            }
        }
        .padding(.top, 14)
    }

    private var newEpisodesCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12))
                    .foregroundColor(accent)
                Text("Nouveaux épisodes")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(newEpisodes) { ep in
                        Button {
                            let media = NatiMedia(
                                tmdbId: ep.tmdbId, title: ep.title, originalTitle: nil,
                                year: nil, releaseDate: nil, overview: nil, rating: nil,
                                poster: ep.posterPath, backdrop: nil, type: "tv", genreIds: nil
                            )
                            selectedMedia = media
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                AsyncImage(url: ep.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .frame(width: 110, height: 165)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(alignment: .topTrailing) {
                                    Text((ep.newSeason == true) ? "NEW" : "S\(ep.season ?? 1)E\(ep.episodes?.first ?? 0)")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background((ep.newSeason == true) ? accent : Color(white: 0.2))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                        .padding(4)
                                }

                                Text(ep.title)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(white: 0.5))
                                    .lineLimit(1)
                                    .frame(width: 110, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func top10Carousel(title: String, items: [NatiMedia]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("TOP")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(accent)
                Text("10")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(accent)
                Text(title.replacingOccurrences(of: "Top 10 ", with: ""))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.element.tmdbId) { index, media in
                        Button { selectedMedia = media } label: {
                            HStack(alignment: .bottom, spacing: -8) {
                                Text("\(index + 1)")
                                    .font(.system(size: 72, weight: .heavy))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: index < 3
                                                ? [accent, accent.opacity(0.5)]
                                                : [Color(white: 0.25), Color(white: 0.1)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 50)
                                    .offset(y: 8)

                                AsyncImage(url: media.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .frame(width: 100, height: 150)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func carousel(title: String, items: [NatiMedia]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(items) { media in
                        posterCard(media)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func posterCard(_ media: NatiMedia) -> some View {
        Button { selectedMedia = media } label: {
            ZStack(alignment: .topTrailing) {
                AsyncImage(url: media.posterURL) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                    } else if phase.error != nil {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(white: 0.1))
                            .overlay(
                                Image(systemName: "film")
                                    .font(.system(size: 18))
                                    .foregroundColor(Color(white: 0.2))
                            )
                    } else {
                        ShimmerView()
                    }
                }
                .frame(width: 110, height: 165)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                if watchlist.isInList(media.tmdbId) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                        .background(Circle().fill(Color.black.opacity(0.5)).padding(-2))
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var shimmerView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ShimmerView()
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 12)
                    .padding(.top, 60)

                VStack(spacing: 20) {
                    ForEach(0..<3, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            ShimmerView().frame(width: 120, height: 14).clipShape(RoundedRectangle(cornerRadius: 4)).padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(0..<5, id: \.self) { _ in
                                        ShimmerView().frame(width: 110, height: 165).clipShape(RoundedRectangle(cornerRadius: 6))
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.top, 20)
            }
        }
    }

    private var errorView: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundColor(Color(white: 0.3))
            Text("Impossible de charger Metaflix")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color(white: 0.5))
            Button("Réessayer") { Task { await loadContent() } }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.black)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Color.white)
                .clipShape(Capsule())
        }
    }

    private func loadContent() async {
        isLoading = homeSections.isEmpty
        loadError = false

        do {
            async let homeReq = MetaflixAPI.shared.fetchHome()
            async let featuredReq = MetaflixAPI.shared.fetchFeatured(kind: "movie")
            async let moviesReq = MetaflixAPI.shared.fetchCatalog(kind: "movie", page: 1)
            async let seriesReq = MetaflixAPI.shared.fetchCatalog(kind: "tv", page: 1)
            async let episodesReq = MetaflixAPI.shared.fetchNewEpisodes()

            let (home, featured, movies, series, episodes) = try await (homeReq, featuredReq, moviesReq, seriesReq, episodesReq)
            homeSections = home
            featuredMovies = featured
            catalogMovies = movies.items
            catalogSeries = series.items
            newEpisodes = episodes
        } catch {
            loadError = true
        }

        isLoading = false
    }
}

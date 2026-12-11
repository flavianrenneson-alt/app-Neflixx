import SwiftUI

private let metaBlue = Color(red: 0.3, green: 0.6, blue: 1.0)

struct ShimmerView: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        Rectangle()
            .fill(Color(white: 0.08))
            .overlay(
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.04), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .offset(x: phase * 300)
            )
            .clipped()
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

struct HomeView: View {
    @State private var homeSections: [HomeSection] = []
    @State private var featuredMovies: [MetaMedia] = []
    @State private var featuredTV: [MetaMedia] = []
    @State private var catalogMovies: [MetaMedia] = []
    @State private var catalogSeries: [MetaMedia] = []
    @State private var newEpisodes: [NewEpisode] = []
    @State private var sagas: [Saga] = []
    @State private var selectedCategory = "movie"
    @State private var isLoading = true
    @State private var loadError = false
    @State private var selectedMedia: MetaMedia?
    @State private var heroIndex = 0
    @State private var heroTimer: Timer?
    @State private var showToast = false
    @State private var toastMessage = ""
    @StateObject private var watchlist = WatchlistManager.shared
    @StateObject private var continueWatching = ContinueWatchingManager.shared
    @EnvironmentObject var downloadManager: DownloadManager

    private let categories = [("Films", "movie"), ("Series", "tv"), ("Animes", "anime")]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if isLoading {
                    shimmerHome
                } else if loadError && catalogMovies.isEmpty {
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

                if showToast {
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(toastMessage)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color(white: 0.12))
                        .clipShape(Capsule())
                        .padding(.bottom, 100)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(10)
                }
            }
            .navigationBarHidden(true)
            .task { await loadContent() }
            .onAppear { startHeroTimer() }
            .onDisappear { heroTimer?.invalidate() }
            .onReceive(NotificationCenter.default.publisher(for: .openMedia)) { notif in
                if let media = notif.object as? MetaMedia {
                    selectedMedia = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedMedia = media
                    }
                }
            }
            .sheet(item: $selectedMedia) { media in
                MediaDetailView(media: media)
                    .environmentObject(downloadManager)
                    .environmentObject(watchlist)
                    .environmentObject(continueWatching)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text("METAFLIX")
                .font(.system(size: 24, weight: .black))
                .foregroundColor(metaBlue)

            Spacer()

            Button { pickRandom() } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color(white: 0.1))
                    .clipShape(Circle())
            }

            Circle()
                .fill(metaBlue)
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

    // MARK: - Category Pills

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

    // MARK: - Hero

    private var currentList: [MetaMedia] {
        switch selectedCategory {
        case "tv": return catalogSeries
        case "anime": return catalogMovies.filter { $0.genreIds?.contains(16) == true }
        default: return catalogMovies
        }
    }

    @ViewBuilder
    private var heroSection: some View {
        let items = heroItems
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
                            if let rating = featured.rating {
                                Text(String(format: "%.1f", rating))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                            }
                            if let year = featured.year {
                                Text(year)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color(white: 0.6))
                            }
                            Text(featured.isMovie ? "Film" : "Serie")
                                .font(.system(size: 11))
                                .foregroundColor(Color(white: 0.6))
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
                                haptic(.light)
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
                            .fill(idx == safeIndex ? metaBlue : Color(white: 0.3))
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.top, 6)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var heroItems: [MetaMedia] {
        if !homeSections.isEmpty, let hero = homeSections.first(where: { $0.key == "hero" }) {
            return Array(hero.items.prefix(5))
        }
        return Array(currentList.prefix(5))
    }

    // MARK: - Carousels

    private var allCarousels: some View {
        VStack(spacing: 20) {
            if !continueWatching.items.isEmpty {
                continueWatchingCarousel
            }

            if !watchlist.items.isEmpty {
                carousel(title: "Ma liste", items: watchlist.mediaList())
            }

            if !featuredMovies.isEmpty || !featuredTV.isEmpty {
                featuredCarousel
            }

            if !newEpisodes.isEmpty {
                newEpisodesCarousel
            }

            if !sagas.isEmpty {
                sagasCarousel
            }

            categoryCarousels
        }
        .padding(.top, 14)
    }

    // MARK: - Featured Carousel

    private var featuredCarousel: some View {
        let items = selectedCategory == "tv" ? featuredTV : featuredMovies
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("METAFLIX")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(metaBlue)
                Text("A la une")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(items) { media in
                        Button { selectedMedia = media } label: {
                            ZStack(alignment: .bottomLeading) {
                                AsyncImage(url: media.backdropURL ?? media.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(16/9, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .frame(width: 260, height: 146)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(media.title)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    if let year = media.year {
                                        Text(year)
                                            .font(.system(size: 10))
                                            .foregroundColor(Color(white: 0.6))
                                    }
                                }
                                .padding(8)
                            }
                            .frame(width: 260, height: 146)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - New Episodes Carousel

    private var newEpisodesCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("METAFLIX")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(metaBlue)
                Text("Nouveaux episodes")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(newEpisodes) { ep in
                        Button {
                            let media = MetaMedia(
                                tmdbId: ep.tmdbId, title: ep.title,
                                type: "tv", poster: ep.posterPath, backdrop: nil,
                                overview: nil, rating: nil, year: nil,
                                releaseDate: nil, runtime: nil, seasonCount: nil,
                                logoPath: nil, genreIds: nil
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
                                .frame(width: 120, height: 180)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(alignment: .bottom) {
                                    HStack {
                                        if let s = ep.season, let eps = ep.episodes, let e = eps.first {
                                            Text("S\(s)E\(e)")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(metaBlue)
                                                .clipShape(Capsule())
                                        }
                                        Spacer()
                                        if ep.newSeason == true {
                                            Text("NEW")
                                                .font(.system(size: 9, weight: .heavy))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(Color(red: 0.9, green: 0.3, blue: 0.1))
                                                .clipShape(Capsule())
                                        }
                                    }
                                    .padding(6)
                                }

                                Text(ep.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .frame(width: 120, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Sagas Carousel

    private var sagasCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("METAFLIX")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(metaBlue)
                Text("Sagas")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(sagas) { saga in
                        Button {
                            if let first = saga.posters?.first {
                                selectedMedia = MetaMedia(
                                    tmdbId: first.id, title: first.title, type: "movie",
                                    poster: first.posterPath, backdrop: saga.backdropPath,
                                    overview: saga.overview, rating: nil, year: saga.firstYear,
                                    releaseDate: nil, runtime: nil, seasonCount: nil,
                                    logoPath: nil, genreIds: nil
                                )
                            }
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                AsyncImage(url: saga.backdropURL ?? saga.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(16/9, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .frame(width: 220, height: 124)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(saga.name)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    if let count = saga.count {
                                        Text("\(count) films")
                                            .font(.system(size: 9))
                                            .foregroundColor(.white.opacity(0.6))
                                    }
                                }
                                .padding(8)
                            }
                            .frame(width: 220, height: 124)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Continue Watching

    private var continueWatchingCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Reprendre")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(continueWatching.items) { item in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                let media = MetaMedia(
                                    tmdbId: item.tmdbId, title: item.title,
                                    type: item.type, poster: item.poster, backdrop: item.backdrop,
                                    overview: nil, rating: nil, year: nil,
                                    releaseDate: nil, runtime: nil, seasonCount: nil,
                                    logoPath: nil, genreIds: nil
                                )
                                selectedMedia = media
                            } label: {
                                VStack(alignment: .leading, spacing: 0) {
                                    ZStack {
                                        AsyncImage(url: item.backdropURL ?? item.posterURL) { phase in
                                            if let image = phase.image {
                                                image.resizable().aspectRatio(16/9, contentMode: .fill)
                                            } else {
                                                ShimmerView()
                                            }
                                        }
                                        .frame(width: 170, height: 96)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))

                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 30))
                                            .foregroundColor(.white.opacity(0.85))
                                            .shadow(color: .black.opacity(0.5), radius: 4)
                                    }

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Rectangle().fill(Color(white: 0.2)).frame(height: 3)
                                            Rectangle().fill(metaBlue)
                                                .frame(width: geo.size.width * item.progress, height: 3)
                                        }
                                    }
                                    .frame(height: 3)

                                    Text(item.title)
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(white: 0.5))
                                        .lineLimit(1)
                                        .padding(.top, 4)

                                    HStack(spacing: 4) {
                                        Text(item.remainingText)
                                            .font(.system(size: 10))
                                            .foregroundColor(Color(white: 0.3))
                                        if let epText = item.episodeText {
                                            Text("·")
                                                .font(.system(size: 10))
                                                .foregroundColor(Color(white: 0.2))
                                            Text(epText)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(metaBlue)
                                        }
                                    }
                                }
                                .frame(width: 170)
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    continueWatching.remove(tmdbId: item.tmdbId)
                                }
                                haptic(.light)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(5)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                            .padding(4)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Category-Specific Carousels

    @ViewBuilder
    private var categoryCarousels: some View {
        switch selectedCategory {
        case "tv":
            top10Carousel(title: "Top 10 Series", items: Array(catalogSeries.prefix(10)))
            carousel(title: "Series du moment", items: catalogSeries)
        case "anime":
            let animeItems = catalogMovies.filter { $0.genreIds?.contains(16) == true } + catalogSeries.filter { $0.genreIds?.contains(16) == true }
            if !animeItems.isEmpty {
                top10Carousel(title: "Top 10 Animes", items: Array(animeItems.prefix(10)))
                carousel(title: "Animes populaires", items: animeItems)
            } else {
                carousel(title: "Films", items: catalogMovies)
                carousel(title: "Series", items: catalogSeries)
            }
        default:
            top10Carousel(title: "Top 10 en France", items: Array(catalogMovies.prefix(10)))
            carousel(title: "Tendances", items: catalogMovies)
            if catalogMovies.count > 15 {
                carousel(title: "Decouvrir", items: Array(catalogMovies.suffix(from: min(15, catalogMovies.count)).shuffled().prefix(20)))
            }
            if !catalogSeries.isEmpty {
                carousel(title: "Series", items: catalogSeries)
            }
        }

        for section in homeSections where section.key != "hero" {
            if !section.items.isEmpty {
                carousel(title: section.title, items: section.items)
            }
        }
    }

    // MARK: - Top 10 Carousel

    private func top10Carousel(title: String, items: [MetaMedia]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("TOP")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(metaBlue)
                Text("10")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(metaBlue)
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
                                                ? [metaBlue, metaBlue.opacity(0.4)]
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

    // MARK: - Standard Carousel

    private func carousel(title: String, items: [MetaMedia]) -> some View {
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

    private func posterCard(_ media: MetaMedia) -> some View {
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
        .contextMenu {
            Button {
                selectedMedia = media
            } label: {
                Label("Voir les details", systemImage: "info.circle")
            }
            Button {
                watchlist.toggle(media)
                haptic(.light)
            } label: {
                Label(
                    watchlist.isInList(media.tmdbId) ? "Retirer de Ma liste" : "Ajouter a Ma liste",
                    systemImage: watchlist.isInList(media.tmdbId) ? "minus.circle" : "plus.circle"
                )
            }
        }
    }

    // MARK: - Shimmer & Error

    private var shimmerHome: some View {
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
                            ShimmerView()
                                .frame(width: 120, height: 14)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(0..<5, id: \.self) { _ in
                                        ShimmerView()
                                            .frame(width: 110, height: 165)
                                            .clipShape(RoundedRectangle(cornerRadius: 6))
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
            Text("Impossible de charger le catalogue")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color(white: 0.5))
            Button("Reessayer") { Task { await loadContent() } }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.black)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Color.white)
                .clipShape(Capsule())
        }
    }

    // MARK: - Timer & Helpers

    private func startHeroTimer() {
        heroTimer?.invalidate()
        heroTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
            let count = min(heroItems.count, 5)
            guard count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.5)) {
                heroIndex = (heroIndex + 1) % count
            }
        }
    }

    private func pickRandom() {
        haptic(.medium)
        let all = catalogMovies + catalogSeries
        guard !all.isEmpty else { return }
        selectedMedia = all.randomElement()
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func showToastMessage(_ msg: String) {
        toastMessage = msg
        withAnimation(.easeInOut(duration: 0.3)) { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(.easeInOut(duration: 0.3)) { showToast = false }
        }
    }

    // MARK: - Data Loading

    private func loadContent() async {
        isLoading = catalogMovies.isEmpty
        loadError = false

        async let homeTask: [HomeSection]? = try? MetaflixAPI.shared.fetchHome()
        async let featMoviesTask: [MetaMedia]? = try? MetaflixAPI.shared.fetchFeatured(kind: "movie")
        async let featTVTask: [MetaMedia]? = try? MetaflixAPI.shared.fetchFeatured(kind: "tv")
        async let moviesTask: CatalogResult? = try? MetaflixAPI.shared.fetchCatalog(kind: "movie", page: 1)
        async let seriesTask: CatalogResult? = try? MetaflixAPI.shared.fetchCatalog(kind: "tv", page: 1)
        async let episodesTask: [NewEpisode]? = try? MetaflixAPI.shared.fetchNewEpisodes()
        async let sagasTask: CatalogSagaResult? = try? MetaflixAPI.shared.fetchSagas()

        let (home, featM, featT, movies, series, eps, sag) = await (
            homeTask, featMoviesTask, featTVTask, moviesTask, seriesTask, episodesTask, sagasTask
        )

        if let h = home { homeSections = h }
        if let fm = featM { featuredMovies = fm }
        if let ft = featT { featuredTV = ft }
        if let m = movies { catalogMovies = m.items }
        if let s = series { catalogSeries = s.items }
        if let e = eps { newEpisodes = e }
        if let sg = sag { sagas = sg.items }

        if catalogMovies.isEmpty && catalogSeries.isEmpty && homeSections.isEmpty {
            loadError = true
        }

        isLoading = false
    }
}

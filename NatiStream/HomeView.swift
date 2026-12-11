import SwiftUI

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
    @State private var trendingMovies: [NatiMedia] = []
    @State private var trendingSeries: [NatiMedia] = []
    @State private var animes: [NatiMedia] = []
    @State private var actionMovies: [NatiMedia] = []
    @State private var comedyMovies: [NatiMedia] = []
    @State private var horrorMovies: [NatiMedia] = []
    @State private var sciFiMovies: [NatiMedia] = []
    @State private var dramaMovies: [NatiMedia] = []
    @State private var romanceMovies: [NatiMedia] = []
    @State private var docMovies: [NatiMedia] = []
    @State private var metaflixFeatured: [NatiMedia] = []
    @State private var metaflixNewEpisodes: [MetaflixNewEpisode] = []
    @AppStorage("metaflix_enabled") private var metaflixEnabled = true
    @State private var selectedCategory = "movie"
    @State private var isLoading = true
    @State private var selectedMedia: NatiMedia?
    @State private var loadError = false
    @State private var showRandomPick = false
    @State private var randomMedia: NatiMedia?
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
                } else if loadError && trendingMovies.isEmpty {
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
                if let media = notif.object as? NatiMedia {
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

    private func startHeroTimer() {
        heroTimer?.invalidate()
        heroTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
            let count = min(currentList.count, 5)
            guard count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.5)) {
                heroIndex = (heroIndex + 1) % count
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 4) {
                HStack(spacing: 0) {
                    Text("NATI")
                        .font(.system(size: 22, weight: .black))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                    Text("STREAM")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(.white.opacity(0.9))
                }
                if metaflixEnabled {
                    Text("× METAFLIX")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(red: 0.3, green: 0.6, blue: 1.0))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.3, green: 0.6, blue: 1.0).opacity(0.15))
                        .clipShape(Capsule())
                }
            }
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
                .fill(Color(red: 0.9, green: 0.04, blue: 0.05))
                .frame(width: 26, height: 26)
                .overlay(
                    Text("N")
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

    @ViewBuilder
    private var heroSection: some View {
        let items = currentList
        let safeIndex = items.isEmpty ? 0 : min(heroIndex, items.count - 1)
        if !items.isEmpty {
            let featured = items[safeIndex]
            Button { selectedMedia = featured } label: {
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: featured.backdropURL) { phase in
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
                            .fill(idx == safeIndex ? Color.white : Color(white: 0.3))
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.top, 6)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var currentList: [NatiMedia] {
        switch selectedCategory {
        case "tv": return trendingSeries
        case "anime": return animes
        default: return trendingMovies
        }
    }

    private var allCarousels: some View {
        VStack(spacing: 20) {
            if !continueWatching.items.isEmpty {
                continueWatchingCarousel
            }

            if !watchlist.items.isEmpty {
                carousel(title: "Ma liste", items: watchlist.mediaList())
            }

            if metaflixEnabled && !metaflixFeatured.isEmpty {
                metaflixCarousel
            }

            switch selectedCategory {
            case "tv":
                top10Carousel(title: "Top 10 Series", items: Array(trendingSeries.prefix(10)))
                carousel(title: "Series du moment", items: trendingSeries)
                carousel(title: "Aussi en films", items: trendingMovies)
            case "anime":
                top10Carousel(title: "Top 10 Animes", items: Array(animes.prefix(10)))
                carousel(title: "Animes populaires", items: animes)
                carousel(title: "Films tendances", items: trendingMovies)
            default:
                top10Carousel(title: "Top 10 en France", items: Array(trendingMovies.prefix(10)))
                carousel(title: "Tendances", items: trendingMovies)
                if trendingMovies.count > 10 {
                    carousel(title: "Nouveautes", items: Array(trendingMovies.suffix(from: min(10, trendingMovies.count)).shuffled().prefix(20)))
                }
                carousel(title: "Action", items: actionMovies)
                carousel(title: "Comedie", items: comedyMovies)
                carousel(title: "Horreur & Thriller", items: horrorMovies)
                if !sciFiMovies.isEmpty {
                    carousel(title: "Science-Fiction", items: sciFiMovies)
                }
                if !dramaMovies.isEmpty {
                    carousel(title: "Drame", items: dramaMovies)
                }
                if !romanceMovies.isEmpty {
                    carousel(title: "Romance", items: romanceMovies)
                }
                if !docMovies.isEmpty {
                    carousel(title: "Documentaires", items: docMovies)
                }
                carousel(title: "Series", items: trendingSeries)
                if !animes.isEmpty {
                    carousel(title: "Animes", items: animes)
                }
            }
        }
        .padding(.top, 14)
    }

    private var metaflixCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("METAFLIX")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Color(red: 0.3, green: 0.6, blue: 1.0))
                Text("À la une")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(metaflixFeatured) { media in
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
                                let media = NatiMedia(
                                    tmdbId: item.tmdbId, title: item.title, originalTitle: nil,
                                    year: nil, releaseDate: nil, overview: nil, rating: nil,
                                    poster: item.poster, backdrop: item.backdrop,
                                    type: item.type, genreIds: nil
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
                                            Rectangle().fill(Color(red: 0.9, green: 0.04, blue: 0.05))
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
                                                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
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

    private func top10Carousel(title: String, items: [NatiMedia]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("TOP")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                Text("10")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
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
                                                ? [Color(red: 0.9, green: 0.04, blue: 0.05), Color(red: 0.6, green: 0.02, blue: 0.03)]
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
            Button {
                showToastMessage("Ouvrez le titre pour telecharger")
            } label: {
                Label("Telecharger", systemImage: "arrow.down.to.line")
            }
        }
    }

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

    private func pickRandom() {
        haptic(.medium)
        let all = trendingMovies + trendingSeries + animes + actionMovies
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

    private func mergeMedia(_ nati: [NatiMedia], _ metaflix: [NatiMedia]) -> [NatiMedia] {
        var seen = Set<Int>()
        var result: [NatiMedia] = []
        for m in nati {
            if seen.insert(m.tmdbId).inserted {
                result.append(m)
            }
        }
        for m in metaflix {
            if seen.insert(m.tmdbId).inserted {
                result.append(m)
            }
        }
        return result
    }

    private func loadContent() async {
        isLoading = trendingMovies.isEmpty
        loadError = false

        do {
            async let movies = NatiAPI.shared.fetchTrending(type: "movie")
            async let series = NatiAPI.shared.fetchTrending(type: "tv")

            let (m, s) = try await (movies, series)
            trendingMovies = m
            trendingSeries = s
        } catch {
            loadError = true
        }

        if metaflixEnabled {
            Task {
                if let featured = try? await MetaflixAPI.shared.fetchFeatured(kind: "movie") {
                    metaflixFeatured = featured
                }
                if let mfMovies = try? await MetaflixAPI.shared.fetchCatalog(kind: "movie", page: 1) {
                    trendingMovies = mergeMedia(trendingMovies, mfMovies.items)
                }
                if let mfSeries = try? await MetaflixAPI.shared.fetchCatalog(kind: "tv", page: 1) {
                    trendingSeries = mergeMedia(trendingSeries, mfSeries.items)
                }
                if let episodes = try? await MetaflixAPI.shared.fetchNewEpisodes() {
                    metaflixNewEpisodes = episodes
                }
            }
        }

        Task {
            async let animesReq = NatiAPI.shared.fetchDiscover(type: "tv", genre: 16, lang: "ja")
            async let actionReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 28)
            async let comedyReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 35)
            async let horrorReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 27)
            async let sciFiReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 878)
            async let dramaReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 18)
            async let romanceReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 10749)
            async let docReq = NatiAPI.shared.fetchDiscover(type: "movie", genre: 99)

            if let a = try? await animesReq { animes = a.results }
            if let act = try? await actionReq { actionMovies = act.results }
            if let com = try? await comedyReq { comedyMovies = com.results }
            if let hor = try? await horrorReq { horrorMovies = hor.results }
            if let sf = try? await sciFiReq { sciFiMovies = sf.results }
            if let dr = try? await dramaReq { dramaMovies = dr.results }
            if let ro = try? await romanceReq { romanceMovies = ro.results }
            if let doc = try? await docReq { docMovies = doc.results }
        }

        isLoading = false
    }
}

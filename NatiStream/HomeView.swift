import SwiftUI

struct HomeView: View {
    @State private var trendingMovies: [NatiMedia] = []
    @State private var trendingSeries: [NatiMedia] = []
    @State private var animes: [NatiMedia] = []
    @State private var actionMovies: [NatiMedia] = []
    @State private var selectedCategory = "movie"
    @State private var isLoading = true
    @State private var selectedMedia: NatiMedia?
    @State private var loadError = false
    @EnvironmentObject var downloadManager: DownloadManager

    private let categories = [("Films", "movie"), ("Series", "tv"), ("Animes", "anime")]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if isLoading {
                    loadingView
                } else if loadError && trendingMovies.isEmpty {
                    errorView
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            header
                            categoryPills
                            heroSection
                            carousels
                        }
                        .padding(.bottom, 90)
                    }
                }
            }
            .navigationBarHidden(true)
            .task { await loadContent() }
            .sheet(item: $selectedMedia) { media in
                MediaDetailView(media: media)
                    .environmentObject(downloadManager)
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 0) {
                Text("NATI")
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                Text("STREAM")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
            }
            Spacer()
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
                    withAnimation(.easeInOut(duration: 0.15)) { selectedCategory = type }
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

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white)
                .scaleEffect(1.2)
            Text("Chargement...")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.4))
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

    @ViewBuilder
    private var heroSection: some View {
        let items = currentList
        if let featured = items.first {
            Button { selectedMedia = featured } label: {
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: featured.backdropURL) { phase in
                        if let image = phase.image {
                            image.resizable().aspectRatio(16/9, contentMode: .fit)
                        } else {
                            Rectangle().fill(Color(white: 0.08))
                                .aspectRatio(16/9, contentMode: .fit)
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

                            HStack(spacing: 5) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 12))
                                Text("Infos")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                    }
                    .padding(14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)
        }
    }

    private var currentList: [NatiMedia] {
        switch selectedCategory {
        case "tv": return trendingSeries
        case "anime": return animes
        default: return trendingMovies
        }
    }

    private var carousels: some View {
        VStack(spacing: 20) {
            switch selectedCategory {
            case "tv":
                carousel(title: "Series du moment", items: trendingSeries)
                carousel(title: "Aussi en films", items: trendingMovies)
            case "anime":
                carousel(title: "Animes populaires", items: animes)
                carousel(title: "Films tendances", items: trendingMovies)
            default:
                carousel(title: "Tendances", items: trendingMovies)
                carousel(title: "Action", items: actionMovies)
                carousel(title: "Series", items: trendingSeries)
                if !animes.isEmpty {
                    carousel(title: "Animes", items: animes)
                }
            }
        }
        .padding(.top, 14)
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
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(white: 0.08))
                }
            }
            .frame(width: 110, height: 165)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func loadContent() async {
        isLoading = true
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

        // Load secondary content without blocking
        Task {
            if let a = try? await NatiAPI.shared.fetchDiscover(type: "tv", genre: 16, lang: "ja") {
                animes = a.results
            }
            if let act = try? await NatiAPI.shared.fetchDiscover(type: "movie", genre: 28) {
                actionMovies = act.results
            }
        }

        isLoading = false
    }
}

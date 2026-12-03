import SwiftUI

struct HomeView: View {
    @State private var trendingMovies: [NatiMedia] = []
    @State private var trendingSeries: [NatiMedia] = []
    @State private var animes: [NatiMedia] = []
    @State private var actionMovies: [NatiMedia] = []
    @State private var selectedCategory = "movie"
    @State private var isLoading = true
    @State private var selectedMedia: NatiMedia?
    @EnvironmentObject var downloadManager: DownloadManager

    private let categories = [("Films", "movie"), ("Séries", "tv"), ("Animés", "anime")]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        categoryPills
                        if isLoading {
                            loadingView
                        } else {
                            heroSection
                            carousels
                        }
                    }
                    .padding(.bottom, 100)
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
                    .font(.system(size: 24, weight: .black))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                Text("STREAM")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
            }
            Spacer()
            Image(systemName: "bell")
                .font(.system(size: 18))
                .foregroundColor(Color(white: 0.6))
                .padding(.trailing, 8)
            Circle()
                .fill(Color(red: 0.9, green: 0.04, blue: 0.05))
                .frame(width: 28, height: 28)
                .overlay(
                    Text("N")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(categories, id: \.1) { name, type in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { selectedCategory = type }
                    } label: {
                        Text(name)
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
            .padding(.bottom, 8)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            Spacer().frame(height: 100)
            ProgressView()
                .tint(.white)
                .scaleEffect(1.3)
            Text("Chargement du catalogue...")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.5))
            Spacer().frame(height: 100)
        }
    }

    @ViewBuilder
    private var heroSection: some View {
        let items = currentHeroList
        if let featured = items.first {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: featured.backdropURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Rectangle().fill(Color(white: 0.1))
                    }
                }
                .frame(height: 440)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color(red: 0.04, green: 0.04, blue: 0.04)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(featured.title)
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        if let rating = featured.rating {
                            Text(String(format: "%.1f", rating))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                        }
                        if let year = featured.year {
                            Text(year)
                                .font(.system(size: 13))
                                .foregroundColor(Color(white: 0.7))
                        }
                        Text(featured.isMovie ? "Film" : "Série")
                            .font(.system(size: 13))
                            .foregroundColor(Color(white: 0.7))
                    }

                    HStack(spacing: 10) {
                        Button { selectedMedia = featured } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14))
                                Text("Lecture")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 11)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }

                        Button {} label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 14))
                                Text("Ma Liste")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 11)
                            .background(Color.white.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
        }
    }

    private var currentHeroList: [NatiMedia] {
        switch selectedCategory {
        case "tv": return trendingSeries
        case "anime": return animes
        default: return trendingMovies
        }
    }

    private var carousels: some View {
        VStack(spacing: 24) {
            if selectedCategory == "movie" || selectedCategory == "anime" {
                carousel(title: "Tendances Films", items: trendingMovies)
                carousel(title: "Action", items: actionMovies)
            }
            if selectedCategory == "tv" || selectedCategory == "movie" {
                carousel(title: "Séries du moment", items: trendingSeries)
            }
            if selectedCategory == "anime" || selectedCategory == "movie" {
                carousel(title: "Animés populaires", items: animes)
            }
            if selectedCategory == "movie" {
                carousel(title: "Toutes les tendances", items: trendingMovies + trendingSeries)
            }
        }
        .padding(.top, 16)
    }

    private func carousel(title: String, items: [NatiMedia]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text("Tout voir")
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.4))
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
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
            VStack(alignment: .leading, spacing: 6) {
                AsyncImage(url: media.posterURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Rectangle().fill(Color(white: 0.12))
                            .overlay(
                                Image(systemName: "film")
                                    .font(.system(size: 24))
                                    .foregroundColor(Color(white: 0.25))
                            )
                    }
                }
                .frame(width: 120, height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(media.title)
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.7))
                    .lineLimit(1)
                    .frame(width: 120, alignment: .leading)
            }
        }
    }

    private func loadContent() async {
        isLoading = true
        async let movies = NatiAPI.shared.fetchTrending(type: "movie")
        async let series = NatiAPI.shared.fetchTrending(type: "tv")
        async let animeResult = NatiAPI.shared.fetchDiscover(type: "tv", genre: 16, lang: "ja")
        async let actionResult = NatiAPI.shared.fetchDiscover(type: "movie", genre: 28)

        do {
            let (m, s, a, act) = try await (movies, series, animeResult, actionResult)
            trendingMovies = m
            trendingSeries = s
            animes = a.results
            actionMovies = act.results
        } catch {
            // Silently handle — show empty state
        }
        isLoading = false
    }
}

import SwiftUI

struct MediaDetailView: View {
    let media: NatiMedia
    @EnvironmentObject var downloadManager: DownloadManager
    @Environment(\.dismiss) private var dismiss
    @State private var isLoadingSources = false
    @State private var sources: [VideoSource] = []
    @State private var selectedSourceIndex: Int?
    @State private var showPlayer = false
    @State private var errorMessage: String?
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var selectedSeason = 1
    @State private var selectedEpisode = 1
    @State private var seasons: [TVSeason] = []
    @State private var isLoadingSeasons = false
    @State private var similarContent: [NatiMedia] = []
    @State private var isLoadingSimilar = false
    @State private var similarMedia: NatiMedia?
    @StateObject private var watchlist = WatchlistManager.shared
    @StateObject private var continueWatching = ContinueWatchingManager.shared

    private var hasNextEpisode: Bool {
        guard !media.isMovie else { return false }
        if selectedEpisode < currentEpisodeCount { return true }
        if let nextSeason = seasons.first(where: { $0.number == selectedSeason + 1 }), nextSeason.episodeCount > 0 {
            return true
        }
        return false
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    backdropSection
                    infoSection
                }
            }

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                    Spacer()
                    Button { shareMedia() } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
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
                    .padding(.bottom, 30)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            if !media.isMovie {
                await loadTVDetails()
                restoreEpisodeFromProgress()
            }
            await loadSimilar()
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let idx = selectedSourceIndex, idx < sources.count {
                let rawURL = sources[idx].url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? sources[idx].url
                if let url = URL(string: sources[idx].url) ?? URL(string: rawURL) {
                PlayerView(
                    videoURL: url,
                    title: playerTitle,
                    media: media,
                    sourceURL: sources[idx].url,
                    season: media.isMovie ? nil : selectedSeason,
                    episode: media.isMovie ? nil : selectedEpisode,
                    hasNextEpisode: hasNextEpisode,
                    onNextEpisode: { advanceToNextEpisode() },
                    onTryNextSource: sources.count > 1 ? { advanceToNextSource() } : nil,
                    onDismiss: { showPlayer = false }
                )
                .environmentObject(downloadManager)
                } else {
                    sourceInvalidView
                }
            } else {
                sourceInvalidView
            }
        }
        .sheet(item: $similarMedia) { item in
            MediaDetailView(media: item)
                .environmentObject(downloadManager)
        }
    }

    private var playerTitle: String {
        if media.isMovie { return media.title }
        return "\(media.title) — S\(selectedSeason) E\(selectedEpisode)"
    }

    private var backdropSection: some View {
        ZStack(alignment: .bottom) {
            AsyncImage(url: media.backdropURL ?? media.posterURL) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(16/9, contentMode: .fit)
                } else {
                    ShimmerView().aspectRatio(16/9, contentMode: .fit)
                }
            }

            LinearGradient(
                colors: [.clear, .black],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: 100)
        }
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(media.title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)

            HStack(spacing: 10) {
                if let rating = media.rating {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 0.9, green: 0.75, blue: 0.1))
                        Text(String(format: "%.1f", rating))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                if let year = media.year {
                    Text(year)
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.5))
                }
                Text(media.isMovie ? "Film" : "Serie")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                if !media.isMovie {
                    Text("S\(selectedSeason) E\(selectedEpisode)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }

            if let genreIds = media.genreIds, !genreIds.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(genreIds.prefix(5), id: \.self) { gid in
                            if let name = Genre.names[gid] {
                                Text(name)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(Color(white: 0.6))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(white: 0.1))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }

            if let wp = continueWatching.getProgress(tmdbId: media.tmdbId) {
                VStack(alignment: .leading, spacing: 4) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color(white: 0.2))
                            Rectangle().fill(Color(red: 0.9, green: 0.04, blue: 0.05))
                                .frame(width: geo.size.width * wp.progress)
                        }
                    }
                    .frame(height: 3)
                    .clipShape(RoundedRectangle(cornerRadius: 2))

                    HStack {
                        Text(wp.remainingText)
                            .font(.system(size: 11))
                            .foregroundColor(Color(white: 0.4))
                        if let epText = wp.episodeText {
                            Text("·").foregroundColor(Color(white: 0.3))
                            Text(epText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color(white: 0.5))
                        }
                    }
                }
            }

            Button { Task { await loadAndPlay() } } label: {
                HStack(spacing: 6) {
                    if isLoadingSources {
                        ProgressView().tint(.black).scaleEffect(0.8)
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 14))
                    }
                    Text(playButtonText)
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .disabled(isLoadingSources)

            HStack(spacing: 8) {
                Button { Task { await loadAndDownload() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.to.line").font(.system(size: 13))
                        Text("Telecharger")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(white: 0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .disabled(isLoadingSources)

                Button {
                    watchlist.toggle(media)
                    haptic()
                    showToastMsg(watchlist.isInList(media.tmdbId) ? "Ajoute a Ma liste" : "Retire de Ma liste")
                } label: {
                    Image(systemName: watchlist.isInList(media.tmdbId) ? "checkmark" : "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 48, height: 44)
                        .background(Color(white: 0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
            }

            HStack(spacing: 20) {
                actionButton(icon: "hand.thumbsup", label: "J'aime") {
                    haptic()
                    showToastMsg("Note enregistree")
                }
                actionButton(icon: "hand.thumbsdown", label: "Pas pour moi") {
                    haptic()
                    showToastMsg("Note enregistree")
                }
                actionButton(icon: "square.and.arrow.up", label: "Partager") {
                    shareMedia()
                }
            }
            .padding(.vertical, 4)

            if let overview = media.overview, !overview.isEmpty {
                Text(overview)
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.55))
                    .lineSpacing(3)
            }

            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 1, green: 0.4, blue: 0.4))
            }

            if !media.isMovie {
                seasonEpisodePicker
            }

            if !sources.isEmpty {
                sourcePicker
            }

            if !similarContent.isEmpty {
                similarSection
            }

            Spacer().frame(height: 50)
        }
        .padding(.horizontal, 16)
    }

    private var playButtonText: String {
        if isLoadingSources { return "Recherche..." }
        if let wp = continueWatching.getProgress(tmdbId: media.tmdbId), wp.progress > 0.02 {
            if let epText = wp.episodeText {
                return "Reprendre \(epText)"
            }
            return "Reprendre"
        }
        return "Lecture"
    }

    private func actionButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.white)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundColor(Color(white: 0.5))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var currentEpisodeCount: Int {
        seasons.first(where: { $0.number == selectedSeason })?.episodeCount ?? 1
    }

    private var seasonEpisodePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Saisons et episodes")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                if isLoadingSeasons {
                    ProgressView().tint(Color(white: 0.3)).scaleEffect(0.6)
                }
            }
            .padding(.top, 6)

            if seasons.isEmpty && !isLoadingSeasons {
                Text("Aucune saison disponible")
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.4))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasons, id: \.number) { season in
                            Button {
                                selectedSeason = season.number
                                selectedEpisode = 1
                                sources = []
                                errorMessage = nil
                            } label: {
                                VStack(spacing: 2) {
                                    Text("S\(season.number)")
                                        .font(.system(size: 13, weight: selectedSeason == season.number ? .bold : .medium))
                                    Text("\(season.episodeCount) ep")
                                        .font(.system(size: 9))
                                        .foregroundColor(selectedSeason == season.number ? .black.opacity(0.6) : Color(white: 0.4))
                                }
                                .foregroundColor(selectedSeason == season.number ? .black : .white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(selectedSeason == season.number ? Color.white : Color(white: 0.1))
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                LazyVStack(spacing: 0) {
                    ForEach(1...max(1, currentEpisodeCount), id: \.self) { ep in
                        Button {
                            selectedEpisode = ep
                            sources = []
                            errorMessage = nil
                            Task { await loadAndPlay() }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    AsyncImage(url: media.backdropURL ?? media.posterURL) { phase in
                                        if let image = phase.image {
                                            image.resizable().aspectRatio(16/9, contentMode: .fill)
                                        } else {
                                            Rectangle().fill(Color(white: 0.08))
                                        }
                                    }
                                    .frame(width: 110, height: 62)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))

                                    Image(systemName: "play.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(.white)
                                        .shadow(color: .black.opacity(0.6), radius: 3)

                                    VStack {
                                        Spacer()
                                        HStack {
                                            Spacer()
                                            Text("E\(ep)")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(Color.black.opacity(0.7))
                                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                                .padding(4)
                                        }
                                    }
                                    .frame(width: 110, height: 62)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Episode \(ep)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                    Text("Saison \(selectedSeason)")
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(white: 0.4))
                                    if let wp = continueWatching.getProgress(tmdbId: media.tmdbId),
                                       wp.season == selectedSeason, wp.episode == ep, wp.progress > 0.02 {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Rectangle().fill(Color(white: 0.2))
                                                Rectangle().fill(Color(red: 0.9, green: 0.04, blue: 0.05))
                                                    .frame(width: geo.size.width * wp.progress)
                                            }
                                        }
                                        .frame(height: 2)
                                        .clipShape(RoundedRectangle(cornerRadius: 1))
                                    }
                                }

                                Spacer()

                                if selectedEpisode == ep {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)

                        if ep < currentEpisodeCount {
                            Divider().background(Color(white: 0.1))
                        }
                    }
                }
            }
        }
    }

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Sources disponibles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Text("(\(sources.count))")
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.4))
            }
            .padding(.top, 4)

            ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
                HStack(spacing: 0) {
                    Button {
                        selectedSourceIndex = index
                        showPlayer = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(index == 0 ? Color(red: 0.9, green: 0.04, blue: 0.05) : Color(white: 0.5))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.host.isEmpty ? (source.title.isEmpty ? "Source \(index + 1)" : source.title) : source.host)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                HStack(spacing: 6) {
                                    if !source.quality.isEmpty {
                                        let is4K = source.quality.uppercased().contains("4K") || source.quality.contains("2160")
                                        let is1080 = source.quality.contains("1080")
                                        Text(source.quality)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(is4K ? .black : .white)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(
                                                is4K ? Color(red: 1, green: 0.84, blue: 0) :
                                                is1080 ? Color(red: 0.9, green: 0.04, blue: 0.05).opacity(0.5) :
                                                Color(white: 0.15)
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                    }
                                    if !source.language.isEmpty {
                                        Text(source.language.uppercased())
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(Color(white: 0.5))
                                    }
                                }
                            }

                            Spacer()

                            if index == 0 {
                                Text("Recommande")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color(red: 0.9, green: 0.04, blue: 0.05).opacity(0.8))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let url = URL(string: source.url) {
                            let type: ContentType = media.isMovie ? .film : .serie
                            let dlTitle = media.isMovie ? media.title : "\(media.title) S\(selectedSeason)E\(selectedEpisode)"
                            downloadManager.startDownload(url: url, title: dlTitle, type: type)
                            haptic()
                            showToastMsg("Telechargement lance (\(source.host.isEmpty ? "Source \(index + 1)" : source.host))")
                        }
                    } label: {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 14))
                            .foregroundColor(Color(white: 0.5))
                            .padding(8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(Color(white: 0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var similarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Titres similaires")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .padding(.top, 8)

            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ], spacing: 8) {
                ForEach(similarContent) { item in
                    Button { similarMedia = item } label: {
                        VStack(spacing: 3) {
                            ZStack(alignment: .topTrailing) {
                                AsyncImage(url: item.posterURL) { phase in
                                    if let image = phase.image {
                                        image.resizable().aspectRatio(2/3, contentMode: .fill)
                                    } else {
                                        ShimmerView()
                                    }
                                }
                                .aspectRatio(2/3, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                if let r = item.rating, r > 0 {
                                    HStack(spacing: 2) {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 7))
                                            .foregroundColor(Color(red: 0.9, green: 0.75, blue: 0.1))
                                        Text(String(format: "%.1f", r))
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.7))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .padding(3)
                                }
                            }

                            Text(item.title)
                                .font(.system(size: 10))
                                .foregroundColor(Color(white: 0.4))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func restoreEpisodeFromProgress() {
        if let wp = continueWatching.getProgress(tmdbId: media.tmdbId) {
            if let s = wp.season, let e = wp.episode {
                if seasons.contains(where: { $0.number == s }) {
                    selectedSeason = s
                    selectedEpisode = e
                }
            }
        }
    }

    private var sourceInvalidView: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
            Text("Source invalide")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Button { showPlayer = false } label: {
                Text("Retour")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 10)
                    .background(Color.white)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private func advanceToNextEpisode() {
        showPlayer = false
        let prevSeason = selectedSeason
        let prevEpisode = selectedEpisode
        if selectedEpisode < currentEpisodeCount {
            selectedEpisode += 1
        } else if let nextSeason = seasons.first(where: { $0.number == selectedSeason + 1 }) {
            selectedSeason = nextSeason.number
            selectedEpisode = 1
        } else {
            return
        }
        ContinueWatchingManager.shared.markEpisodeComplete(
            media: media,
            season: prevSeason,
            episode: prevEpisode,
            nextSeason: selectedSeason,
            nextEpisode: selectedEpisode,
            sourceURL: sources.first?.url ?? ""
        )
        sources = []
        errorMessage = nil
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            await loadAndPlay()
        }
    }

    private func advanceToNextSource() {
        showPlayer = false
        guard let currentIdx = selectedSourceIndex, currentIdx + 1 < sources.count else {
            showToastMsg("Aucune autre source disponible")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            selectedSourceIndex = currentIdx + 1
            showPlayer = true
        }
    }

    private func ensureSources() async -> Bool {
        if !sources.isEmpty { return true }
        isLoadingSources = true
        errorMessage = nil

        let type = media.isMovie ? "movie" : "tv"
        let season = media.isMovie ? nil : selectedSeason
        let episode = media.isMovie ? nil : selectedEpisode

        async let natiReq = { () -> [VideoSource] in
            (try? await NatiAPI.shared.fetchVideoSources(
                tmdbId: media.tmdbId, type: type,
                season: season, episode: episode
            )) ?? []
        }()

        async let metaflixReq = { () -> VideoSource? in
            guard let url = try? await MetaflixAPI.shared.fetchStreamURL(
                tmdbId: media.tmdbId, type: type,
                season: season, episode: episode
            ) else { return nil }
            return VideoSource(
                url: url.absoluteString, type: "mp4",
                host: "Metaflix", title: "Metaflix Direct",
                quality: "HD", language: "Multi"
            )
        }()

        let natiSources = await natiReq
        let metaflixSource = await metaflixReq

        var allSources: [VideoSource] = []
        if let mf = metaflixSource {
            allSources.append(mf)
        }
        for s in natiSources {
            if !allSources.contains(where: { $0.url == s.url }) {
                allSources.append(s)
            }
        }

        sources = allSources
        if sources.isEmpty {
            errorMessage = "Aucune source disponible"
        }
        isLoadingSources = false
        return !sources.isEmpty
    }

    private func loadAndPlay() async {
        if await ensureSources() {
            selectedSourceIndex = 0
            showPlayer = true
        }
    }

    private func loadAndDownload() async {
        if await ensureSources(),
           let first = sources.first,
           let url = URL(string: first.url) {
            let type: ContentType = media.isMovie ? .film : .serie
            let dlTitle = media.isMovie ? media.title : "\(media.title) S\(selectedSeason)E\(selectedEpisode)"
            downloadManager.startDownload(url: url, title: dlTitle, type: type)
            haptic()
            showToastMsg("Telechargement lance")
        }
    }

    private func shareMedia() {
        let text = "Regarde \"\(media.title)\" sur NatiStream !"
        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(av, animated: true)
        }
    }

    private func loadTVDetails() async {
        guard seasons.isEmpty else { return }
        isLoadingSeasons = true
        if let details = try? await NatiAPI.shared.fetchTVDetails(tmdbId: media.tmdbId) {
            if let s = details.seasons, !s.isEmpty {
                seasons = s.filter { $0.number > 0 }
                if let first = seasons.first {
                    selectedSeason = first.number
                }
            }
        }
        if seasons.isEmpty {
            seasons = [TVSeason(number: 1, name: nil, episodeCount: 12, year: nil)]
        }
        isLoadingSeasons = false
    }

    private func loadSimilar() async {
        guard similarContent.isEmpty else { return }
        isLoadingSimilar = true
        if let items = try? await NatiAPI.shared.fetchSimilar(tmdbId: media.tmdbId, type: media.isMovie ? "movie" : "tv") {
            similarContent = items
        }
        isLoadingSimilar = false
    }

    private func haptic() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func showToastMsg(_ msg: String) {
        toastMessage = msg
        withAnimation(.easeInOut(duration: 0.3)) { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(.easeInOut(duration: 0.3)) { showToast = false }
        }
    }
}

extension Notification.Name {
    static let openMedia = Notification.Name("openMedia")
}

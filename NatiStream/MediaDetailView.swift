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

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView {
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
                        Text("Enregistrement lance")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.12))
                    .clipShape(Capsule())
                    .padding(.bottom, 30)
                }
                .transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let idx = selectedSourceIndex, idx < sources.count,
               let url = URL(string: sources[idx].url) {
                PlayerView(videoURL: url, title: media.title, onDismiss: { showPlayer = false })
                    .environmentObject(downloadManager)
            }
        }
    }

    private var backdropSection: some View {
        ZStack(alignment: .bottom) {
            AsyncImage(url: media.backdropURL ?? media.posterURL) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(16/9, contentMode: .fit)
                } else {
                    Rectangle().fill(Color(white: 0.08))
                        .aspectRatio(16/9, contentMode: .fit)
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
                Text("1080p")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color(red: 0.9, green: 0.04, blue: 0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }

            // Lecture button
            Button { Task { await loadAndPlay() } } label: {
                HStack(spacing: 6) {
                    if isLoadingSources {
                        ProgressView().tint(.black).scaleEffect(0.8)
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 14))
                    }
                    Text(isLoadingSources ? "Recherche..." : "Lecture")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .disabled(isLoadingSources)

            // Download button
            Button { Task { await loadAndDownload() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.to.line").font(.system(size: 14))
                    Text("Enregistrer")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }

            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 1, green: 0.4, blue: 0.4))
            }

            // Source picker
            if sources.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Sources disponibles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.top, 4)

                    ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
                        Button {
                            selectedSourceIndex = index
                            showPlayer = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(index == 0 ? Color(red: 0.9, green: 0.04, blue: 0.05) : Color(white: 0.5))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Source \(index + 1)")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                    Text("\(source.host) · \(source.type.uppercased())")
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(white: 0.4))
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
                            .padding(10)
                            .background(Color(white: 0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let overview = media.overview, !overview.isEmpty {
                Text(overview)
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.55))
                    .lineSpacing(3)
                    .padding(.top, 6)
            }

            Spacer().frame(height: 50)
        }
        .padding(.horizontal, 16)
    }

    private func ensureSources() async -> Bool {
        if !sources.isEmpty { return true }
        isLoadingSources = true
        errorMessage = nil
        do {
            let fetched = try await NatiAPI.shared.fetchVideoSources(
                tmdbId: media.tmdbId,
                type: media.isMovie ? "movie" : "tv",
                season: media.isMovie ? nil : 1,
                episode: media.isMovie ? nil : 1
            )
            sources = fetched
            if sources.isEmpty {
                errorMessage = "Aucune source trouvee"
            }
        } catch {
            errorMessage = "Erreur reseau"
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
            downloadManager.startDownload(url: url, title: media.title, type: type)
            withAnimation { showToast = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation { showToast = false }
            }
        }
    }
}

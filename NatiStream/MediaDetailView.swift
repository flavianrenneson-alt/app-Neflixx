import SwiftUI

struct MediaDetailView: View {
    let media: NatiMedia
    @EnvironmentObject var downloadManager: DownloadManager
    @Environment(\.dismiss) private var dismiss
    @State private var isLoadingSources = false
    @State private var videoURL: URL?
    @State private var showPlayer = false
    @State private var errorMessage: String?
    @State private var showToast = false

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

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
                            .font(.system(size: 15, weight: .bold))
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
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Enregistrement lance")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color(white: 0.15))
                    .clipShape(Capsule())
                    .padding(.bottom, 40)
                }
                .transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let videoURL = videoURL {
                PlayerView(videoURL: videoURL, title: media.title, onDismiss: { showPlayer = false })
                    .environmentObject(downloadManager)
            }
        }
    }

    private var backdropSection: some View {
        ZStack(alignment: .bottom) {
            AsyncImage(url: media.backdropURL ?? media.posterURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Rectangle().fill(Color(white: 0.1))
                }
            }
            .frame(height: 300)
            .clipped()

            LinearGradient(
                colors: [.clear, Color(red: 0.04, green: 0.04, blue: 0.04)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 150)
        }
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(media.title)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)

            HStack(spacing: 12) {
                if let rating = media.rating {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color(red: 0.9, green: 0.75, blue: 0.1))
                        Text(String(format: "%.1f", rating))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                if let year = media.year {
                    Text(year)
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.6))
                }
                Text(media.isMovie ? "Film" : "Série")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.15))
                    .clipShape(Capsule())

                Text("1080p")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(red: 0.9, green: 0.04, blue: 0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }

            Button { Task { await playVideo() } } label: {
                HStack {
                    if isLoadingSources {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.system(size: 16))
                    }
                    Text(isLoadingSources ? "Recherche de source..." : "Lecture")
                        .font(.system(size: 16, weight: .bold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .disabled(isLoadingSources)

            Button { Task { await downloadVideo() } } label: {
                HStack {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 15))
                    Text("Enregistrer")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color(white: 0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            if let error = errorMessage {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(Color(red: 1, green: 0.4, blue: 0.4))
            }

            if let overview = media.overview, !overview.isEmpty {
                Text(overview)
                    .font(.system(size: 14))
                    .foregroundColor(Color(white: 0.65))
                    .lineSpacing(4)
                    .padding(.top, 4)
            }

            Spacer().frame(height: 60)
        }
        .padding(.horizontal, 16)
    }

    private func fetchSource() async -> URL? {
        if let cached = videoURL { return cached }
        isLoadingSources = true
        errorMessage = nil
        do {
            let sources = try await NatiAPI.shared.fetchVideoSources(
                tmdbId: media.tmdbId,
                type: media.isMovie ? "movie" : "tv",
                season: media.isMovie ? nil : 1,
                episode: media.isMovie ? nil : 1
            )
            if let best = sources.first(where: { $0.type == "hls" }) ?? sources.first,
               let url = URL(string: best.url) {
                videoURL = url
                isLoadingSources = false
                return url
            }
            errorMessage = "Aucune source disponible"
        } catch {
            errorMessage = "Erreur: \(error.localizedDescription)"
        }
        isLoadingSources = false
        return nil
    }

    private func playVideo() async {
        if let url = await fetchSource() {
            videoURL = url
            showPlayer = true
        }
    }

    private func downloadVideo() async {
        if let url = await fetchSource() {
            let type: ContentType = media.isMovie ? .film : .serie
            downloadManager.startDownload(url: url, title: media.title, type: type)
            withAnimation { showToast = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation { showToast = false }
            }
        }
    }
}

import SwiftUI
import AVKit

struct DownloadsView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var playingURL: URL?
    @State private var showPlayer = false
    @State private var editMode = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("Téléchargements")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()

                    if !downloadManager.completedDownloads.isEmpty {
                        Button(editMode ? "OK" : "Modifier") {
                            withAnimation { editMode.toggle() }
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(editMode ? .red : Color(white: 0.6))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                if downloadManager.downloads.isEmpty && downloadManager.completedDownloads.isEmpty {
                    emptyState
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            // Téléchargements en cours
                            ForEach(activeDownloads) { item in
                                activeRow(item)
                            }

                            // Stockage utilisé
                            if !downloadManager.completedDownloads.isEmpty {
                                storageBar
                            }

                            // Téléchargements terminés
                            ForEach(downloadManager.completedDownloads) { media in
                                completedRow(media)
                            }
                        }
                        .padding(.bottom, 100)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let url = playingURL {
                LocalVideoPlayer(url: url, onDismiss: { showPlayer = false })
            }
        }
    }

    private var activeDownloads: [DownloadManager.DownloadItem] {
        downloadManager.downloads.filter { !$0.isCompleted }
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color(white: 0.08))
                    .frame(width: 100, height: 100)

                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 44, weight: .thin))
                    .foregroundColor(Color(white: 0.3))
            }

            Text("Aucun téléchargement")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)

            Text("Les films et séries téléchargés\napparaîtront ici pour une lecture hors-ligne")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.4))
                .multilineTextAlignment(.center)
                .lineSpacing(2)

            Spacer()
            Spacer()
        }
    }

    private var storageBar: some View {
        let totalSize = downloadManager.completedDownloads.reduce(Int64(0)) { $0 + $1.fileSize }
        let count = downloadManager.completedDownloads.count

        return VStack(spacing: 6) {
            HStack {
                Text("\(count) vidéo\(count > 1 ? "s" : "")")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(white: 0.5))
                Spacer()
                Text(downloadManager.formattedSize(totalSize))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(white: 0.5))
            }

            // Barre de stockage
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(white: 0.15))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            LinearGradient(
                                colors: [Color.red.opacity(0.8), Color.red],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(width: min(geo.size.width, geo.size.width * storageRatio(totalSize)))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func storageRatio(_ used: Int64) -> CGFloat {
        let total: Int64 = 64 * 1024 * 1024 * 1024 // assume 64 GB
        return CGFloat(used) / CGFloat(total)
    }

    private func activeRow(_ item: DownloadManager.DownloadItem) -> some View {
        HStack(spacing: 14) {
            // Thumbnail placeholder avec progression circulaire
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.1))
                    .frame(width: 110, height: 64)

                if let error = item.error {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.red.opacity(0.8))
                        .font(.system(size: 20))
                } else {
                    ZStack {
                        Circle()
                            .stroke(Color(white: 0.2), lineWidth: 3)
                            .frame(width: 32, height: 32)
                        Circle()
                            .trim(from: 0, to: item.progress)
                            .stroke(Color.red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .frame(width: 32, height: 32)
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(item.progress * 100))")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(2)

                if let error = item.error {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundColor(.red.opacity(0.8))
                        .lineLimit(1)
                } else {
                    Text("Téléchargement en cours…")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
            }

            Spacer()

            Button(action: { downloadManager.cancelDownload(id: item.id) }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(white: 0.4))
                    .frame(width: 32, height: 32)
                    .background(Color(white: 0.1))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func completedRow(_ media: DownloadedMedia) -> some View {
        HStack(spacing: 14) {
            // Thumbnail
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.1))
                    .frame(width: 110, height: 64)

                Image(systemName: "play.fill")
                    .foregroundColor(.white)
                    .font(.system(size: 22))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(media.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(2)

                Text(downloadManager.formattedSize(media.fileSize))
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.4))
            }

            Spacer()

            if editMode {
                Button(action: {
                    withAnimation { downloadManager.deleteDownload(media) }
                }) {
                    Image(systemName: "trash")
                        .foregroundColor(.red.opacity(0.8))
                        .font(.system(size: 16))
                }
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(white: 0.3))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            if !editMode {
                playingURL = URL(fileURLWithPath: media.localPath)
                showPlayer = true
            }
        }
    }
}

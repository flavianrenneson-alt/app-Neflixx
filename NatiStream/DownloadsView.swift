import SwiftUI
import AVKit

struct DownloadsView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var playingMedia: DownloadedMedia?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("Téléchargements")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                storageBar

                if downloadManager.activeDownloads.isEmpty && downloadManager.completedMedia.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if !downloadManager.activeDownloads.isEmpty {
                                sectionHeader("En cours")
                                ForEach(downloadManager.activeDownloads) { dl in
                                    activeRow(dl)
                                }
                            }

                            if !downloadManager.completedMedia.isEmpty {
                                sectionHeader("Terminés")
                                ForEach(downloadManager.completedMedia) { media in
                                    completedRow(media)
                                }
                            }
                        }
                    }
                }
            }
        }
        .fullScreenCover(item: $playingMedia) { media in
            let url = downloadManager.localURL(for: media)
            PlayerView(videoURL: url, title: media.title, onDismiss: { playingMedia = nil })
                .environmentObject(downloadManager)
        }
    }

    private var storageBar: some View {
        let used = downloadManager.totalStorageUsed
        let label = ByteCountFormatter.string(fromByteCount: used, countStyle: .file)
        return HStack(spacing: 8) {
            Image(systemName: "internaldrive")
                .foregroundColor(Color(white: 0.5))
                .font(.system(size: 13))
            Text("\(label) utilisés")
                .font(.system(size: 13))
                .foregroundColor(Color(white: 0.5))
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 50))
                .foregroundColor(Color(white: 0.2))
            Text("Aucun téléchargement")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Color(white: 0.4))
            Text("Les films et séries téléchargés\napparaîtront ici")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.3))
                .multilineTextAlignment(.center)
            Spacer()
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(white: 0.5))
                .textCase(.uppercase)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
    }

    private func activeRow(_ dl: ActiveDownload) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color(white: 0.2), lineWidth: 3)
                    .frame(width: 40, height: 40)
                Circle()
                    .trim(from: 0, to: CGFloat(dl.progress))
                    .stroke(Color.red, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 40, height: 40)
                    .rotationEffect(.degrees(-90))
                Text("\(Int(dl.progress * 100))%")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(dl.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(dl.type.rawValue)
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.5))
            }

            Spacer()

            Button {
                downloadManager.cancelDownload(id: dl.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(white: 0.4))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func completedRow(_ media: DownloadedMedia) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "film")
                .font(.system(size: 20))
                .foregroundColor(.red)
                .frame(width: 40, height: 40)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(media.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(media.type.rawValue)
                    Text("·")
                    Text(ByteCountFormatter.string(fromByteCount: media.fileSize, countStyle: .file))
                }
                .font(.system(size: 12))
                .foregroundColor(Color(white: 0.5))
            }

            Spacer()

            Button { playingMedia = media } label: {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }

            Button { downloadManager.deleteMedia(media) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 16))
                    .foregroundColor(Color(white: 0.4))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

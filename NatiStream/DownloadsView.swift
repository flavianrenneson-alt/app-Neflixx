import SwiftUI
import AVKit

struct DownloadsView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var playingMedia: DownloadedMedia?
    @State private var showDeleteAll = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 0) {
                        Text("NATI")
                            .font(.system(size: 20, weight: .black))
                            .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        Text("STREAM")
                            .font(.system(size: 20, weight: .light))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    Spacer()
                    if !downloadManager.completedMedia.isEmpty {
                        Button { showDeleteAll = true } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 14))
                                .foregroundColor(Color(white: 0.4))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                storageBar

                if downloadManager.activeDownloads.isEmpty && downloadManager.completedMedia.isEmpty {
                    emptyState
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            if !downloadManager.activeDownloads.isEmpty {
                                sectionHeader("En cours (\(downloadManager.activeDownloads.count))")
                                ForEach(downloadManager.activeDownloads) { dl in
                                    activeRow(dl)
                                }
                            }

                            if !downloadManager.completedMedia.isEmpty {
                                sectionHeader("Termines (\(downloadManager.completedMedia.count))")
                                ForEach(downloadManager.completedMedia) { media in
                                    completedRow(media)
                                }
                            }
                        }
                        .padding(.bottom, 90)
                    }
                }
            }
        }
        .alert("Tout supprimer ?", isPresented: $showDeleteAll) {
            Button("Annuler", role: .cancel) {}
            Button("Supprimer", role: .destructive) {
                for media in downloadManager.completedMedia {
                    downloadManager.deleteMedia(media)
                }
            }
        } message: {
            Text("Supprimer tous les telechargements ?")
        }
        .fullScreenCover(item: $playingMedia) { media in
            let url = downloadManager.localURL(for: media)
            PlayerView(videoURL: url, title: media.title, onDismiss: {
                playingMedia = nil
            })
            .environmentObject(downloadManager)
            .onAppear {
                downloadManager.objectWillChange.send()
            }
        }
        .onChange(of: downloadManager.completedMedia.count) { _ in
            downloadManager.objectWillChange.send()
        }
    }

    private var storageBar: some View {
        let used = downloadManager.totalStorageUsed
        let label = ByteCountFormatter.string(fromByteCount: used, countStyle: .file)
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "internaldrive")
                    .foregroundColor(Color(white: 0.5))
                    .font(.system(size: 13))
                Text("\(label) utilises")
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.5))
                Spacer()
                Text("\(downloadManager.completedMedia.count) fichiers")
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.3))
            }

            if used > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(white: 0.1))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(red: 0.9, green: 0.04, blue: 0.05))
                            .frame(width: min(geo.size.width, geo.size.width * CGFloat(used) / CGFloat(max(1, used + 500_000_000))))
                    }
                }
                .frame(height: 3)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 50))
                .foregroundColor(Color(white: 0.15))
            Text("Aucun telechargement")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Color(white: 0.4))
            Text("Les films et series telecharges\napparaitront ici")
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.3))
                .multilineTextAlignment(.center)
            Spacer()
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(white: 0.4))
                .textCase(.uppercase)
                .tracking(0.3)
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
                    .stroke(Color(white: 0.15), lineWidth: 3)
                    .frame(width: 44, height: 44)
                Circle()
                    .trim(from: 0, to: CGFloat(dl.progress))
                    .stroke(Color(red: 0.9, green: 0.04, blue: 0.05), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 44, height: 44)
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
                Text(dl.sizeText)
                    .font(.system(size: 11))
                    .foregroundColor(Color(white: 0.4))
                if !dl.speedText.isEmpty {
                    Text(dl.speedText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                }
            }

            Spacer()

            Button {
                downloadManager.cancelDownload(id: dl.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(white: 0.3))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func completedRow(_ media: DownloadedMedia) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.08))
                    .frame(width: 60, height: 44)
                Image(systemName: "play.fill")
                    .font(.system(size: 16))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
            }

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

            Button { downloadManager.deleteMedia(media) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 16))
                    .foregroundColor(Color(white: 0.3))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { playingMedia = media }
    }
}

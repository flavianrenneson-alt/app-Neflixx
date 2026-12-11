import SwiftUI
import AVKit

struct DownloadsView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var playingMedia: DownloadedMedia?
    @State private var showDeleteAll = false
    @State private var sortOrder = "date"
    @State private var justFinished: DownloadedMedia?

    private var sortedCompletedMedia: [DownloadedMedia] {
        switch sortOrder {
        case "size":
            return downloadManager.completedMedia.sorted { $0.fileSize > $1.fileSize }
        case "name":
            return downloadManager.completedMedia.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        default:
            return downloadManager.completedMedia.sorted { $0.downloadDate > $1.downloadDate }
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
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

                            if !downloadManager.downloadQueue.isEmpty {
                                sectionHeader("File d'attente (\(downloadManager.downloadQueue.count))")
                                ForEach(downloadManager.downloadQueue) { queued in
                                    queueRow(queued)
                                }
                            }

                            if !sortedCompletedMedia.isEmpty {
                                sectionHeader("Termines (\(sortedCompletedMedia.count))")
                                ForEach(sortedCompletedMedia) { media in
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
            PlayerView(videoURL: url, title: media.title, onDismiss: { playingMedia = nil })
                .environmentObject(downloadManager)
        }
        .onChange(of: downloadManager.lastCompletedId) { newId in
            guard let newId = newId,
                  let media = downloadManager.completedMedia.first(where: { $0.id == newId }) else { return }
            justFinished = media
        }
        .alert("Telechargement termine", isPresented: Binding(
            get: { justFinished != nil },
            set: { if !$0 { justFinished = nil } }
        )) {
            if let media = justFinished {
                Button("Regarder") {
                    let m = media
                    justFinished = nil
                    playingMedia = m
                }
                Button("Plus tard", role: .cancel) {
                    justFinished = nil
                }
            }
        } message: {
            if let media = justFinished {
                Text("\(media.title) est pret a etre regarde !")
            }
        }
        .alert("Erreur", isPresented: Binding(
            get: { downloadManager.lastError != nil },
            set: { if !$0 { downloadManager.lastError = nil } }
        )) {
            Button("OK") { downloadManager.lastError = nil }
        } message: {
            Text(downloadManager.lastError ?? "")
        }
    }

    private var headerBar: some View {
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
                Menu {
                    Section("Trier par") {
                        Button {
                            sortOrder = "date"
                        } label: {
                            Label("Date", systemImage: sortOrder == "date" ? "checkmark" : "calendar")
                        }
                        Button {
                            sortOrder = "size"
                        } label: {
                            Label("Taille", systemImage: sortOrder == "size" ? "checkmark" : "externaldrive")
                        }
                        Button {
                            sortOrder = "name"
                        } label: {
                            Label("Nom", systemImage: sortOrder == "name" ? "checkmark" : "textformat")
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.4))
                        .padding(6)
                }

                Button { showDeleteAll = true } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundColor(Color(white: 0.4))
                        .padding(6)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var storageBar: some View {
        let used = downloadManager.totalStorageUsed
        let label = ByteCountFormatter.string(fromByteCount: used, countStyle: .file)
        let estimatedTotal: Int64 = 64_000_000_000
        let pct = used > 0 ? min(Double(used) / Double(estimatedTotal), 1.0) : 0

        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "internaldrive")
                    .foregroundColor(Color(white: 0.5))
                    .font(.system(size: 13))
                Text("\(label) utilises")
                    .font(.system(size: 13))
                    .foregroundColor(Color(white: 0.5))
                Spacer()
                if used > 0 {
                    Text(String(format: "%.1f%%", pct * 100))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color(white: 0.3))
                }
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
                            .fill(
                                pct > 0.8
                                    ? Color(red: 0.9, green: 0.04, blue: 0.05)
                                    : Color(red: 0.27, green: 0.83, blue: 0.42)
                            )
                            .frame(width: max(2, geo.size.width * CGFloat(pct)))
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
            ZStack {
                Circle()
                    .fill(Color(white: 0.06))
                    .frame(width: 100, height: 100)
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 50))
                    .foregroundColor(Color(white: 0.15))
            }
            Text("Aucun telechargement")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Color(white: 0.4))
            Text("Telechargez des films et series\npour les regarder hors-ligne")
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
                    .stroke(
                        dl.isPaused ? Color.orange :
                        dl.isConverting ? Color.blue :
                        Color(red: 0.9, green: 0.04, blue: 0.05),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .frame(width: 44, height: 44)
                    .rotationEffect(.degrees(-90))
                if dl.isConverting {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.blue)
                } else if dl.isPaused {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.orange)
                } else {
                    Text("\(Int(dl.progress * 100))%")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(dl.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(dl.sizeText)
                    .font(.system(size: 11))
                    .foregroundColor(Color(white: 0.4))
                HStack(spacing: 8) {
                    if !dl.speedText.isEmpty {
                        Text(dl.speedText)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(
                                dl.isPaused ? .orange :
                                dl.isConverting ? .blue :
                                Color(red: 0.27, green: 0.83, blue: 0.42)
                            )
                    }
                    if !dl.etaText.isEmpty {
                        Text(dl.etaText)
                            .font(.system(size: 10))
                            .foregroundColor(Color(white: 0.3))
                    }
                }
            }

            Spacer()

            if !dl.isConverting {
                Button {
                    if dl.isPaused {
                        downloadManager.resumeDownload(id: dl.id)
                    } else {
                        downloadManager.pauseDownload(id: dl.id)
                    }
                } label: {
                    Image(systemName: dl.isPaused ? "play.circle.fill" : "pause.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(dl.isPaused ? Color(red: 0.27, green: 0.83, blue: 0.42) : Color(white: 0.4))
                }
            }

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
        Button { playingMedia = media } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(white: 0.08))
                        .frame(width: 60, height: 44)
                    Image(systemName: media.type == .film ? "film" : "tv")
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
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color(white: 0.5))
                        Text("·")
                            .foregroundColor(Color(white: 0.3))
                        Text(ByteCountFormatter.string(fromByteCount: media.fileSize, countStyle: .file))
                            .font(.system(size: 11))
                            .foregroundColor(Color(white: 0.5))
                    }
                    Text(relativeDate(media.downloadDate))
                        .font(.system(size: 10))
                        .foregroundColor(Color(white: 0.3))
                }

                Spacer()

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                playingMedia = media
            } label: {
                Label("Lire", systemImage: "play.fill")
            }

            Button {
                shareFile(media)
            } label: {
                Label("Partager", systemImage: "square.and.arrow.up")
            }

            Button(role: .destructive) {
                downloadManager.deleteMedia(media)
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
    }

    private func shareFile(_ media: DownloadedMedia) {
        let url = downloadManager.localURL(for: media)
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            if let popover = av.popoverPresentationController {
                popover.sourceView = root.view
                popover.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            root.present(av, animated: true)
        }
    }

    private func queueRow(_ queued: DownloadManager.QueuedDownload) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color(white: 0.15), lineWidth: 3)
                    .frame(width: 44, height: 44)
                Image(systemName: "clock")
                    .font(.system(size: 16))
                    .foregroundColor(Color(white: 0.3))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(queued.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("En attente")
                    .font(.system(size: 11))
                    .foregroundColor(Color(white: 0.4))
            }

            Spacer()

            Button {
                downloadManager.removeFromQueue(id: queued.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(white: 0.3))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

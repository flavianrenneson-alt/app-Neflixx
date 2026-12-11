import SwiftUI
import UniformTypeIdentifiers

struct NatiStreamExport: Codable {
    let version: String
    let exportDate: Date
    let continueWatching: [WatchProgress]
    let watchlist: [WatchlistItem]
    var watchHistory: [WatchHistoryItem]?
}

struct ProfileView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @StateObject private var watchlist = WatchlistManager.shared
    @StateObject private var continueWatching = ContinueWatchingManager.shared
    @StateObject private var watchHistory = WatchHistoryManager.shared
    @AppStorage("autoplay_enabled") private var autoplayEnabled = true
    @AppStorage("wifi_only_downloads") private var wifiOnlyDownloads = false
    @AppStorage("notifications_enabled") private var notificationsEnabled = true
    @AppStorage("max_quality") private var maxQuality = "1080p"
    @AppStorage("subtitle_language") private var subtitleLanguage = "Francais"
    @AppStorage("auto_next_episode") private var autoNextEpisode = true
    @AppStorage("auto_next_delay") private var autoNextDelay = 30
    @AppStorage("data_saver") private var dataSaver = false
    @AppStorage("metaflix_enabled") private var metaflixEnabled = true
    @State private var showClearAlert = false
    @State private var showClearWatchlistAlert = false
    @State private var showClearHistoryAlert = false
    @State private var showHistory = false
    @State private var showAbout = false
    @State private var showExportDone = false
    @State private var showImporter = false
    @State private var importMessage = ""
    @State private var showImportAlert = false
    @State private var cacheVersion = 0

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    avatarSection
                    statsSection
                    playbackSection
                    downloadSection
                    dataSection
                    aboutSection
                    versionLabel
                }
                .padding(.top, 20)
                .padding(.bottom, 100)
            }
        }
        .alert("Effacer l'historique", isPresented: $showClearAlert) {
            Button("Annuler", role: .cancel) {}
            Button("Effacer", role: .destructive) {
                continueWatching.clear()
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        } message: {
            Text("Supprimer tout l'historique de lecture ?")
        }
        .alert("Vider Ma liste", isPresented: $showClearWatchlistAlert) {
            Button("Annuler", role: .cancel) {}
            Button("Vider", role: .destructive) {
                for item in watchlist.items {
                    let media = NatiMedia(
                        tmdbId: item.tmdbId, title: item.title, originalTitle: nil,
                        year: nil, releaseDate: nil, overview: nil, rating: nil,
                        poster: item.poster, backdrop: nil, type: item.type, genreIds: nil
                    )
                    watchlist.toggle(media)
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        } message: {
            Text("Supprimer tous les titres de Ma liste ?")
        }
        .alert("Effacer l'historique de visionnage", isPresented: $showClearHistoryAlert) {
            Button("Annuler", role: .cancel) {}
            Button("Effacer", role: .destructive) {
                watchHistory.clear()
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        } message: {
            Text("Supprimer tout l'historique de visionnage ?")
        }
        .sheet(isPresented: $showHistory) { watchHistoryView }
        .sheet(isPresented: $showAbout) { aboutView }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                importData(from: url)
            case .failure:
                importMessage = "Impossible d'ouvrir le fichier"
                showImportAlert = true
            }
        }
        .alert("Import", isPresented: $showImportAlert) {
            Button("OK") {}
        } message: {
            Text(importMessage)
        }
    }

    private var avatarSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.9, green: 0.04, blue: 0.05), Color(red: 0.6, green: 0.02, blue: 0.03)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 90, height: 90)
                Text("N")
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundColor(.white)
            }

            HStack(spacing: 6) {
                Text("NatiStream")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Text("VIP")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.83, green: 0.69, blue: 0.22), Color(red: 0.96, green: 0.88, blue: 0.46)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
            }

            Text("Sans pub · Illimite · 4K · Multi-sources")
                .font(.system(size: 12))
                .foregroundColor(Color(white: 0.4))
        }
    }

    private var statsSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                statItem(value: "\(downloadManager.completedMedia.count)", label: "Enregistres")
                Divider().frame(height: 30).background(Color(white: 0.2))
                statItem(value: formattedStorage, label: "Stockage")
                Divider().frame(height: 30).background(Color(white: 0.2))
                statItem(value: "\(watchlist.items.count)", label: "Ma liste")
                Divider().frame(height: 30).background(Color(white: 0.2))
                statItem(value: "\(continueWatching.items.count)", label: "En cours")
            }
            .padding(.vertical, 16)
            .background(Color(white: 0.08))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            HStack(spacing: 0) {
                statItem(value: "\(watchHistory.items.count)", label: "Vus")
                Divider().frame(height: 30).background(Color(white: 0.2))
                statItem(value: "\(watchHistory.todayItems.count)", label: "Aujourd'hui")
                Divider().frame(height: 30).background(Color(white: 0.2))
                statItem(value: "\(watchHistory.thisWeekItems.count)", label: "Cette semaine")
            }
            .padding(.vertical, 16)
            .background(Color(white: 0.08))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .padding(.horizontal, 16)
    }

    private var formattedStorage: String {
        let _ = cacheVersion
        let downloadSize = downloadManager.totalStorageUsed
        let cacheSize = URLCache.shared.currentDiskUsage
        let total = downloadSize + Int64(cacheSize)
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Color(white: 0.5))
        }
        .frame(maxWidth: .infinity)
    }

    private var playbackSection: some View {
        VStack(spacing: 0) {
            sectionTitle("Lecture")

            settingRow(icon: "shield.checkered", title: "Bloqueur de pubs", detail: "VIP Actif", detailColor: Color(red: 0.27, green: 0.83, blue: 0.42))

            HStack(spacing: 14) {
                Image(systemName: "film")
                    .font(.system(size: 17))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                    .frame(width: 28)
                Text("Qualite max")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                Spacer()
                Menu {
                    Button { maxQuality = "480p" } label: { Label("480p", systemImage: maxQuality == "480p" ? "checkmark" : "") }
                    Button { maxQuality = "720p" } label: { Label("720p", systemImage: maxQuality == "720p" ? "checkmark" : "") }
                    Button { maxQuality = "1080p" } label: { Label("1080p", systemImage: maxQuality == "1080p" ? "checkmark" : "") }
                    Button { maxQuality = "4K" } label: { Label("4K", systemImage: maxQuality == "4K" ? "checkmark" : "") }
                } label: {
                    HStack(spacing: 4) {
                        Text(maxQuality)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10))
                            .foregroundColor(Color(white: 0.4))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            toggleRow(icon: "play.circle", title: "Lecture auto", isOn: $autoplayEnabled)
            toggleRow(icon: "forward.fill", title: "Episode suivant auto", isOn: $autoNextEpisode)

            if autoNextEpisode {
                HStack(spacing: 14) {
                    Image(systemName: "timer")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Delai avant la fin")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Menu {
                        Button { autoNextDelay = 15 } label: { Label("15 sec", systemImage: autoNextDelay == 15 ? "checkmark" : "") }
                        Button { autoNextDelay = 30 } label: { Label("30 sec", systemImage: autoNextDelay == 30 ? "checkmark" : "") }
                        Button { autoNextDelay = 45 } label: { Label("45 sec", systemImage: autoNextDelay == 45 ? "checkmark" : "") }
                        Button { autoNextDelay = 60 } label: { Label("1 min", systemImage: autoNextDelay == 60 ? "checkmark" : "") }
                        Button { autoNextDelay = 90 } label: { Label("1 min 30", systemImage: autoNextDelay == 90 ? "checkmark" : "") }
                        Button { autoNextDelay = 120 } label: { Label("2 min", systemImage: autoNextDelay == 120 ? "checkmark" : "") }
                    } label: {
                        HStack(spacing: 4) {
                            Text(delayLabel(autoNextDelay))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10))
                                .foregroundColor(Color(white: 0.4))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            HStack(spacing: 14) {
                Image(systemName: "captions.bubble")
                    .font(.system(size: 17))
                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                    .frame(width: 28)
                Text("Sous-titres")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                Spacer()
                Menu {
                    Button { subtitleLanguage = "Desactives" } label: { Label("Desactives", systemImage: subtitleLanguage == "Desactives" ? "checkmark" : "") }
                    Button { subtitleLanguage = "Francais" } label: { Label("Francais", systemImage: subtitleLanguage == "Francais" ? "checkmark" : "") }
                    Button { subtitleLanguage = "English" } label: { Label("English", systemImage: subtitleLanguage == "English" ? "checkmark" : "") }
                } label: {
                    HStack(spacing: 4) {
                        Text(subtitleLanguage)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color(white: 0.5))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10))
                            .foregroundColor(Color(white: 0.4))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            settingRow(icon: "airplayaudio", title: "AirPlay & PiP", detail: "Active", detailColor: Color(red: 0.27, green: 0.83, blue: 0.42))
            settingRow(icon: "forward.end.fill", title: "Sources multiples", detail: "Auto-fallback", detailColor: Color(red: 0.27, green: 0.83, blue: 0.42))
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var downloadSection: some View {
        VStack(spacing: 0) {
            sectionTitle("Telechargements")

            toggleRow(icon: "wifi", title: "Wi-Fi uniquement", isOn: $wifiOnlyDownloads)
            toggleRow(icon: "gauge.with.dots.needle.33percent", title: "Economiseur de donnees", isOn: $dataSaver)
            toggleRow(icon: "film.stack", title: "Activer Metaflix", isOn: $metaflixEnabled)

            settingRow(icon: "internaldrive", title: "Espace utilise",
                       detail: ByteCountFormatter.string(fromByteCount: downloadManager.totalStorageUsed, countStyle: .file),
                       detailColor: .white)

            if !downloadManager.completedMedia.isEmpty {
                Button {
                    for media in downloadManager.completedMedia {
                        downloadManager.deleteMedia(media)
                    }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "trash")
                            .font(.system(size: 17))
                            .foregroundColor(.red)
                            .frame(width: 28)
                        Text("Supprimer tous les telechargements")
                            .font(.system(size: 16))
                            .foregroundColor(.red)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
            }
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var dataSection: some View {
        VStack(spacing: 0) {
            sectionTitle("Donnees")

            toggleRow(icon: "bell", title: "Notifications", isOn: $notificationsEnabled)

            Button { showHistory = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Historique de visionnage")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(watchHistory.items.count) vus")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color(white: 0.3))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button { showClearAlert = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Effacer historique de lecture")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(continueWatching.items.count) titres")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button { showClearHistoryAlert = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "trash.circle")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Effacer historique de visionnage")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(watchHistory.items.count) vus")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button { showClearWatchlistAlert = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "bookmark.slash")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Vider Ma liste")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(watchlist.items.count) titres")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button {
                URLCache.shared.removeAllCachedResponses()
                cacheVersion += 1
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "xmark.bin")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Vider le cache")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    let _ = cacheVersion
                    Text(ByteCountFormatter.string(fromByteCount: Int64(URLCache.shared.currentDiskUsage), countStyle: .file))
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button { exportData() } label: {
                HStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Exporter mes donnees")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    let total = continueWatching.items.count + watchlist.items.count
                    Text("\(total) titres")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            Button { showImporter = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("Importer des donnees")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var aboutSection: some View {
        VStack(spacing: 0) {
            Button { showAbout = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 17))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                        .frame(width: 28)
                    Text("A propos")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color(white: 0.3))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var watchHistoryView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("Historique de visionnage")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(watchHistory.items.count) vus")
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 10)

                if watchHistory.items.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "clock")
                            .font(.system(size: 40))
                            .foregroundColor(Color(white: 0.15))
                        Text("Aucun visionnage")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color(white: 0.4))
                    }
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            if !watchHistory.todayItems.isEmpty {
                                historySection("Aujourd'hui", items: watchHistory.todayItems)
                            }
                            if !watchHistory.thisWeekItems.isEmpty {
                                historySection("Cette semaine", items: watchHistory.thisWeekItems)
                            }
                            if !watchHistory.olderItems.isEmpty {
                                historySection("Plus ancien", items: watchHistory.olderItems)
                            }
                        }
                        .padding(.bottom, 40)
                    }
                }
            }
        }
    }

    private func historySection(_ title: String, items: [WatchHistoryItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(white: 0.4))
                .tracking(0.3)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)

            ForEach(items) { item in
                HStack(spacing: 12) {
                    AsyncImage(url: item.posterURL) { phase in
                        if let image = phase.image {
                            image.resizable().aspectRatio(2/3, contentMode: .fill)
                        } else {
                            Rectangle().fill(Color(white: 0.1))
                        }
                    }
                    .frame(width: 40, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            if let epText = item.episodeText {
                                Text(epText)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                            }
                            Text(item.dateText)
                                .font(.system(size: 11))
                                .foregroundColor(Color(white: 0.4))
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
    }

    private var aboutView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.9, green: 0.04, blue: 0.05), Color(red: 0.6, green: 0.02, blue: 0.03)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 80, height: 80)
                    Text("N")
                        .font(.system(size: 36, weight: .heavy))
                        .foregroundColor(.white)
                }

                HStack(spacing: 0) {
                    Text("NATI")
                        .font(.system(size: 28, weight: .black))
                        .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                    Text("STREAM")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(.white)
                }

                Text("Version 6.0")
                    .font(.system(size: 15))
                    .foregroundColor(Color(white: 0.5))

                VStack(spacing: 8) {
                    featureRow("Sans publicite", "Bypass VIP integre")
                    featureRow("4K / 2160p", "Qualite optimale jusqu'a 4K")
                    featureRow("Multi-sources", "Fallback auto entre sources")
                    featureRow("Telechargement", "Visionnage hors-ligne MP4 & HLS")
                    featureRow("Pause / Reprise", "Mettez en pause vos telechargements")
                    featureRow("File d'attente", "Telechargements en file (max 3)")
                    featureRow("Retry auto", "3 tentatives automatiques en cas d'erreur")
                    featureRow("Metaflix", "Navigateur integre avec anti-pub")
                    featureRow("Ma Liste", "Sauvegarde de favoris")
                    featureRow("Reprendre", "Suivi de progression par episode")
                    featureRow("Historique", "Historique complet de visionnage")
                    featureRow("Episode suivant", "Avance auto, delai reglable")
                    featureRow("AirPlay & PiP", "Diffusion et Picture-in-Picture")
                    featureRow("Vitesse de lecture", "0.5x a 2x reglable")
                    featureRow("Recherche avancee", "Filtres par type et genre")
                    featureRow("Partage", "Envoi de fichiers telecharges")
                    featureRow("Import / Export", "Sauvegarde et restauration des donnees")
                    featureRow("ETA Telechargement", "Temps restant estime en temps reel")
                }
                .padding(.horizontal, 30)
                .padding(.top, 10)

                Spacer()

                Text("Application non-officielle — usage personnel")
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.3))
                    .padding(.bottom, 30)
            }
        }
    }

    private func exportData() {
        let export = NatiStreamExport(
            version: "6.0",
            exportDate: Date(),
            continueWatching: continueWatching.items,
            watchlist: watchlist.items,
            watchHistory: watchHistory.items
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(export) else { return }

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("NatiStream_Export.json")
        try? data.write(to: tempURL)

        let av = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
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

    private func importData(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            importMessage = "Acces au fichier refuse"
            showImportAlert = true
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }

        guard let data = try? Data(contentsOf: url) else {
            importMessage = "Impossible de lire le fichier"
            showImportAlert = true
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let imported = try? decoder.decode(NatiStreamExport.self, from: data) else {
            importMessage = "Format de fichier invalide"
            showImportAlert = true
            return
        }

        let beforeWatching = continueWatching.items.count
        continueWatching.addImported(imported.continueWatching)
        let addedWatching = continueWatching.items.count - beforeWatching

        var addedList = 0
        for item in imported.watchlist {
            if !watchlist.items.contains(where: { $0.tmdbId == item.tmdbId }) {
                let media = NatiMedia(
                    tmdbId: item.tmdbId, title: item.title, originalTitle: nil,
                    year: nil, releaseDate: nil, overview: nil, rating: nil,
                    poster: item.poster, backdrop: nil, type: item.type, genreIds: nil
                )
                watchlist.toggle(media)
                addedList += 1
            }
        }

        var addedHistory = 0
        if let importedHistory = imported.watchHistory {
            for item in importedHistory {
                if !watchHistory.items.contains(where: { $0.tmdbId == item.tmdbId && $0.watchDate == item.watchDate }) {
                    watchHistory.items.append(item)
                    addedHistory += 1
                }
            }
            watchHistory.items.sort { $0.watchDate > $1.watchDate }
        }

        importMessage = "\(addedWatching) lecture(s), \(addedList) titre(s) et \(addedHistory) historique(s) importes"
        showImportAlert = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func delayLabel(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        if seconds == 60 { return "1 min" }
        if seconds == 90 { return "1 min 30" }
        return "\(seconds / 60) min"
    }

    private func featureRow(_ title: String, _ desc: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
                .font(.system(size: 16))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(Color(white: 0.4))
            }
            Spacer()
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(white: 0.4))
                .tracking(0.5)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private func settingRow(icon: String, title: String, detail: String, detailColor: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                .frame(width: 28)
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.white)
            Spacer()
            Text(detail)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(detailColor)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                .frame(width: 28)
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.white)
            Spacer()
            Toggle("", isOn: isOn)
                .tint(Color(red: 0.9, green: 0.04, blue: 0.05))
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var versionLabel: some View {
        Text("NatiStream v7.0 — Sans pub — 4K — NatiStream + Metaflix — Natif iOS")
            .font(.system(size: 12))
            .foregroundColor(Color(white: 0.3))
            .padding(.top, 8)
    }
}

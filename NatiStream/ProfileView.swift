import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var showWebProfile = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    avatarSection
                    statsSection
                    menuSection
                }
                .padding(.top, 20)
                .padding(.bottom, 100)
            }
        }
        .sheet(isPresented: $showWebProfile) {
            NavigationStack {
                WebProfileSheet()
                    .navigationTitle("Mon Profil")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Fermer") { showWebProfile = false }
                                .foregroundColor(.red)
                        }
                    }
            }
        }
    }

    private var avatarSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(white: 0.12))
                    .frame(width: 90, height: 90)
                Image(systemName: "person.fill")
                    .font(.system(size: 36))
                    .foregroundColor(Color(white: 0.4))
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
                    .background(Color(red: 0.9, green: 0.75, blue: 0.1))
                    .clipShape(Capsule())
            }
        }
    }

    private var statsSection: some View {
        HStack(spacing: 0) {
            statItem(
                value: "\(downloadManager.completedMedia.count)",
                label: "Téléchargés"
            )
            Divider()
                .frame(height: 30)
                .background(Color(white: 0.2))
            statItem(
                value: ByteCountFormatter.string(fromByteCount: downloadManager.totalStorageUsed, countStyle: .file),
                label: "Stockage"
            )
            Divider()
                .frame(height: 30)
                .background(Color(white: 0.2))
            statItem(
                value: "\(downloadManager.activeDownloads.count)",
                label: "En cours"
            )
        }
        .padding(.vertical, 16)
        .background(Color(white: 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Color(white: 0.5))
        }
        .frame(maxWidth: .infinity)
    }

    private var menuSection: some View {
        VStack(spacing: 2) {
            menuRow(icon: "person.circle", title: "Mon Profil Web") {
                showWebProfile = true
            }
            menuRow(icon: "bell", title: "Notifications") {}
            menuRow(icon: "shield.checkered", title: "Bloqueur de pubs", detail: "VIP Actif") {}
            menuRow(icon: "film", title: "Qualite video", detail: "1080p Max") {}
            menuRow(icon: "gear", title: "Parametres") {}
            menuRow(icon: "info.circle", title: "À propos") {}
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private func menuRow(icon: String, title: String, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17))
                    .foregroundColor(.red)
                    .frame(width: 28)
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                Spacer()
                if let detail = detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(Color(red: 0.3, green: 0.8, blue: 0.4))
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color(white: 0.3))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
    }
}

struct WebProfileSheet: View {
    @StateObject private var webStore = WebViewStore()

    var body: some View {
        NatiWebView(url: URL(string: "https://natistream.fr/profil")!, store: webStore)
    }
}

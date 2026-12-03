import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var downloadManager: DownloadManager
    @State private var showWebProfile = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Text("Profil")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 20)

                    // Avatar
                    profileAvatar

                    // Menu
                    VStack(spacing: 2) {
                        menuRow(icon: "person.circle", title: "Mon compte NatiStream", subtitle: "Gérer mon profil et abonnement") {
                            showWebProfile = true
                        }

                        menuRow(icon: "arrow.down.circle", title: "Téléchargements", subtitle: storageInfo)

                        menuRow(icon: "play.rectangle", title: "Qualité vidéo", subtitle: "Automatique (jusqu'à 4K)")

                        menuRow(icon: "captions.bubble", title: "Sous-titres", subtitle: "Français par défaut")

                        menuRow(icon: "wifi", title: "Télécharger en Wi-Fi", subtitle: "Activé")

                        menuRow(icon: "bell", title: "Notifications", subtitle: "Nouveautés")

                        menuRow(icon: "shield.checkered", title: "Bloqueur de pubs", subtitle: "Actif — mode VIP")

                        menuRow(icon: "questionmark.circle", title: "Aide et support", subtitle: "FAQ, contact")
                    }
                    .padding(.top, 24)

                    // Version
                    VStack(spacing: 4) {
                        Text("NatiStream pour iOS")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(white: 0.3))
                        Text("v1.0.0")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(Color(white: 0.2))
                    }
                    .padding(.top, 32)
                    .padding(.bottom, 100)
                }
            }
        }
        .sheet(isPresented: $showWebProfile) {
            NavigationStack {
                SimpleNatiWebView(url: URL(string: "https://natistream.fr")!)
                    .navigationTitle("NatiStream")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Fermer") { showWebProfile = false }
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white)
                        }
                    }
                    .toolbarBackground(.black, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
            }
            .preferredColorScheme(.dark)
        }
    }

    private var profileAvatar: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.85, green: 0.08, blue: 0.08),
                                Color(red: 0.6, green: 0.03, blue: 0.03),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)

                Text("N")
                    .font(.system(size: 34, weight: .black))
                    .foregroundColor(.white)
            }

            Text("NatiStream")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)

            // Badge VIP
            HStack(spacing: 6) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 11))
                Text("VIP")
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(Color(red: 1, green: 0.84, blue: 0))
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(Color(red: 1, green: 0.84, blue: 0).opacity(0.12))
            .clipShape(Capsule())
        }
    }

    private var storageInfo: String {
        let count = downloadManager.completedDownloads.count
        let totalSize = downloadManager.completedDownloads.reduce(Int64(0)) { $0 + $1.fileSize }
        return "\(count) élément\(count > 1 ? "s" : "") · \(downloadManager.formattedSize(totalSize))"
    }

    private func menuRow(icon: String, title: String, subtitle: String, action: (() -> Void)? = nil) -> some View {
        Button(action: { action?() }) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(white: 0.08))
                        .frame(width: 36, height: 36)

                    Image(systemName: icon)
                        .font(.system(size: 16))
                        .foregroundColor(Color(white: 0.6))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Color(white: 0.4))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(white: 0.2))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
}

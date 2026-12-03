import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var downloadManager: DownloadManager

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    avatarSection
                    statsSection
                    menuSection
                    versionLabel
                }
                .padding(.top, 20)
                .padding(.bottom, 100)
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
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.83, green: 0.69, blue: 0.22), Color(red: 0.96, green: 0.88, blue: 0.46)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
            }
        }
    }

    private var statsSection: some View {
        HStack(spacing: 0) {
            statItem(value: "\(downloadManager.completedMedia.count)", label: "Enregistres")
            Divider().frame(height: 30).background(Color(white: 0.2))
            statItem(
                value: ByteCountFormatter.string(fromByteCount: downloadManager.totalStorageUsed, countStyle: .file),
                label: "Stockage"
            )
            Divider().frame(height: 30).background(Color(white: 0.2))
            statItem(value: "\(downloadManager.activeDownloads.count)", label: "En cours")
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
        VStack(spacing: 0) {
            menuRow(icon: "shield.checkered", title: "Bloqueur de pubs", detail: "VIP Actif")
            menuRow(icon: "film", title: "Qualite video", detail: "1080p Max")
            menuRow(icon: "bell", title: "Notifications")
            menuRow(icon: "airplayaudio", title: "AirPlay & PiP", detail: "Active")
            menuRow(icon: "gear", title: "Parametres")
            menuRow(icon: "info.circle", title: "A propos")
        }
        .background(Color(white: 0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private func menuRow(icon: String, title: String, detail: String? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundColor(Color(red: 0.9, green: 0.04, blue: 0.05))
                .frame(width: 28)
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.white)
            Spacer()
            if let detail = detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 0.27, green: 0.83, blue: 0.42))
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(white: 0.3))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var versionLabel: some View {
        Text("NatiStream v3.0 — Sans pub — 1080p — Natif")
            .font(.system(size: 12))
            .foregroundColor(Color(white: 0.3))
            .padding(.top, 8)
    }
}

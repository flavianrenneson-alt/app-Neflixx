import SwiftUI

enum Tab: Int, CaseIterable {
    case home, browse, search, downloads, profile

    var title: String {
        switch self {
        case .home: return "Accueil"
        case .browse: return "Explorer"
        case .search: return "Recherche"
        case .downloads: return "Téléchargements"
        case .profile: return "Profil"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .browse: return "square.grid.2x2.fill"
        case .search: return "magnifyingglass"
        case .downloads: return "arrow.down.circle.fill"
        case .profile: return "person.fill"
        }
    }
}

struct ContentView: View {
    @State private var selectedTab: Tab = .home
    @EnvironmentObject var downloadManager: DownloadManager

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            Group {
                switch selectedTab {
                case .home:
                    HomeView()
                case .browse:
                    BrowseView()
                case .search:
                    SearchView()
                case .downloads:
                    DownloadsView()
                case .profile:
                    ProfileView()
                }
            }

            // Barre d'onglets Netflix-style
            VStack(spacing: 0) {
                // Ligne séparatrice subtile
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 0.5)

                HStack {
                    ForEach(Tab.allCases, id: \.self) { tab in
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedTab = tab
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: selectedTab == tab ? 22 : 20))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundColor(selectedTab == tab ? .white : Color(white: 0.45))

                                Text(tab.title)
                                    .font(.system(size: 9, weight: selectedTab == tab ? .semibold : .regular))
                                    .foregroundColor(selectedTab == tab ? .white : Color(white: 0.45))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        Spacer()
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 28)
                .background(
                    Color.black.opacity(0.97)
                )
            }
        }
        .ignoresSafeArea(.keyboard)
    }
}

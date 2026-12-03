import SwiftUI

enum AppTab: Int, CaseIterable {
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
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Image(systemName: AppTab.home.icon)
                    Text(AppTab.home.title)
                }
                .tag(AppTab.home)

            BrowseView()
                .tabItem {
                    Image(systemName: AppTab.browse.icon)
                    Text(AppTab.browse.title)
                }
                .tag(AppTab.browse)

            SearchView()
                .tabItem {
                    Image(systemName: AppTab.search.icon)
                    Text(AppTab.search.title)
                }
                .tag(AppTab.search)

            DownloadsView()
                .tabItem {
                    Image(systemName: AppTab.downloads.icon)
                    Text(AppTab.downloads.title)
                }
                .tag(AppTab.downloads)

            ProfileView()
                .tabItem {
                    Image(systemName: AppTab.profile.icon)
                    Text(AppTab.profile.title)
                }
                .tag(AppTab.profile)
        }
        .tint(.red)
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor.black
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

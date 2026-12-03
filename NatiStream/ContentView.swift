import SwiftUI

enum AppTab: Int, CaseIterable {
    case home, search, downloads, profile

    var title: String {
        switch self {
        case .home: return "Accueil"
        case .search: return "Recherche"
        case .downloads: return "Downloads"
        case .profile: return "Profil"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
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

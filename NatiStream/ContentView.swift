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
    @EnvironmentObject var downloadManager: DownloadManager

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
                .badge(downloadManager.activeDownloads.count + downloadManager.downloadQueue.count)

            ProfileView()
                .tabItem {
                    Image(systemName: AppTab.profile.icon)
                    Text(AppTab.profile.title)
                }
                .tag(AppTab.profile)
        }
        .tint(Color(red: 0.3, green: 0.6, blue: 1.0))
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(red: 0.06, green: 0.06, blue: 0.06, alpha: 1)
            appearance.shadowColor = .clear

            let item = UITabBarItemAppearance()
            item.normal.iconColor = UIColor(white: 0.35, alpha: 1)
            item.normal.titleTextAttributes = [.foregroundColor: UIColor(white: 0.35, alpha: 1)]
            item.selected.iconColor = .white
            item.selected.titleTextAttributes = [.foregroundColor: UIColor.white]

            appearance.stackedLayoutAppearance = item
            appearance.inlineLayoutAppearance = item
            appearance.compactInlineLayoutAppearance = item

            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
        .onReceive(NotificationCenter.default.publisher(for: .openMedia)) { notification in
            if notification.object is MetaMedia {
                selectedTab = .home
            }
        }
    }
}

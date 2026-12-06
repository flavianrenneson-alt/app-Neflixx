import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    var downloadManager: DownloadManager?

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        downloadManager?.bgCompletionHandler = completionHandler
    }
}

@main
struct NatiStreamApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var downloadManager = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(downloadManager)
                .preferredColorScheme(.dark)
                .onAppear { appDelegate.downloadManager = downloadManager }
        }
    }
}

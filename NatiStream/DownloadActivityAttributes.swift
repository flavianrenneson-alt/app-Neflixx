import Foundation
import ActivityKit

@available(iOS 16.1, *)
struct DownloadActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var progress: Double
        var status: String
    }
    var title: String
    var downloadId: String
}

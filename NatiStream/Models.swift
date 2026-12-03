import Foundation

enum ContentType: String, Codable, CaseIterable {
    case film = "Films"
    case serie = "Séries"
    case anime = "Animés"
}

struct DownloadedMedia: Identifiable, Codable {
    let id: String
    let title: String
    let posterURL: String
    let type: ContentType
    let localPath: String
    let downloadDate: Date
    let fileSize: Int64
}

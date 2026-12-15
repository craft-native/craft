import Foundation
import TVServices

struct CraftTopShelfPayload: Decodable {
    let id: String
    let title: String
    let subtitle: String?
    let value: String?
    let badge: String?
    let deepLink: String?
}

/// Apple TV Home Screen Top Shelf extension powered by App Group `top-shelf.json`.
final class CraftTVTopShelfProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent(completionHandler: @escaping (TVTopShelfContent?) -> Void) {
        let appGroup = Bundle.main.object(forInfoDictionaryKey: "CraftAppGroup") as? String ?? ""
        guard !appGroup.isEmpty,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
            completionHandler(nil)
            return
        }
        let fileURL = container.appendingPathComponent("top-shelf.json")
        guard let data = try? Data(contentsOf: fileURL),
              let entries = try? JSONDecoder().decode([CraftTopShelfPayload].self, from: data),
              !entries.isEmpty else {
            completionHandler(nil)
            return
        }

        let items: [TVTopShelfSectionedItem] = entries.prefix(8).map { entry in
            let item = TVTopShelfSectionedItem(identifier: entry.id)
            item.title = entry.value.map { "\(entry.title): \($0)" } ?? entry.title
            item.imageShape = .hdtv
            if let link = entry.deepLink, let url = URL(string: link) {
                item.displayAction = TVTopShelfAction(url: url)
                item.playAction = TVTopShelfAction(url: url)
            }
            return item
        }
        let section = TVTopShelfItemCollection(items: items)
        section.title = "Live Dashboard"
        completionHandler(TVTopShelfSectionedContent(sections: [section]))
    }
}

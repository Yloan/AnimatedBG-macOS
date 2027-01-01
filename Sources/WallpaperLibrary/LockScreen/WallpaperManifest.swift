import Foundation

/// The list of animated wallpapers kept by macOS, with our single entry. The rest of the file
/// belongs to Apple and is written back as it was read.
struct WallpaperManifest {
    /// Fixed, so that the choice made in System Settings stays valid when the video changes.
    static let assetID = "B7C0A1D2-5E3F-4A6B-8C9D-0E1F2A3B4C5D"
    private static let categoryID = "B7C0A1D2-5E3F-4A6B-8C9D-0E1F2A3B4C01"
    private static let subcategoryID = "B7C0A1D2-5E3F-4A6B-8C9D-0E1F2A3B4C02"
    private static let name = "AnimatedBG"

    private var root: [String: Any]
    private var assets: [[String: Any]]
    private var categories: [[String: Any]]

    init(contentsOf url: URL) throws {
        guard let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
              let assets = root["assets"] as? [[String: Any]],
              let categories = root["categories"] as? [[String: Any]]
        else { throw CocoaError(.fileReadCorruptFile) }
        self.root = root
        self.assets = assets
        self.categories = categories
    }

    var hasEntry: Bool { assets.contains(where: Self.isOurs) }

    mutating func removeEntry() {
        assets.removeAll(where: Self.isOurs)
        categories.removeAll { $0["id"] as? String == Self.categoryID }
    }

    mutating func setEntry(video: URL, thumbnail: URL) {
        removeEntry()
        assets.append([
            "id": Self.assetID,
            "accessibilityLabel": Self.name,
            "localizedNameKey": Self.name,
            "shotID": "ANIMATEDBG",
            "categories": [Self.categoryID],
            "subcategories": [Self.subcategoryID],
            "includeInShuffle": false,
            "showInTopLevel": true,
            "preferredOrder": 0,
            "pointsOfInterest": [String: String](),
            "previewImage": thumbnail.absoluteString,
            "url-4K-SDR-240FPS": video.absoluteString,
        ])
        var group: [String: Any] = [
            "localizedNameKey": Self.name,
            "localizedDescriptionKey": Self.name,
            "previewImage": thumbnail.absoluteString,
            "representativeAssetID": Self.assetID,
        ]
        var subcategory = group
        subcategory["id"] = Self.subcategoryID
        subcategory["preferredOrder"] = 0
        group["id"] = Self.categoryID
        group["preferredOrder"] = 999
        group["subcategories"] = [subcategory]
        categories.append(group)
    }

    func write(to url: URL) throws {
        var root = root
        root["assets"] = assets
        root["categories"] = categories
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])
            .write(to: url, options: .atomic)
    }

    private static func isOurs(_ asset: [String: Any]) -> Bool { asset["id"] as? String == assetID }
}

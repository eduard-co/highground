import Foundation

/// Game images bundled in this package (`Resources/GameData/images`), so hero
/// portraits and item icons show offline. `scripts/update-game-data.sh`
/// downloads them each patch, keeping the CDN path after
/// `/apps/dota2/images/dota_react/`: `items/black_king_bar.png`,
/// `heroes/antimage.jpg` (portraits are stored as JPEG),
/// `heroes/icons/antimage.png`.
public enum GameAssets {
    static let cdnPrefix = "/apps/dota2/images/dota_react/"

    /// The bundled file for an image path from OpenDota constants (e.g. an
    /// item's `img`), or `nil` if it isn't bundled.
    public static func bundledURL(forPath path: String) -> URL? {
        bundledURL(forPath: path, in: .module)
    }

    static func bundledURL(forPath path: String, in bundle: Bundle) -> URL? {
        guard let relative = relativePath(for: path) else { return nil }
        let directory = (relative as NSString).deletingLastPathComponent
        let file = (relative as NSString).lastPathComponent
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        let subdirectory = directory.isEmpty ? "GameData/images" : "GameData/images/\(directory)"
        for candidate in [ext, "jpg", "png"] where !candidate.isEmpty {
            if let url = bundle.url(forResource: name, withExtension: candidate, subdirectory: subdirectory) {
                return url
            }
        }
        return nil
    }

    /// `/apps/dota2/images/dota_react/items/bkb.png?t=1` → `items/bkb.png`.
    static func relativePath(for path: String) -> String? {
        var trimmed = path
        if let query = trimmed.firstIndex(of: "?") { trimmed = String(trimmed[..<query]) }
        guard trimmed.hasPrefix(cdnPrefix) else { return nil }
        let relative = String(trimmed.dropFirst(cdnPrefix.count))
        return relative.isEmpty ? nil : relative
    }
}

extension Item {
    /// Icon bundled with the app, if any. Prefer this over `imageURL`.
    public var bundledImageURL: URL? { imagePath.flatMap { GameAssets.bundledURL(forPath: $0) } }
}

extension Hero {
    /// Portrait bundled with the app, if any. Prefer this over `imageURL`.
    public var bundledImageURL: URL? { imagePath.flatMap { GameAssets.bundledURL(forPath: $0) } }

    /// Minimap icon bundled with the app, if any. Prefer this over `iconURL`.
    public var bundledIconURL: URL? { iconPath.flatMap { GameAssets.bundledURL(forPath: $0) } }
}

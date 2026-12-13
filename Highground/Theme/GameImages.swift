import CryptoKit
import HighgroundCore
import SwiftUI

#if canImport(UIKit)
import UIKit
private typealias PlatformImage = UIImage
#else
import AppKit
private typealias PlatformImage = NSImage
#endif

private extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}

/// A game image (hero portrait or icon, item icon). Shows the copy bundled
/// in the app, so it works offline; falls back to the CDN when an image isn't
/// bundled (e.g. a new item before the next game data update), then to a
/// plain placeholder.
struct GameImage: View {
    let bundled: URL?
    let remote: URL?

    var body: some View {
        if let image = BundledImages.image(at: bundled) {
            Image(platformImage: image).resizable().scaledToFill()
        } else if let remote {
            AsyncImage(url: remote) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.secondary.opacity(0.25)
            }
        } else {
            Color.secondary.opacity(0.25)
        }
    }
}

extension GameImage {
    init(item: Item) {
        self.init(bundled: item.bundledImageURL, remote: item.imageURL)
    }

    init(heroPortrait hero: Hero) {
        self.init(bundled: hero.bundledImageURL, remote: hero.imageURL)
    }
}

/// A hero portrait (16:9) with rounded corners; a grey box until the hero is known.
struct HeroPortrait: View {
    let hero: Hero?
    var width: CGFloat = 44

    var body: some View {
        Group {
            if let hero {
                GameImage(heroPortrait: hero)
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: width, height: width * 9 / 16)
        .clipShape(.rect(cornerRadius: 4))
        .accessibilityHidden(true)
    }
}

/// Decoded bundled images, kept in memory. Bundled files are small and
/// read-only, so they're loaded synchronously.
private enum BundledImages {
    nonisolated(unsafe) private static let cache = NSCache<NSURL, PlatformImage>()

    static func image(at url: URL?) -> PlatformImage? {
        guard let url else { return nil }
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let image = PlatformImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

// MARK: - Remote images cached on disk

/// A per-user image (a player's Steam avatar) that can't be bundled. The last
/// downloaded copy is kept in Caches, shown at once (also offline) and
/// replaced when a fresh download succeeds.
struct CachedRemoteImage: View {
    let url: URL?
    @State private var image: PlatformImage?

    var body: some View {
        Group {
            if let image {
                Image(platformImage: image).resizable().scaledToFill()
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            if let cached = await RemoteImageCache.shared.cachedData(for: url),
               let decoded = PlatformImage(data: cached) {
                image = decoded
            }
            if let fresh = await RemoteImageCache.shared.download(url),
               let decoded = PlatformImage(data: fresh) {
                image = decoded
            }
        }
    }
}

private actor RemoteImageCache {
    static let shared = RemoteImageCache()

    private let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appending(path: "RemoteImages", directoryHint: .isDirectory)
    }()

    private func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: name)
    }

    func cachedData(for url: URL) -> Data? {
        try? Data(contentsOf: fileURL(for: url))
    }

    /// Downloads and stores the image data; `nil` if offline or not an image.
    func download(_ url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode ?? 200 < 300,
              PlatformImage(data: data) != nil
        else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL(for: url), options: .atomic)
        return data
    }
}

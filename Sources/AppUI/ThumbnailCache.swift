import AppKit
import ImageIO

/// Decodes thumbnails off the main thread and keeps the recent ones in memory.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private let images = NSCache<NSURL, NSImage>()

    init() { images.countLimit = 100 }

    func cached(_ url: URL) -> NSImage? { images.object(forKey: url as NSURL) }

    func load(_ url: URL) async -> NSImage? {
        if let image = cached(url) { return image }
        let decoded = await Task.detached(priority: .userInitiated) { Self.decode(url) }.value
        guard let decoded else { return nil }
        let image = NSImage(cgImage: decoded, size: .zero)
        images.setObject(image, forKey: url as NSURL)
        return image
    }

    private nonisolated static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 720,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

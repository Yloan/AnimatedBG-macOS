import Foundation
import ImageIO

/// Decodes GIF frames off the main thread, no larger than the display needs.
actor GIFDecoder {
    struct Frame: Sendable {
        /// `nil` when the frame is damaged.
        let image: CGImage?
        let delay: TimeInterval
    }

    /// Animations that fit are decoded only once; larger ones keep no decoded frame here.
    static let cacheLimit = 64 * 1024 * 1024

    private let url: URL
    private var pixelSize: CGSize
    private var cache: [Int: Frame] = [:]
    private lazy var source = CGImageSourceCreateWithURL(
        url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    private(set) lazy var frameCount = source.map(CGImageSourceGetCount) ?? 0

    init(url: URL, pixelSize: CGSize) {
        self.url = url
        self.pixelSize = pixelSize
    }

    func setPixelSize(_ size: CGSize) {
        guard size != pixelSize else { return }
        pixelSize = size
        cache = [:]
    }

    func frame(at index: Int) -> Frame {
        if let frame = cache[index] { return frame }
        let frame = autoreleasepool { decode(index) }
        if let image = frame.image, image.bytesPerRow * image.height * frameCount <= Self.cacheLimit {
            cache[index] = frame
        }
        return frame
    }

    private func decode(_ index: Int) -> Frame {
        guard let source else { return Frame(image: nil, delay: Self.delay(gifProperties: nil)) }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let size = CGSize(
            width: properties?[kCGImagePropertyPixelWidth] as? Double ?? 0,
            height: properties?[kCGImagePropertyPixelHeight] as? Double ?? 0)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maxPixelSize(image: size, display: pixelSize),
        ]
        return Frame(
            image: CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary),
            delay: Self.delay(
                gifProperties: properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]))
    }

    /// Longest side of the decoded image: enough to cover the display, never more than the original.
    static func maxPixelSize(image: CGSize, display: CGSize) -> Int {
        guard image.width > 0, image.height > 0 else {
            return Int(max(display.width, display.height, 1))
        }
        let scale = min(1, max(display.width / image.width, display.height / image.height))
        return max(1, Int((max(image.width, image.height) * scale).rounded(.up)))
    }

    /// Like browsers, treats delays under 0.02 s as unspecified and uses 0.1 s.
    static func delay(gifProperties: [CFString: Any]?) -> TimeInterval {
        let delay = gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
            ?? gifProperties?[kCGImagePropertyGIFDelayTime] as? Double
            ?? 0
        // GIF delays are whole hundredths; the margin absorbs floating-point error.
        return delay < 0.0199 ? 0.1 : delay
    }
}

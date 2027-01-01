import AnimatedBGCore
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// A few small frames of a wallpaper, side by side in one JPEG image. Safari shows them blurred and
/// cross-fades them, so a low size and frame rate are enough.
struct AnimationSheet: Sendable {
    static let columns = 8
    static let maxFrames = 72
    static let framesPerSecond = 6.0
    /// Longer wallpapers are cut; the cross-fade hides the jump back to the start.
    static let maxDuration = 12.0
    static let longestSide = 192.0

    let jpeg: Data
    let count: Int
    let frameWidth: Int
    let frameHeight: Int
    let framesPerSecond: Double

    /// Returns nil if the wallpaper does not move.
    static func make(of url: URL, kind: WallpaperKind) async throws -> AnimationSheet? {
        switch kind {
        case .video: try await fromVideo(url)
        case .gif: try fromGIF(url)
        }
    }

    /// Times to show, in seconds.
    static func sampleTimes(duration: Double) -> [Double] {
        guard duration.isFinite, duration >= 0.3 else { return [] }
        let covered = min(duration, maxDuration)
        let count = min(maxFrames, max(2, Int((covered * framesPerSecond).rounded())))
        return (0..<count).map { Double($0) * covered / Double(count) }
    }

    private static func fromVideo(_ url: URL) async throws -> AnimationSheet? {
        let asset = AVURLAsset(url: url)
        let times = sampleTimes(duration: try await asset.load(.duration).seconds)
        guard times.count > 1 else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: longestSide, height: longestSide)
        // By default the generator may return the nearest key frame, often the same one.
        let tolerance = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var canvas: Canvas?
        for (index, time) in times.enumerated() {
            try Task.checkCancellation()
            let image = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
            if canvas == nil { canvas = try Canvas(first: image, count: times.count) }
            canvas?.draw(image, at: index)
        }
        return try canvas?.sheet(framesPerSecond: 1 / times[1])
    }

    private static func fromGIF(_ url: URL) throws -> AnimationSheet? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 1
        else { return nil }
        // End time of each frame.
        var ends: [Double] = []
        for index in 0..<CGImageSourceGetCount(source) {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let delay = GIFTiming.delay(gifProperties: properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            ends.append((ends.last ?? 0) + delay)
        }
        let times = sampleTimes(duration: ends.last ?? 0)
        guard times.count > 1 else { return nil }
        var canvas: Canvas?
        for (index, time) in times.enumerated() {
            try Task.checkCancellation()
            let frame = ends.firstIndex { $0 > time + 0.0001 } ?? ends.count - 1
            guard let image = CGImageSourceCreateImageAtIndex(source, frame, nil)
            else { throw CocoaError(.fileReadCorruptFile) }
            if canvas == nil { canvas = try Canvas(first: image, count: times.count) }
            canvas?.draw(image, at: index)
        }
        return try canvas?.sheet(framesPerSecond: 1 / times[1])
    }

    private struct Canvas {
        let context: CGContext
        let count: Int
        let width: Int
        let height: Int
        let rows: Int

        init(first image: CGImage, count: Int) throws {
            let scale = min(1, longestSide / Double(max(image.width, image.height)))
            self.count = count
            width = max(1, Int((Double(image.width) * scale).rounded()))
            height = max(1, Int((Double(image.height) * scale).rounded()))
            rows = (count + columns - 1) / columns
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: nil, width: width * columns, height: height * rows, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw CocoaError(.fileWriteUnknown) }
            context.interpolationQuality = .high
            self.context = context
        }

        /// The first frame is at the top left; Core Graphics starts from the bottom.
        func draw(_ image: CGImage, at index: Int) {
            context.draw(image, in: CGRect(
                x: index % columns * width, y: (rows - 1 - index / columns) * height, width: width, height: height))
        }

        func sheet(framesPerSecond: Double) throws -> AnimationSheet {
            let data = NSMutableData()
            guard let image = context.makeImage(),
                  let output = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary)
            guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
            return AnimationSheet(
                jpeg: data as Data, count: count, frameWidth: width, frameHeight: height, framesPerSecond: framesPerSecond)
        }
    }
}

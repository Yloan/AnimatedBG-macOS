import AnimatedBGCore
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// A few small frames of a wallpaper, side by side in one JPEG image. Safari shows them blurred and
/// cross-fades them, so a low size and frame rate are enough.
struct AnimationSheet: Sendable {
    static let columns = 8
    /// Keeps the image light: wallpapers over 30 s get fewer frames per second.
    static let maxFrames = 240
    static let framesPerSecond = 8.0
    static let longestSide = 192.0

    let jpeg: Data
    let count: Int
    let frameWidth: Int
    let frameHeight: Int
    /// Length of the whole loop. The first frame is at 0, the others follow at regular intervals.
    let duration: Double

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
        let count = Int(min(Double(maxFrames), max(2, (duration * framesPerSecond).rounded())))
        return (0..<count).map { Double($0) * duration / Double(count) }
    }

    private static func fromVideo(_ url: URL) async throws -> AnimationSheet? {
        let asset = AVURLAsset(url: url)
        // The same range as the one played on the desktop.
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return nil }
        let range = try await track.load(.timeRange)
        let times = sampleTimes(duration: range.duration.seconds)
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
            let image = try await generator.image(
                at: range.start + CMTime(seconds: time, preferredTimescale: 600)).image
            if canvas == nil { canvas = try Canvas(first: image, count: times.count) }
            canvas?.draw(image, at: index)
        }
        return try canvas?.sheet(duration: range.duration.seconds)
    }

    private static func fromGIF(_ url: URL) throws -> AnimationSheet? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 1
        else { return nil }
        let ends = GIFTiming.frameEnds(of: source)
        let duration = ends.last ?? 0
        let times = sampleTimes(duration: duration)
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
        return try canvas?.sheet(duration: duration)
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

        func sheet(duration: Double) throws -> AnimationSheet {
            let data = NSMutableData()
            guard let image = context.makeImage(),
                  let output = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary)
            guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
            return AnimationSheet(
                jpeg: data as Data, count: count, frameWidth: width, frameHeight: height, duration: duration)
        }
    }
}

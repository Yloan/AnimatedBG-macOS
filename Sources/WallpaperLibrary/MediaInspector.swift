import AnimatedBGCore
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Checks that a media file can be played and draws its thumbnail.
enum MediaInspector {
    static let thumbnailSize = 640

    static func isReadable(_ url: URL, kind: WallpaperKind) async -> Bool {
        switch kind {
        case .gif: isReadableGIF(url)
        case .video: await isReadableVideo(url)
        }
    }

    static func writeThumbnail(of url: URL, kind: WallpaperKind, to destination: URL, type: UTType = .jpeg) async throws {
        let image = switch kind {
        case .gif: try gifThumbnail(url)
        case .video: try await videoThumbnail(url)
        }
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: destination, options: .atomic)
    }

    private static func isReadableVideo(_ url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        guard let (playable, protected) = try? await asset.load(.isPlayable, .hasProtectedContent),
              playable, !protected,
              let track = try? await asset.loadTracks(withMediaType: .video).first
        else { return false }
        return (try? await track.load(.isDecodable)) == true
    }

    private static func isReadableGIF(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0
        else { return false }
        return CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
            && CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
    }

    private static func gifThumbnail(_ url: URL) throws -> CGImage {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }

    private static func videoThumbnail(_ url: URL) async throws -> CGImage {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: thumbnailSize, height: thumbnailSize)
        // One second in, because many videos open on a black frame.
        let duration = try await asset.load(.duration).seconds
        let time = CMTime(seconds: duration.isFinite ? min(1, duration / 2) : 0, preferredTimescale: 600)
        return try await generator.image(at: time).image
    }
}

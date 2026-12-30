import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Temporary folder holding the library root and the source files; deleted with the instance.
final class Sandbox: Sendable {
    let folder: URL
    let root: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(component: "AnimatedBGTests-\(UUID().uuidString)")
        root = folder.appending(component: "Library")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
        try? FileManager.default.removeItem(at: folder)
    }

    var index: URL { root.appending(component: "library.json") }
    var settings: URL { root.appending(component: "settings.json") }

    func write(_ data: Data, _ name: String) throws -> URL {
        let url = folder.appending(component: name)
        try data.write(to: url)
        return url
    }

    func contents(_ subfolder: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.appending(component: subfolder).path)
    }

    func setRootWritable(_ writable: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: writable ? 0o755 : 0o555], ofItemAtPath: root.path)
    }

    func makeGIF(_ name: String = "anim.gif", frames: Int = 3, width: Int = 64, height: Int = 48) throws -> URL {
        let url = folder.appending(component: name)
        let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames, nil)!
        for frame in 0..<frames {
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.setFillColor(red: CGFloat(frame) / CGFloat(frames), green: 0.5, blue: 0.2, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            CGImageDestinationAddImage(output, context.makeImage()!, nil)
        }
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }

    func makeVideo(
        _ name: String = "clip.mp4", type: AVFileType = .mp4, width: Int = 320, height: Int = 240, rotated: Bool = false
    ) async throws -> URL {
        let url = folder.appending(component: name)
        let writer = try AVAssetWriter(outputURL: url, fileType: type)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        if rotated { input.transform = CGAffineTransform(rotationAngle: .pi / 2) }
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error! }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error! }
        return url
    }
}

func pixelSize(of url: URL) -> CGSize? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          CGImageSourceGetType(source) as String? == UTType.jpeg.identifier,
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    return CGSize(width: image.width, height: image.height)
}

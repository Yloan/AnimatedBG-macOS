import AnimatedBGCore
import AVFoundation
import ImageIO

/// Turns heavy GIFs into HEVC videos: the Mac decodes these with dedicated hardware, while each
/// frame of a GIF is decoded by the CPU.
enum GIFConverter {
    /// Decoded size above which the engine cannot keep the frames of a GIF in memory.
    static let decodedSizeLimit = 64 * 1024 * 1024
    private static let longestSide = 3840.0

    static func shouldConvert(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 1,
              let size = size(of: source)
        else { return false }
        return Int(size.width * size.height) * 4 * CGImageSourceGetCount(source) > decodedSizeLimit
    }

    static func convert(_ url: URL, to destination: URL) async throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let original = size(of: source)
        else { throw CocoaError(.fileReadCorruptFile) }
        // The space the system uses to show 709 videos; `CGColorSpace.itur_709` has another curve
        // and would give paler colours.
        let attachments = [
            kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
            kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        ] as CFDictionary
        guard let colorSpace = CVImageBufferCreateColorSpaceFromAttachments(attachments)?.takeRetainedValue()
        else { throw CocoaError(.fileWriteUnknown) }
        let scale = min(1, longestSide / max(original.width, original.height))
        // Video encoders only accept even sizes.
        let width = max(2, Int(original.width * scale) / 2 * 2)
        let height = max(2, Int(original.height * scale) / 2 * 2)

        let writer = try AVAssetWriter(outputURL: destination, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.8],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        var time = 0.0
        var written = 0
        for index in 0..<CGImageSourceGetCount(source) {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                try await Task.sleep(for: .milliseconds(5))
            }
            try autoreleasepool {
                // A damaged frame is skipped: the previous one stays on screen longer.
                if let image = CGImageSourceCreateImageAtIndex(source, index, nil) {
                    let buffer = try draw(
                        image, width: width, height: height, colorSpace: colorSpace, pool: adaptor.pixelBufferPool)
                    guard adaptor.append(buffer, withPresentationTime: seconds(time)) else {
                        throw writer.error ?? CocoaError(.fileWriteUnknown)
                    }
                    written += 1
                }
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                time += GIFTiming.delay(
                    gifProperties: properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            }
        }
        guard written > 0 else {
            writer.cancelWriting()
            throw CocoaError(.fileReadCorruptFile)
        }
        // Gives the last frame its duration.
        writer.endSession(atSourceTime: seconds(time))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private static func seconds(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: 600) }

    private static func size(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double,
              width > 0, height > 0
        else { return nil }
        return CGSize(width: width, height: height)
    }

    /// Transparent areas become black, like behind the GIFs that are played as they are.
    private static func draw(
        _ image: CGImage, width: Int, height: Int, colorSpace: CGColorSpace, pool: CVPixelBufferPool?
    ) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created) }
        guard let buffer = created else { throw CocoaError(.fileWriteUnknown) }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(area)
        context.interpolationQuality = .high
        context.draw(image, in: area)
        return buffer
    }
}

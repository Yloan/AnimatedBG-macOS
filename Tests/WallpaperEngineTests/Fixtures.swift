import AnimatedBGCore
import AVFoundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import WallpaperEngine

/// Files generated in a temporary folder, deleted with the object.
final class Fixtures: Sendable {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "engine-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func garbage(_ name: String) throws -> URL {
        let url = folder.appending(path: name)
        try Data("not a media file".utf8).write(to: url)
        return url
    }

    /// One frame per delay, each with its own grey level.
    func gif(delays: [Double], width: Int = 40, height: Int = 20) throws -> URL {
        let url = folder.appending(path: "\(UUID().uuidString).gif")
        let destination = try #require(CGImageDestinationCreateWithURL(
            url as CFURL, UTType.gif.identifier as CFString, delays.count, nil))
        for (index, delay) in delays.enumerated() {
            let context = try #require(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(gray: CGFloat(index) / CGFloat(delays.count), alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let gif = [kCGImagePropertyGIFUnclampedDelayTime: delay, kCGImagePropertyGIFDelayTime: delay]
            CGImageDestinationAddImage(
                destination, try #require(context.makeImage()),
                [kCGImagePropertyGIFDictionary: gif] as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    /// A video at 10 frames per second; its optional audio track is silent.
    func video(frames: Int, withAudio: Bool = false) async throws -> URL {
        let url = folder.appending(path: "\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
        ])
        if withAudio { writer.add(audio) }
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        if withAudio {
            audio.append(try silence(seconds: Double(frames) / 10))
            audio.markAsFinished()
        }
        for index in 0..<frames {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            memset(CVPixelBufferGetBaseAddress(pixels), Int32(index * 20 % 256),
                   CVPixelBufferGetDataSize(pixels))
            CVPixelBufferUnlockBaseAddress(pixels, [])
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: 10))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: 10))
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    private func silence(seconds: Double) throws -> CMSampleBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let count = AVAudioFrameCount(seconds * 44_100)
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        samples.frameLength = count
        var buffer: CMSampleBuffer?
        CMAudioSampleBufferCreateWithPacketDescriptions(
            allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
            formatDescription: format.formatDescription, sampleCount: CMItemCount(count),
            presentationTimeStamp: .zero, packetDescriptions: nil, sampleBufferOut: &buffer)
        let result = try #require(buffer)
        CMSampleBufferSetDataBufferFromAudioBufferList(
            result, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0,
            bufferList: samples.audioBufferList)
        return result
    }
}

func screen(_ id: String, x: CGFloat = 0, width: CGFloat = 200) -> Screen {
    Screen(
        info: DisplayInfo(id: DisplayID(rawValue: id), name: id),
        frame: CGRect(x: x, y: 0, width: width, height: 100), scale: 2)
}

func content(_ url: URL, _ kind: WallpaperKind) -> WallpaperContent {
    WallpaperContent(wallpaperID: UUID(), url: url, kind: kind)
}

@MainActor
func wait(seconds: Double = 5, until condition: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while !condition() {
        if ContinuousClock.now > end { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

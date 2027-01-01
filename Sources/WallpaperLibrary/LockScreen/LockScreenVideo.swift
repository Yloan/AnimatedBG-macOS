import AVFoundation
import VideoToolbox

/// Encodes a video the way macOS expects its own animated wallpapers: HEVC Main 10 with temporal
/// layers. Without these layers, the system player fails when it slows the video down at unlock,
/// and the lock screen stays black from then on.
enum LockScreenVideo {
    /// Short videos are repeated up to this length, long ones are cut at `longest`.
    static let shortest = 120.0
    static let longest = 300.0

    static func write(_ source: URL, to destination: URL, shortest: Double = shortest) async throws {
        let longestSide = Double(PanelSize.longestSide)
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first
        else { throw CocoaError(.fileReadCorruptFile) }
        let (naturalSize, transform, nominalRate) = try await track.load(
            .naturalSize, .preferredTransform, .nominalFrameRate)
        let range = try await track.load(.timeRange)
        let duration = range.duration
        guard duration.seconds > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let frameRate = nominalRate > 0 ? Double(nominalRate) : 30
        // The system player ignores rotation, so rotated videos are redrawn upright.
        let composition = transform.isIdentity
            ? nil : try await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
        let size = composition?.renderSize ?? naturalSize
        let scale = min(1, longestSide / max(size.width, size.height))

        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            // Video encoders only accept even sizes.
            AVVideoWidthKey: max(2, Int(size.width * scale) / 2 * 2),
            AVVideoHeightKey: max(2, Int(size.height * scale) / 2 * 2),
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String,
                AVVideoQualityKey: 0.75,
                AVVideoExpectedSourceFrameRateKey: frameRate,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
                kVTCompressionPropertyKey_BaseLayerFrameRate as String: frameRate / 2,
            ],
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        // A whole number of repetitions avoids a jump when macOS starts the video again.
        let repetitions = max(1, Int((shortest / duration.seconds).rounded(.up)))
        let end = min(
            CMTimeMultiply(duration, multiplier: Int32(repetitions)), CMTime(seconds: longest, preferredTimescale: 600))
        do {
            for repetition in 0..<repetitions {
                let shift = CMTimeMultiply(duration, multiplier: Int32(repetition)) - range.start
                let reader = try AVAssetReader(asset: asset)
                let output = output(for: track, composition: composition)
                reader.add(output)
                guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
                while let sample = output.copyNextSampleBuffer() {
                    guard CMSampleBufferGetImageBuffer(sample) != nil else { continue }
                    let time = sample.presentationTimeStamp + shift
                    if time >= end { break }
                    while !input.isReadyForMoreMediaData {
                        try await Task.sleep(for: .milliseconds(5))
                        guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                    }
                    let timing = CMSampleTimingInfo(
                        duration: sample.duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)
                    guard input.append(try CMSampleBuffer(copying: sample, withNewTiming: [timing]))
                    else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                }
                if reader.status == .failed { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
                reader.cancelReading()
            }
        } catch {
            writer.cancelWriting()
            throw error
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private static func output(for track: AVAssetTrack, composition: AVVideoComposition?) -> AVAssetReaderOutput {
        let settings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]
        guard let composition else { return AVAssetReaderTrackOutput(track: track, outputSettings: settings) }
        let output = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: settings)
        output.videoComposition = composition
        return output
    }
}

import AVFoundation
import VideoToolbox

/// Makes a smaller copy of videos larger than the screen: decoding 4K costs several times more
/// energy, for pixels that the screen cannot show.
enum VideoReducer {
    static func isNeeded(_ url: URL, longestSide: Int) async -> Bool {
        guard let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize)
        else { return false }
        return max(size.width, size.height) > Double(longestSide)
    }

    /// Keeps the frame rate, the rotation, the colours and the sound.
    static func reduce(_ source: URL, to destination: URL, longestSide: Int) async throws {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first
        else { throw CocoaError(.fileReadCorruptFile) }
        let (size, transform, rate, formats) = try await track.load(
            .naturalSize, .preferredTransform, .nominalFrameRate, .formatDescriptions)
        let duration = try await asset.load(.duration)
        let depth = formats.first.flatMap {
            CMFormatDescriptionGetExtension($0, extensionKey: kCMFormatDescriptionExtension_BitsPerComponent) as? Int
        } ?? 8
        let scale = min(1, Double(longestSide) / max(size.width, size.height))

        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            // Video encoders only accept even sizes.
            AVVideoWidthKey: max(2, Int(size.width * scale) / 2 * 2),
            AVVideoHeightKey: max(2, Int(size.height * scale) / 2 * 2),
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: (depth > 8
                    ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String,
                AVVideoQualityKey: 0.75,
                AVVideoExpectedSourceFrameRateKey: rate > 0 ? Double(rate) : 30,
            ],
        ])
        video.transform = transform
        let pixelFormat = depth > 8
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        var pairs: [(output: AVAssetReaderOutput, input: AVAssetWriterInput)] = [(
            AVAssetReaderTrackOutput(
                track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]),
            video
        )]
        if let sound = try await asset.loadTracks(withMediaType: .audio).first {
            let format = try await sound.load(.formatDescriptions).first
            pairs.append((
                AVAssetReaderTrackOutput(track: sound, outputSettings: nil),
                AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: format)
            ))
        }
        for pair in pairs {
            reader.add(pair.output)
            writer.add(pair.input)
        }
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        do {
            while !pairs.isEmpty {
                guard let index = pairs.firstIndex(where: { $0.input.isReadyForMoreMediaData }) else {
                    guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                    try await Task.sleep(for: .milliseconds(5))
                    continue
                }
                if let sample = pairs[index].output.copyNextSampleBuffer() {
                    guard pairs[index].input.append(sample)
                    else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                } else {
                    pairs[index].input.markAsFinished()
                    pairs.remove(at: index)
                }
            }
            guard reader.status == .completed else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        writer.endSession(atSourceTime: duration)
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}

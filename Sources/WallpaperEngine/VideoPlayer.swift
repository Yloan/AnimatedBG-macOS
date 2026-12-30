import AnimatedBGCore
import AVFoundation

@MainActor
final class VideoPlayer: ContentPlayer {
    var layer: CALayer { playerLayer }
    var onLoaded: ((Bool) -> Void)?

    let player = AVQueuePlayer()
    let playerLayer = AVPlayerLayer()
    private(set) var looper: AVPlayerLooper?
    private var isPaused = false
    private var hasLoaded = false
    private var loading: Task<Void, Never>?
    private var observations: [NSKeyValueObservation] = []

    init(url: URL) {
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.isMuted = true
        playerLayer.player = player
        playerLayer.backgroundColor = .black
        playerLayer.masksToBounds = true
        loading = Task { [weak self] in
            let asset = AVURLAsset(url: url)
            let range = await Self.loopRange(of: asset)
            guard !Task.isCancelled else { return }
            self?.start(asset, range: range)
        }
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        applyPause()
    }

    func setScaling(_ mode: ScalingMode) { playerLayer.videoGravity = mode.videoGravity }

    func setAudio(muted: Bool, volume: Double) {
        player.isMuted = muted
        player.volume = Float(volume)
    }

    func setPixelSize(_ size: CGSize) {}

    func stop() {
        loading?.cancel()
        observations = []
        looper?.disableLooping()
        looper = nil
        player.pause()
        player.removeAllItems()
        playerLayer.player = nil
    }

    /// The video track's range: an audio track that lasts longer would freeze the image at each
    /// loop. `nil` when there is nothing to play, which `AVPlayerLooper` must never be given.
    private static func loopRange(of asset: AVURLAsset) async -> CMTimeRange? {
        guard let isPlayable = try? await asset.load(.isPlayable), isPlayable,
              let track = try? await asset.loadTracks(withMediaType: .video).first,
              let range = try? await track.load(.timeRange),
              range.duration.isNumeric, range.duration > .zero
        else { return nil }
        return range
    }

    private func start(_ asset: AVURLAsset, range: CMTimeRange?) {
        guard let range else { return fail() }
        let looper = AVPlayerLooper(
            player: player, templateItem: AVPlayerItem(asset: asset), timeRange: range)
        self.looper = looper
        // KVO may report from any thread.
        observations = [
            looper.observe(\.status, options: .initial) { [weak self] looper, _ in
                guard looper.status == .failed else { return }
                Task { @MainActor in self?.fail() }
            },
            playerLayer.observe(\.isReadyForDisplay, options: .initial) { [weak self] layer, _ in
                guard layer.isReadyForDisplay else { return }
                Task { @MainActor in self?.finishLoading() }
            },
        ]
        applyPause()
    }

    private func applyPause() {
        guard looper != nil else { return }
        if isPaused { player.pause() } else { player.play() }
    }

    private func fail() {
        log.error("Video cannot be played")
        stop()
        onLoaded?(false)
    }

    private func finishLoading() {
        guard !hasLoaded else { return }
        hasLoaded = true
        onLoaded?(true)
    }
}

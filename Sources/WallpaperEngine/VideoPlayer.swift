import AnimatedBGCore
import AVFoundation

/// Shows a `VideoSource` on one display.
@MainActor
final class VideoPlayer: ContentPlayer {
    var layer: CALayer { playerLayer }
    var onLoaded: ((Bool) -> Void)?

    let source: VideoSource
    let playerLayer = AVPlayerLayer()
    private var hasLoaded = false
    private var observation: NSKeyValueObservation?

    init(url: URL) {
        source = .shared(for: url)
        playerLayer.player = source.player
        playerLayer.backgroundColor = .black
        playerLayer.masksToBounds = true
        source.join(self) { [weak self] in self?.fail() }
        // KVO may report from any thread.
        observation = playerLayer.observe(\.isReadyForDisplay, options: .initial) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor in self?.finishLoading() }
        }
    }

    func setPaused(_ paused: Bool) { source.update(self) { $0.isPlaying = !paused } }

    func setScaling(_ mode: ScalingMode) { playerLayer.videoGravity = mode.videoGravity }

    func setAudio(muted: Bool, volume: Double) {
        source.update(self) {
            $0.isMuted = muted
            $0.volume = volume
        }
    }

    func setPixelSize(_ size: CGSize) {}

    func stop() {
        observation = nil
        source.leave(self)
        playerLayer.player = nil
    }

    private func fail() {
        stop()
        onLoaded?(false)
    }

    private func finishLoading() {
        guard !hasLoaded else { return }
        hasLoaded = true
        onLoaded?(true)
    }
}

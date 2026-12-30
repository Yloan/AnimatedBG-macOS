import AnimatedBGCore
import QuartzCore

@MainActor
final class GIFPlayer: ContentPlayer {
    let layer = CALayer()
    var onLoaded: ((Bool) -> Void)?

    /// Next frame to show; kept while paused.
    private(set) var nextFrame = 0
    private let decoder: GIFDecoder
    private var isPaused = false
    /// `nil` while paused, so that nothing runs.
    private var playback: Task<Void, Never>?

    init(url: URL, pixelSize: CGSize) {
        decoder = GIFDecoder(url: url, pixelSize: pixelSize)
        layer.backgroundColor = .black
        layer.masksToBounds = true
        layer.contentsGravity = ScalingMode.fill.contentsGravity
        // No implicit cross-fade between frames.
        layer.actions = ["contents": NSNull(), "contentsGravity": NSNull()]
        startPlayback()
    }

    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        // The first frame is shown even when paused; the loop then stops by itself.
        if paused && layer.contents == nil { return }
        playback?.cancel()
        playback = nil
        if !paused { startPlayback() }
    }

    func setScaling(_ mode: ScalingMode) { layer.contentsGravity = mode.contentsGravity }

    func setAudio(muted: Bool, volume: Double) {}

    func setPixelSize(_ size: CGSize) {
        Task { [decoder] in await decoder.setPixelSize(size) }
    }

    func stop() {
        playback?.cancel()
        playback = nil
        layer.contents = nil
    }

    private func startPlayback() {
        playback = Task { [weak self] in await self?.play() }
    }

    /// Decodes one frame ahead, then waits for its time.
    private func play() async {
        let clock = ContinuousClock()
        let frameCount = await decoder.frameCount
        guard !Task.isCancelled else { return }
        guard frameCount > 0 else { return finishLoading(false) }

        var deadline = clock.now
        while true {
            let frame = await decoder.frame(at: nextFrame)
            try? await clock.sleep(until: deadline)
            guard !Task.isCancelled else { return }

            if let image = frame.image { layer.contents = image }
            nextFrame = (nextFrame + 1) % frameCount
            // A late frame delays the following ones instead of making them rush.
            deadline = max(deadline, clock.now - .milliseconds(20)) + .seconds(frame.delay)

            if layer.contents != nil {
                finishLoading(true)
                if isPaused || frameCount == 1 { return }
            } else if nextFrame == 0 {
                return finishLoading(false)
            }
        }
    }

    private func finishLoading(_ succeeded: Bool) {
        if !succeeded { log.error("GIF cannot be played") }
        onLoaded?(succeeded)
        onLoaded = nil
    }
}

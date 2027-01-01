import AnimatedBGCore
import QuartzCore

@MainActor
final class GIFPlayer: ContentPlayer {
    let layer = CALayer()
    var onLoaded: ((Bool) -> Void)?

    /// Next frame to show.
    private(set) var nextFrame = 0
    private let decoder: GIFDecoder
    private let time: () -> Double
    private var isPaused = false
    /// `nil` while paused, so that nothing runs.
    private var playback: Task<Void, Never>?

    /// `time` is the one followed by the loop, see `WallpaperClock`.
    init(url: URL, pixelSize: CGSize, time: @escaping () -> Double = { WallpaperClock.now }) {
        self.time = time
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
        let ends = await decoder.frameEnds
        guard !Task.isCancelled else { return }
        guard let duration = ends.last else { return finishLoading(false) }

        var deadline = clock.now
        var followsClock = false
        var damagedFrames = 0
        while true {
            // Time left for the frame, when it is joined midway.
            var remaining: Double?
            if !followsClock {
                let position = WallpaperClock.position(duration: duration, at: time())
                nextFrame = ends.firstIndex { $0 > position } ?? 0
                remaining = ends[nextFrame] - position
                deadline = clock.now
                followsClock = true
            }
            let frame = await decoder.frame(at: nextFrame)
            try? await clock.sleep(until: deadline)
            guard !Task.isCancelled else { return }

            if let image = frame.image { layer.contents = image } else { damagedFrames += 1 }
            nextFrame = (nextFrame + 1) % ends.count
            // A late frame delays the following ones instead of making them rush.
            deadline = max(deadline, clock.now - .milliseconds(20)) + .seconds(remaining ?? frame.delay)
            if nextFrame == 0 {
                // Each loop starts on time again.
                let position = WallpaperClock.position(duration: duration, at: time())
                let untilLoop = WallpaperClock.offset(from: position, to: 0, duration: duration)
                let shift = clock.now + .seconds(untilLoop) - deadline
                if abs(shift / .seconds(1)) < 0.25 { deadline += shift } else { followsClock = false }
            }

            if layer.contents != nil {
                finishLoading(true)
                if isPaused || ends.count == 1 { return }
            } else if damagedFrames >= ends.count {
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

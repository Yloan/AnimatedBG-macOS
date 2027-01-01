import AnimatedBGCore
import AVFoundation

/// A looping video shared by all the displays that show the same file, so that it is decoded once.
/// It plays as long as one of them needs it, in step with `WallpaperClock`.
@MainActor
final class VideoSource {
    struct Demand {
        var isPlaying = true
        var isMuted = true
        var volume = 0.0
        var onFailure: @MainActor () -> Void
    }

    private struct WeakSource { weak var source: VideoSource? }
    private static var active: [URL: WeakSource] = [:]

    static func shared(for url: URL) -> VideoSource {
        if let source = active[url]?.source { return source }
        let source = VideoSource(url: url)
        active[url] = WeakSource(source: source)
        return source
    }

    let player = AVQueuePlayer()
    private(set) var looper: AVPlayerLooper?
    private let url: URL
    private var demands: [ObjectIdentifier: Demand] = [:]
    private var loading: Task<Void, Never>?
    private var range: CMTimeRange?
    private var syncing: Task<Void, Never>?
    /// A seek is only tried once: if it lands beside the target, the speed makes up for the rest.
    private var hasSought = false
    private var looperObservation: NSKeyValueObservation?
    private var trackObservations: [NSKeyValueObservation] = []

    private init(url: URL) {
        self.url = url
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.isMuted = true
        loading = Task { [weak self] in
            let asset = AVURLAsset(url: url)
            let range = await Self.loopRange(of: asset)
            guard !Task.isCancelled else { return }
            self?.start(asset, range: range)
        }
    }

    // MARK: Clients

    func join(_ client: AnyObject, onFailure: @escaping @MainActor () -> Void) {
        demands[ObjectIdentifier(client)] = Demand(onFailure: onFailure)
        apply()
    }

    func update(_ client: AnyObject, _ change: (inout Demand) -> Void) {
        guard var demand = demands[ObjectIdentifier(client)] else { return }
        change(&demand)
        demands[ObjectIdentifier(client)] = demand
        apply()
    }

    /// The last client to leave stops the video.
    func leave(_ client: AnyObject) {
        guard demands.removeValue(forKey: ObjectIdentifier(client)) != nil else { return }
        if demands.isEmpty { stop() } else { apply() }
    }

    private func apply() {
        let audible = demands.values.first { $0.isPlaying && !$0.isMuted }
        player.isMuted = audible == nil
        if let audible { player.volume = Float(audible.volume) }
        applyAudioTracks()
        guard looper != nil else { return }
        let shouldPlay = demands.values.contains(where: \.isPlaying)
        if shouldPlay, syncing == nil {
            player.play()
            startSyncing()
        } else if !shouldPlay, syncing != nil {
            stopSyncing()
            player.pause()
            player.currentItem?.cancelPendingSeeks()
        }
    }

    // MARK: Following the clock

    private func startSyncing() {
        hasSought = false
        syncing = Task { [weak self] in
            while !Task.isCancelled, let delay = self?.followClock() {
                try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(delay / 10))
            }
        }
    }

    private func stopSyncing() {
        syncing?.cancel()
        syncing = nil
    }

    /// How late the video is, in seconds; negative when it is early.
    var delay: Double? {
        guard let range, player.currentItem?.status == .readyToPlay, player.currentTime().isNumeric else { return nil }
        let duration = range.duration.seconds
        return WallpaperClock.offset(
            from: (player.currentTime() - range.start).seconds,
            to: WallpaperClock.position(duration: duration), duration: duration)
    }

    /// Corrects the position and returns the time to wait before the next check.
    private func followClock() -> Double {
        guard player.timeControlStatus == .playing, let delay else { return 0.1 }
        if abs(delay) > 0.5, !hasSought {
            seekToClock()
            return 0.5
        }
        guard abs(delay) > 0.03 else {
            hasSought = false
            if player.rate != 1 { player.rate = 1 }
            return 15
        }
        // At most 10 % faster or slower, which cannot be noticed.
        let change = min(max(delay / 2, -0.1), 0.1)
        player.rate = Float(1 + change)
        return min(delay / change, 5)
    }

    private func seekToClock() {
        guard let range, range.duration.seconds > 1 else { return }
        hasSought = true
        // The usual duration of a seek, when playing.
        let lead = player.rate == 0 ? 0 : 0.15
        let position = WallpaperClock.position(
            duration: range.duration.seconds, at: WallpaperClock.now + lead)
        player.seek(
            to: range.start + CMTime(seconds: position, preferredTimescale: 600),
            toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// A muted player still keeps the audio output running, which costs energy and prevents the
    /// Mac from going to sleep by itself: its audio tracks must be disabled too.
    private func applyAudioTracks() {
        for item in looper?.loopingPlayerItems ?? [] {
            for track in item.tracks where track.assetTrack?.mediaType == .audio {
                if track.isEnabled == player.isMuted { track.isEnabled = !player.isMuted }
            }
        }
    }

    // MARK: Loading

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
        self.range = range
        // KVO may report from any thread.
        looperObservation = looper.observe(\.status, options: .initial) { [weak self] looper, _ in
            let status = looper.status
            Task { @MainActor in
                switch status {
                case .failed: self?.fail()
                case .ready:
                    self?.observeTracks()
                    self?.seekToClock()
                default: break
                }
            }
        }
        apply()
    }

    /// Each copy made by the looper gets its tracks when it is loaded.
    private func observeTracks() {
        trackObservations = (looper?.loopingPlayerItems ?? []).map { item in
            item.observe(\.tracks, options: .initial) { [weak self] _, _ in
                Task { @MainActor in self?.applyAudioTracks() }
            }
        }
    }

    private func fail() {
        log.error("Video cannot be played")
        let clients = demands.values
        demands = [:]
        stop()
        clients.forEach { $0.onFailure() }
    }

    private func stop() {
        // A new request for this file must not get a stopped source.
        if Self.active[url]?.source === self { Self.active[url] = nil }
        loading?.cancel()
        stopSyncing()
        looperObservation = nil
        trackObservations = []
        looper?.disableLooping()
        looper = nil
        player.pause()
        player.removeAllItems()
    }
}

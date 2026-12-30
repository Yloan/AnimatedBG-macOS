import AnimatedBGCore
import AVFoundation
import Testing
@testable import WallpaperEngine

@Suite struct GIFDecoderTests {
    @Test(arguments: [(0, 0.1), (0.01, 0.1), (0.02, 0.02), (0.05, 0.05), (1.5, 1.5)])
    func veryShortDelaysBecomeATenthOfASecond(raw: Double, expected: Double) {
        #expect(GIFTiming.delay(gifProperties: [kCGImagePropertyGIFUnclampedDelayTime: raw]) == expected)
        #expect(GIFTiming.delay(gifProperties: [kCGImagePropertyGIFDelayTime: raw]) == expected)
    }

    @Test func missingDelayBecomesATenthOfASecond() {
        #expect(GIFTiming.delay(gifProperties: nil) == 0.1)
    }

    @Test func framesAreNeverLargerThanTheDisplayNeeds() {
        let display = CGSize(width: 100, height: 100)
        // Covers the display with the shorter side.
        #expect(GIFDecoder.maxPixelSize(image: CGSize(width: 400, height: 200), display: display) == 200)
        #expect(GIFDecoder.maxPixelSize(image: CGSize(width: 40, height: 20), display: display) == 40)
        #expect(GIFDecoder.maxPixelSize(image: .zero, display: display) == 100)
    }

    @Test func readsFramesAndDelaysFromAFile() async throws {
        let fixtures = try Fixtures()
        let decoder = GIFDecoder(
            url: try fixtures.gif(delays: [0.01, 0.05, 0.3], width: 400, height: 200),
            pixelSize: CGSize(width: 100, height: 100))
        #expect(await decoder.frameCount == 3)
        var delays: [Double] = []
        for index in 0..<3 {
            let frame = await decoder.frame(at: index)
            #expect(frame.image?.width == 200)
            #expect(frame.image?.height == 100)
            delays.append(frame.delay)
        }
        #expect(delays == [0.1, 0.05, 0.3])
    }
}

@MainActor
@Suite(.serialized) struct GIFPlayerTests {
    let fixtures = try! Fixtures()
    let size = CGSize(width: 100, height: 100)

    @Test func loopsForever() async throws {
        let player = GIFPlayer(url: try fixtures.gif(delays: [0.02, 0.02, 0.02]), pixelSize: size)
        defer { player.stop() }
        for _ in 0..<2 {
            #expect(await wait { player.nextFrame == 2 })
            #expect(await wait { player.nextFrame == 0 })
        }
    }

    @Test func respectsFrameDelays() async throws {
        let player = GIFPlayer(url: try fixtures.gif(delays: [0.4, 0.02]), pixelSize: size)
        defer { player.stop() }
        #expect(await wait { player.nextFrame == 1 })
        let start = ContinuousClock.now
        #expect(await wait { player.nextFrame == 0 })
        #expect(ContinuousClock.now - start > .milliseconds(300))
    }

    @Test func pauseKeepsThePosition() async throws {
        let player = GIFPlayer(url: try fixtures.gif(delays: Array(repeating: 0.05, count: 20)), pixelSize: size)
        defer { player.stop() }
        #expect(await wait { player.nextFrame == 4 })
        player.setPaused(true)
        let position = player.nextFrame
        try await Task.sleep(for: .milliseconds(200))
        #expect(player.nextFrame == position)
        player.setPaused(false)
        #expect(await wait { player.nextFrame == position + 1 })
    }

    @Test func showsOneFrameWhenPausedFromTheStart() async throws {
        let player = GIFPlayer(url: try fixtures.gif(delays: [0.02, 0.02, 0.02]), pixelSize: size)
        defer { player.stop() }
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        player.setPaused(true)
        #expect(await wait { !loaded.isEmpty })
        try await Task.sleep(for: .milliseconds(150))
        #expect(loaded == [true])
        #expect(player.layer.contents != nil)
        #expect(player.nextFrame == 1)
    }

    @Test func reportsAnUnreadableFile() async throws {
        let player = GIFPlayer(url: try fixtures.garbage("bad.gif"), pixelSize: size)
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        #expect(await wait { !loaded.isEmpty })
        #expect(loaded == [false])
    }
}

@MainActor
@Suite(.serialized) struct VideoPlayerTests {
    let fixtures = try! Fixtures()

    @Test func loopsAndLetsTheDisplaySleep() async throws {
        let player = VideoPlayer(url: try await fixtures.video(frames: 5))
        defer { player.stop() }
        #expect(!player.source.player.preventsDisplaySleepDuringVideoPlayback)
        #expect(await wait(seconds: 15) { (player.source.looper?.loopCount ?? 0) >= 2 })
        #expect(player.source.player.rate == 1)
    }

    @Test func pauseBeforeLoadingShowsAFrameAndKeepsThePosition() async throws {
        let player = VideoPlayer(url: try await fixtures.video(frames: 50))
        defer { player.stop() }
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        player.setPaused(true)
        #expect(await wait(seconds: 15) { !loaded.isEmpty })
        #expect(loaded == [true])
        #expect(player.source.player.rate == 0)

        player.setPaused(false)
        #expect(await wait(seconds: 15) { player.source.player.currentTime().seconds > 0.3 })
        player.setPaused(true)
        let position = player.source.player.currentTime().seconds
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(player.source.player.currentTime().seconds - position) < 0.1)
    }

    @Test func reportsAnUnreadableFile() async throws {
        let player = VideoPlayer(url: try fixtures.garbage("bad.mp4"))
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        #expect(await wait(seconds: 15) { !loaded.isEmpty })
        #expect(loaded == [false])
        #expect(player.source.looper == nil)
    }

    @Test func displaysShareOneDecoder() async throws {
        let url = try await fixtures.video(frames: 50)
        let first = VideoPlayer(url: url), second = VideoPlayer(url: url)
        defer { first.stop(); second.stop() }
        #expect(first.source === second.source)
        let player = first.source.player
        #expect(await wait(seconds: 15) { player.rate == 1 })
        first.setPaused(true)
        #expect(player.rate == 1)
        second.setPaused(true)
        #expect(player.rate == 0)

        // A display that joins a paused video still gets an image.
        let third = VideoPlayer(url: url)
        third.setPaused(true)
        var loaded: [Bool] = []
        third.onLoaded = { loaded.append($0) }
        #expect(await wait(seconds: 15) { loaded == [true] })
        #expect(player.rate == 0)
        third.stop()

        second.setPaused(false)
        first.stop()
        #expect(player.rate == 1)
        second.stop()
        #expect(player.rate == 0 && player.items().isEmpty)
        let next = VideoPlayer(url: url)
        defer { next.stop() }
        #expect(next.source !== first.source)
    }

    @Test func mutedVideoDoesNotUseTheAudioOutput() async throws {
        let player = VideoPlayer(url: try await fixtures.video(frames: 20, withAudio: true))
        defer { player.stop() }
        func audioTracks() -> [Bool] {
            (player.source.looper?.loopingPlayerItems ?? []).flatMap(\.tracks)
                .filter { $0.assetTrack?.mediaType == .audio }.map(\.isEnabled)
        }
        #expect(await wait(seconds: 15) { !audioTracks().isEmpty && !audioTracks().contains(true) })
        player.setAudio(muted: false, volume: 0)
        #expect(!audioTracks().contains(false))
        player.setAudio(muted: true, volume: 0)
        #expect(!audioTracks().contains(true))
    }
}

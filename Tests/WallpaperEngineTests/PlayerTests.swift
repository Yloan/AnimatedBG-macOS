import AnimatedBGCore
import AVFoundation
import Testing
@testable import WallpaperEngine

@Suite struct GIFDecoderTests {
    @Test(arguments: [(0, 0.1), (0.01, 0.1), (0.02, 0.02), (0.05, 0.05), (1.5, 1.5)])
    func veryShortDelaysBecomeATenthOfASecond(raw: Double, expected: Double) {
        #expect(GIFDecoder.delay(gifProperties: [kCGImagePropertyGIFUnclampedDelayTime: raw]) == expected)
        #expect(GIFDecoder.delay(gifProperties: [kCGImagePropertyGIFDelayTime: raw]) == expected)
    }

    @Test func missingDelayBecomesATenthOfASecond() {
        #expect(GIFDecoder.delay(gifProperties: nil) == 0.1)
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
        #expect(!player.player.preventsDisplaySleepDuringVideoPlayback)
        #expect(await wait(seconds: 15) { (player.looper?.loopCount ?? 0) >= 2 })
        #expect(player.player.rate == 1)
    }

    @Test func pauseBeforeLoadingShowsAFrameAndKeepsThePosition() async throws {
        let player = VideoPlayer(url: try await fixtures.video(frames: 50))
        defer { player.stop() }
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        player.setPaused(true)
        #expect(await wait(seconds: 15) { !loaded.isEmpty })
        #expect(loaded == [true])
        #expect(player.player.rate == 0)

        player.setPaused(false)
        #expect(await wait(seconds: 15) { player.player.currentTime().seconds > 0.3 })
        player.setPaused(true)
        let position = player.player.currentTime().seconds
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(player.player.currentTime().seconds - position) < 0.1)
    }

    @Test func reportsAnUnreadableFile() async throws {
        let player = VideoPlayer(url: try fixtures.garbage("bad.mp4"))
        var loaded: [Bool] = []
        player.onLoaded = { loaded.append($0) }
        #expect(await wait(seconds: 15) { !loaded.isEmpty })
        #expect(loaded == [false])
        #expect(player.looper == nil)
    }
}

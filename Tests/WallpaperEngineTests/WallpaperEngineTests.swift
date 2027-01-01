import AnimatedBGCore
import AppKit
import AVFoundation
import Testing
@testable import WallpaperEngine

@MainActor
@Suite(.serialized) final class EngineTests {
    let fixtures = try! Fixtures()
    let a = DisplayID(rawValue: "a")
    let b = DisplayID(rawValue: "b")
    var connected = [screen("a"), screen("b", x: 200)]
    var occluded: Set<NSWindow> = []
    lazy var engine = DesktopWallpaperEngine(
        readScreens: { [unowned self] in connected }, showsWindows: false,
        isOccluded: { [unowned self] in occluded.contains($0) })

    func changeScreens(_ screens: [Screen]) {
        connected = screens
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func gif() throws -> WallpaperContent { content(try fixtures.gif(delays: [0.05, 0.05]), .gif) }

    @Test func windowSitsBehindTheIconsAndIgnoresTheMouse() throws {
        defer { engine.tearDown() }
        engine.setContent(try gif(), for: b)
        let window = try #require(engine.surfaces[b]?.window)
        #expect(window.frame == connected[1].frame)
        #expect(window.level.rawValue < Int(CGWindowLevelForKey(.desktopIconWindow)))
        #expect(window.ignoresMouseEvents && !window.canBecomeKey && !window.canBecomeMain)
        #expect(window.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .stationary]))
        #expect(engine.surfaces[a] == nil)
    }

    @Test func reportsTheDisplayWhoseVisibilityChanged() throws {
        defer { engine.tearDown() }
        engine.setContent(try gif(), for: a)
        engine.setContent(try gif(), for: b)
        var reports: [DisplayID] = []
        engine.onVisibilityChanged = { reports.append($0) }
        let window = try #require(engine.surfaces[b]?.window)
        occluded = [window]
        for object in [window, NSWindow()] {
            NotificationCenter.default.post(
                name: NSWindow.didChangeOcclusionStateNotification, object: object)
        }
        #expect(reports == [b])
        #expect(engine.hiddenDisplays == [b])
    }

    @Test func equalContentDoesNotRestart() throws {
        defer { engine.tearDown() }
        let first = try gif()
        engine.setContent(first, for: a)
        let surface = engine.surfaces[a]
        engine.setContent(first, for: a)
        #expect(engine.surfaces[a] === surface)
        engine.setContent(try gif(), for: a)
        #expect(engine.surfaces[a] !== surface)
    }

    @Test func nilContentAndTearDownFreeEverything() async throws {
        engine.setContent(try gif(), for: a)
        engine.setContent(content(try await fixtures.video(frames: 5), .video), for: b)
        weak let gifSurface = engine.surfaces[a]
        weak let videoSurface = engine.surfaces[b]
        engine.setContent(nil, for: a)
        #expect(engine.surfaces[a] == nil)
        engine.tearDown()
        #expect(engine.surfaces.isEmpty)
        #expect(await wait { gifSurface == nil && videoSurface == nil })
    }

    @Test func earlierSettingsApplyToLaterContent() async throws {
        defer { engine.tearDown() }
        engine.setPaused(true, for: a)
        engine.setScaling(.fit)
        engine.setAudio(muted: false, volume: 0.25)
        engine.setContent(content(try await fixtures.video(frames: 20), .video), for: a)
        engine.setContent(content(try await fixtures.video(frames: 20), .video), for: b)
        let paused = try #require(engine.surfaces[a]?.player as? VideoPlayer)
        let playing = try #require(engine.surfaces[b]?.player as? VideoPlayer)
        #expect(paused.playerLayer.videoGravity == .resizeAspect)
        #expect(playing.source.player.volume == 0.25)
        #expect(await wait(seconds: 15) { playing.source.player.rate == 1 && paused.source.looper != nil })
        #expect(paused.source.player.rate == 0)

        // The pause survives a content change.
        engine.setContent(content(try fixtures.gif(delays: Array(repeating: 0.05, count: 40)), .gif), for: a)
        let gifPlayer = try #require(engine.surfaces[a]?.player as? GIFPlayer)
        #expect(gifPlayer.layer.contentsGravity == .resizeAspect)
        #expect(await wait { gifPlayer.layer.contents != nil })
        // The first image depends on the time of day.
        let position = gifPlayer.nextFrame
        try await Task.sleep(for: .milliseconds(200))
        #expect(gifPlayer.nextFrame == position)
    }

    @Test func onlyOneDisplayEmitsSound() async throws {
        defer { engine.tearDown() }
        engine.setAudio(muted: false, volume: 0.1)
        engine.setContent(content(try await fixtures.video(frames: 5), .video), for: b)
        #expect(engine.audibleDisplay == b)
        engine.setContent(content(try await fixtures.video(frames: 5), .video), for: a)
        let main = try #require(engine.surfaces[a]?.player as? VideoPlayer).source.player
        let other = try #require(engine.surfaces[b]?.player as? VideoPlayer).source.player
        #expect(engine.audibleDisplay == a)
        #expect(!main.isMuted && other.isMuted)
        engine.setPaused(true, for: a)
        #expect(engine.audibleDisplay == b)
        #expect(!other.isMuted)
        engine.setAudio(muted: true, volume: 0.1)
        #expect(other.isMuted)
    }

    @Test func followsScreenChanges() throws {
        defer { engine.tearDown() }
        var reports: [[DisplayInfo]] = []
        engine.onDisplaysChanged = { reports.append($0) }
        engine.setContent(try gif(), for: a)
        engine.setContent(try gif(), for: b)

        changeScreens(connected)
        #expect(reports.isEmpty)

        // A new resolution moves the window without reporting new displays.
        changeScreens([screen("a", width: 300), screen("b", x: 200)])
        #expect(engine.surfaces[a]?.window.frame.width == 300)
        #expect(reports.isEmpty)

        changeScreens([screen("a", width: 300)])
        #expect(engine.surfaces[b] == nil)
        #expect(reports.map { $0.map(\.id) } == [[a]])

        changeScreens([screen("a", width: 300), screen("b", x: 300)])
        #expect(reports.count == 2)
        engine.setContent(try gif(), for: b)
        #expect(engine.surfaces[b]?.window.frame.minX == 300)
    }

    @Test func mirroredScreensCountOnce() {
        #expect(Screen.unique([screen("a"), screen("a", x: 200), screen("b")]) == [screen("a"), screen("b")])
    }

    @Test func scalingModesMapToGravity() {
        #expect(ScalingMode.allCases.map(\.videoGravity) == [.resizeAspectFill, .resizeAspect, .resize])
        #expect(ScalingMode.allCases.map(\.contentsGravity) == [.resizeAspectFill, .resizeAspect, .resize])
    }
}

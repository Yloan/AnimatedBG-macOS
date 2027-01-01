import Foundation
import Testing
@testable import AnimatedBGCore

@MainActor final class FakeEngine: WallpaperRendering {
    var displays = [DisplayInfo(id: DisplayID(rawValue: "A"), name: "A"), DisplayInfo(id: DisplayID(rawValue: "B"), name: "B")]
    var onDisplaysChanged: (([DisplayInfo]) -> Void)?
    var hiddenDisplays: Set<DisplayID> = []
    var onVisibilityChanged: ((DisplayID) -> Void)?
    var content: [DisplayID: WallpaperContent] = [:]
    var paused: [DisplayID: Bool] = [:]
    func setContent(_ c: WallpaperContent?, for display: DisplayID) { content[display] = c }
    func setPaused(_ p: Bool, for display: DisplayID) { paused[display] = p }
    func setScaling(_ mode: ScalingMode) {}
    func setAudio(muted: Bool, volume: Double) {}
    func tearDown() {}
    func setHidden(_ hidden: Bool, _ d: DisplayID) {
        if hidden { hiddenDisplays.insert(d) } else { hiddenDisplays.remove(d) }
        onVisibilityChanged?(d)
    }
}

@MainActor final class FakeLibrary: WallpaperLibraryProviding {
    var wallpapers: [Wallpaper] = []
    var onChange: (([Wallpaper]) -> Void)?
    func importFile(at url: URL) async throws -> Wallpaper {
        guard url.pathExtension == "mp4" else { throw LibraryError.unsupportedFormat(url.pathExtension) }
        let w = Wallpaper(name: url.lastPathComponent, kind: .video, fileName: url.lastPathComponent)
        wallpapers.insert(w, at: 0)
        onChange?(wallpapers)
        return w
    }
    func remove(id: UUID) throws { wallpapers.removeAll { $0.id == id }; onChange?(wallpapers) }
    func rename(id: UUID, to name: String) throws {}
    func fileURL(for w: Wallpaper) -> URL { URL(fileURLWithPath: "/lib/\(w.fileName)") }
    func thumbnailURL(for w: Wallpaper) -> URL? { URL(fileURLWithPath: "/thumbs/\(w.fileName)") }
}

@MainActor final class FakeStore: SettingsStoring {
    var saved = AppSettings()
    func load() -> AppSettings { saved }
    func save(_ s: AppSettings) throws { saved = s }
}

@MainActor final class FakeMonitor: PlaybackMonitoring {
    var onChange: (() -> Void)?
    var reasons: Set<PauseReason> = [] { didSet { onChange?() } }
    func update(settings: AppSettings) {}
    func start() {}
    func stop() {}
}

@MainActor final class FakePublisher: CurrentWallpaperPublishing {
    var published: [String?] = []
    func publish(_ w: SharedWallpaper?) throws { published.append(w.map { $0.mediaURL.lastPathComponent + ($0.isPaused ? " paused" : "") }) }
}

@MainActor @Suite struct AppModelTests {
    let engine = FakeEngine(), library = FakeLibrary(), store = FakeStore(), monitor = FakeMonitor()
    let publisher = FakePublisher()
    let a = DisplayID(rawValue: "A"), b = DisplayID(rawValue: "B")
    func make() -> AppModel {
        let m = AppModel(engine: engine, library: library, store: store, monitor: monitor, publisher: publisher)
        m.start()
        return m
    }

    @Test func firstImportIsShownEverywhereAndSaved() async {
        let m = make()
        await m.importFiles([URL(fileURLWithPath: "/x/one.mp4"), URL(fileURLWithPath: "/x/two.mp4")])
        #expect(engine.content[a]?.url.lastPathComponent == "one.mp4")
        #expect(engine.content[b]?.url.lastPathComponent == "one.mp4")
        #expect(store.saved.defaultWallpaperID == engine.content[a]?.wallpaperID)
    }

    @Test func publishesFirstDisplayWallpaperOnlyWhenItChanges() async throws {
        let m = make()
        await m.importFiles([URL(fileURLWithPath: "/x/one.mp4"), URL(fileURLWithPath: "/x/two.mp4")])
        let two = try #require(m.wallpapers.first { $0.name == "two.mp4" })
        m.select(two.id, for: b)
        engine.setHidden(true, a)
        #expect(publisher.published == [nil, "one.mp4"])
        m.togglePause()
        m.togglePause()
        #expect(publisher.published == [nil, "one.mp4", "one.mp4 paused", "one.mp4"])
        publisher.published = []
        m.select(two.id)
        m.select(nil)
        #expect(publisher.published == ["two.mp4", nil])
    }

    @Test func failedImportReportsError() async {
        let m = make()
        await m.importFiles([URL(fileURLWithPath: "/x/bad.txt")])
        #expect(m.errorMessage != nil)
        #expect(!m.isImporting)
    }

    @Test func perDisplayChoiceThenRemoval() async throws {
        let m = make()
        await m.importFiles([URL(fileURLWithPath: "/x/one.mp4"), URL(fileURLWithPath: "/x/two.mp4")])
        let two = try #require(m.wallpapers.first { $0.name == "two.mp4" })
        m.select(two.id, for: b)
        #expect(engine.content[a]?.url.lastPathComponent == "one.mp4")
        #expect(engine.content[b]?.wallpaperID == two.id)
        m.removeWallpaper(two.id)
        #expect(engine.content[b]?.url.lastPathComponent == "one.mp4")
    }

    @Test func pauseIsPerDisplayAndUserPauseWins() {
        let m = make()
        engine.setHidden(true, b)
        #expect(engine.paused == [a: false, b: true])
        m.togglePause()
        #expect(engine.paused == [a: true, b: true])
        engine.setHidden(false, b)
        #expect(engine.paused[b] == true)
        m.togglePause()
        #expect(engine.paused == [a: false, b: false])
    }

    @Test func coverageFollowsItsOptionAndSystemReasonsApplyEverywhere() {
        let m = make()
        engine.setHidden(true, b)
        #expect(m.pauseReasons[b] == [.covered])
        m.updateSettings { $0.pauseWhenCovered = false }
        #expect(engine.paused == [a: false, b: false])
        monitor.reasons = [.battery]
        #expect(engine.paused == [a: true, b: true])
        #expect(m.pauseReasons == [a: [.battery], b: [.battery]])
        monitor.reasons = []
        #expect(engine.paused == [a: false, b: false])
    }

    @Test func oldSettingsFileStillLoads() throws {
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"isMuted":false}"#.utf8))
        #expect(!s.isMuted && s.scaling == .fill && s.pauseOnBattery)
    }
}

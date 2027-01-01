import AnimatedBGCore
import AVFoundation
import Testing
@testable import WallpaperLibrary

@MainActor @Suite struct ReductionTests {
    let sandbox: Sandbox

    init() throws { sandbox = try Sandbox() }

    private func track(_ url: URL) async throws -> AVAssetTrack {
        try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
    }

    @Test(arguments: [false, true])
    func largeVideoIsPlayedFromASmallerCopyAndTheOriginalIsKept(rotated: Bool) async throws {
        let library = try FileWallpaperLibrary(rootURL: sandbox.root, longestSide: 160)
        let source = try await sandbox.makeVideo(rotated: rotated)
        let wallpaper = try await library.importFile(at: source)
        let original = library.fileURL(for: wallpaper)
        var changes = 0
        library.onChange = { _ in changes += 1 }
        await library.reduceLargeVideos()
        await library.reduceLargeVideos()
        #expect(changes == 1)

        let played = library.fileURL(for: wallpaper)
        #expect(played != original)
        #expect(try Data(contentsOf: original) == Data(contentsOf: source))
        let (reduced, before) = (try await track(played), try await track(original))
        #expect(try await reduced.load(.naturalSize) == CGSize(width: 160, height: 120))
        #expect(try await reduced.load(.preferredTransform) == before.load(.preferredTransform))
        #expect(abs(try await reduced.load(.timeRange).duration.seconds
            - before.load(.timeRange).duration.seconds) < 0.01)

        let reopened = try FileWallpaperLibrary(rootURL: sandbox.root, longestSide: 160)
        #expect(reopened.fileURL(for: wallpaper).lastPathComponent == played.lastPathComponent)
        try library.remove(id: wallpaper.id)
        #expect(try sandbox.contents("Reduced").isEmpty && sandbox.contents("Wallpapers").isEmpty)
    }

    @Test func videoThatFitsTheScreenIsLeftAlone() async throws {
        let library = try FileWallpaperLibrary(rootURL: sandbox.root, longestSide: 320)
        let wallpaper = try await library.importFile(at: try await sandbox.makeVideo())
        await library.reduceLargeVideos()
        #expect(library.fileURL(for: wallpaper).pathExtension == "mp4")
        #expect(try sandbox.contents("Reduced").isEmpty)
    }
}

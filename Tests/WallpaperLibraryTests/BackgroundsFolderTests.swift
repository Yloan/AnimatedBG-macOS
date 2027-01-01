import AnimatedBGCore
import Foundation
import Testing
@testable import WallpaperLibrary

@MainActor
struct BackgroundsFolderTests {
    let sandbox: Sandbox
    let folder: BackgroundsFolder

    init() throws {
        sandbox = try Sandbox()
        folder = BackgroundsFolder(folderURL: sandbox.root)
    }

    private func read(_ name: String) throws -> Data {
        try Data(contentsOf: sandbox.root.appending(component: name))
    }

    private func script() throws -> String { String(decoding: try read(BackgroundsFolder.scriptName), as: UTF8.self) }

    /// The media is not playable, so only the still image is published.
    private func still(_ content: String) throws -> SharedWallpaper {
        let image = try sandbox.write(Data(content.utf8), "\(content).jpg")
        return SharedWallpaper(id: UUID(), kind: .video, mediaURL: image, imageURL: image)
    }

    @Test func publishesImageAndScript() async throws {
        try folder.publish(still("un"))
        try folder.publish(still("deux"))
        await folder.waitForAnimation()
        #expect(try read(BackgroundsFolder.imageName) == Data("deux".utf8))
        #expect(try script().hasPrefix("// ==UserScript==\n// @name "))
        #expect(try script().contains("==/UserScript==\nglobalThis.safariTranslucideFond = \"data:image/jpeg;base64,ZGV1eA==\";\n"))
        #expect(try !script().contains("safariTranslucideAnimation"))
    }

    @Test func noWallpaperRemovesImageButKeepsScript() throws {
        try folder.publish(still("un"))
        try folder.publish(nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: sandbox.root.path) == [BackgroundsFolder.scriptName])
        #expect(try script().contains("safariTranslucideFond = \"\";"))
    }

    @Test func missingImageThrowsStorageError() {
        let absent = sandbox.folder.appending(component: "absent.jpg")
        let wallpaper = SharedWallpaper(id: UUID(), kind: .video, mediaURL: absent, imageURL: absent)
        #expect { try folder.publish(wallpaper) } throws: { isStorageError($0) }
    }

    @Test(arguments: WallpaperKind.allCases)
    func publishesAnimationOnce(kind: WallpaperKind) async throws {
        let media = kind == .gif ? try sandbox.makeGIF(frames: 10) : try await sandbox.makeVideo()
        let image = try sandbox.write(Data("un".utf8), "a.jpg")
        let wallpaper = SharedWallpaper(id: UUID(), kind: kind, mediaURL: media, imageURL: image)
        try folder.publish(wallpaper)
        await folder.waitForAnimation()
        let first = try script()
        #expect(first.contains("\nglobalThis.safariTranslucideAnimation = { columns: 8, count: "))
        #expect(first.contains("\nglobalThis.safariTranslucidePause = null;\n"))
        // After a restart of the app, nothing is made again.
        let restarted = BackgroundsFolder(folderURL: sandbox.root)
        try restarted.publish(wallpaper)
        #expect(try script() == first)

        try restarted.publish(SharedWallpaper(
            id: wallpaper.id, kind: kind, mediaURL: media, imageURL: image, isPaused: true))
        let paused = try script()
        #expect(!paused.contains("safariTranslucidePause = null"))
        #expect(paused.contains("\nglobalThis.safariTranslucideAnimation = { columns: 8, count: "))
        try restarted.publish(wallpaper)
        #expect(try script() == first)
    }

    @Test func sheetHoldsEveryFrame() async throws {
        let sheet = try #require(try await AnimationSheet.make(of: sandbox.makeVideo(), kind: .video))
        #expect(sheet.count == 8 && sheet.frameWidth == 192 && sheet.frameHeight == 144)
        #expect(abs(sheet.duration - 1) < 0.15)
        #expect(try pixelSize(of: sandbox.write(sheet.jpeg, "sheet.jpg")) == CGSize(width: 192 * 8, height: 144))
        #expect(try await AnimationSheet.make(of: sandbox.makeGIF(frames: 1), kind: .gif) == nil)
    }

    @Test func framesCoverTheWholeLoop() {
        #expect(AnimationSheet.sampleTimes(duration: 10).count == 80)
        #expect(AnimationSheet.sampleTimes(duration: 120).count == 240)
        #expect(AnimationSheet.sampleTimes(duration: 120).last! == 119.5)
        #expect(AnimationSheet.sampleTimes(duration: 0.1).isEmpty)
        #expect(AnimationSheet.sampleTimes(duration: .nan).isEmpty)
    }
}

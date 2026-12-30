import AnimatedBGCore
import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import WallpaperLibrary

@MainActor
struct ImportTests {
    let sandbox: Sandbox
    let library: FileWallpaperLibrary

    init() throws {
        sandbox = try Sandbox()
        library = try FileWallpaperLibrary(rootURL: sandbox.root)
    }

    private func expectFailure(_ error: LibraryError, importing url: URL) async throws {
        await #expect(throws: error) { try await library.importFile(at: url) }
        #expect(library.wallpapers.isEmpty)
        #expect(try sandbox.contents("Wallpapers").isEmpty)
        #expect(try sandbox.contents("Thumbnails").isEmpty)
    }

    @Test func importsGIF() async throws {
        let source = try sandbox.makeGIF("Mon anim.gif", width: 1280, height: 720)
        let original = try Data(contentsOf: source)
        var notified: [[Wallpaper]] = []
        library.onChange = { notified.append($0) }

        let wallpaper = try await library.importFile(at: source)

        #expect(wallpaper.name == "Mon anim")
        #expect(wallpaper.kind == .gif)
        #expect(notified == [[wallpaper]])
        #expect(try Data(contentsOf: source) == original)
        #expect(try Data(contentsOf: library.fileURL(for: wallpaper)) == original)
        let thumbnail = try #require(library.thumbnailURL(for: wallpaper))
        #expect(pixelSize(of: thumbnail) == CGSize(width: 640, height: 360))
    }

    @Test func heavyGIFBecomesAVideoOfTheSameLength() async throws {
        let source = try sandbox.makeGIF("Grand.gif", frames: 10, width: 1921, height: 1080)
        let wallpaper = try await library.importFile(at: source)
        #expect(wallpaper.kind == .video && wallpaper.name == "Grand")
        #expect(try sandbox.contents("Wallpapers") == [wallpaper.fileName])
        #expect(library.thumbnailURL(for: wallpaper) != nil)
        let track = try #require(
            try await AVURLAsset(url: library.fileURL(for: wallpaper)).loadTracks(withMediaType: .video).first)
        let (range, size) = try await track.load(.timeRange, .naturalSize)
        // Ten frames without a delay, shown 0.1 s each.
        #expect(abs(range.duration.seconds - 1) < 0.01)
        #expect(size == CGSize(width: 1920, height: 1080))
        #expect(try colour(of: #require(library.thumbnailURL(for: wallpaper)), isCloseTo: source))
    }

    /// The thumbnail may come from any frame near its nominal time.
    private func colour(of thumbnail: URL, isCloseTo gif: URL) throws -> Bool {
        func pixel(_ url: URL, _ frame: Int) throws -> [Int] {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, frame, nil))
            var bytes = [UInt8](repeating: 0, count: 4)
            let context = try #require(CGContext(
                data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return bytes.prefix(3).map(Int.init)
        }
        let shown = try pixel(thumbnail, 0)
        return try (0..<10).contains { frame in
            try zip(shown, pixel(gif, frame)).allSatisfy { abs($0 - $1) <= 6 }
        }
    }

    @Test func importsStillGIF() async throws {
        #expect(try await library.importFile(at: sandbox.makeGIF(frames: 1)).kind == .gif)
    }

    @Test func importsVideos() async throws {
        let mp4 = try await library.importFile(at: sandbox.makeVideo("a.mp4"))
        let mov = try await library.importFile(at: sandbox.makeVideo("b.mov", type: .mov))
        let m4v = try await library.importFile(at: sandbox.makeVideo("c.m4v", type: .m4v))
        #expect([mp4, mov, m4v].allSatisfy { $0.kind == .video && $0.thumbnailName != nil })
        #expect(library.fileURL(for: mov).pathExtension == "mov")
        #expect(library.fileURL(for: m4v).pathExtension == "m4v")
        #expect(library.wallpapers == [m4v, mov, mp4])
    }

    @Test func videoThumbnailFollowsRotation() async throws {
        let source = try await sandbox.makeVideo(width: 1280, height: 720, rotated: true)
        let wallpaper = try await library.importFile(at: source)
        let thumbnail = try #require(library.thumbnailURL(for: wallpaper))
        #expect(pixelSize(of: thumbnail) == CGSize(width: 360, height: 640))
    }

    @Test func contentWinsOverExtension() async throws {
        let gif = try await library.importFile(at: sandbox.makeGIF("faux.mp4"))
        #expect(gif.kind == .gif)
        #expect(library.fileURL(for: gif).pathExtension == "gif")
        let video = try await library.importFile(at: sandbox.makeVideo("sans-extension"))
        #expect(video.kind == .video)
        #expect(library.fileURL(for: video).pathExtension == "mp4")
    }

    @Test func importsTargetOfSymbolicLink() async throws {
        let source = try sandbox.makeGIF()
        let link = sandbox.folder.appending(component: "lien.gif")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        let wallpaper = try await library.importFile(at: link)
        #expect(wallpaper.name == "lien")
        try FileManager.default.removeItem(at: source)
        #expect(FileManager.default.fileExists(atPath: library.fileURL(for: wallpaper).path))
    }

    @Test func lockedSourceStaysLockedAndCopyIsRemovable() async throws {
        let source = try sandbox.makeGIF()
        try FileManager.default.setAttributes([.immutable: true, .posixPermissions: 0o444], ofItemAtPath: source.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: source.path) }
        let wallpaper = try await library.importFile(at: source)
        try library.remove(id: wallpaper.id)
        #expect(try sandbox.contents("Wallpapers").isEmpty)
        #expect(try FileManager.default.attributesOfItem(atPath: source.path)[.immutable] as? Bool == true)
    }

    @Test func rejectsOtherFormats() async throws {
        let matroska = Data([0x1A, 0x45, 0xDF, 0xA3]) + Data(count: 100)
        let heic = Data([0, 0, 0, 24]) + Data("ftypheic".utf8) + Data(count: 100)
        for (data, name) in [
            (matroska, "a.webm"), (matroska, "b.mkv"), (matroska, "c.mp4"),
            (Data("texte".utf8), "d.txt"), (Data("texte".utf8), "e"), (heic, "f.mp4"),
        ] {
            try await expectFailure(.unsupportedFormat(name), importing: sandbox.write(data, name))
        }
    }

    @Test func rejectsCorruptFiles() async throws {
        let gif = try Data(contentsOf: sandbox.makeGIF("source.gif", frames: 1, width: 400, height: 300))
        let video = try Data(contentsOf: await sandbox.makeVideo("source.mp4"))
        for (data, name) in [
            (Data(), "vide.mp4"), (Data("n'importe quoi".utf8), "a.mp4"), (Data("n'importe quoi".utf8), "b.m4v"),
            (Data("n'importe quoi".utf8), "c.gif"), (gif.prefix(20), "d.gif"), (video.prefix(200), "e.mp4"),
        ] {
            try await expectFailure(.unreadableFile(name), importing: sandbox.write(data, name))
        }
    }

    @Test func rejectsMissingFileAndFolder() async throws {
        try await expectFailure(.unreadableFile("absent.mp4"), importing: sandbox.folder.appending(component: "absent.mp4"))
        let folder = sandbox.folder.appending(component: "dossier.mp4")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await expectFailure(.unreadableFile("dossier.mp4"), importing: folder)
    }

    @Test func failedThumbnailKeepsImport() async throws {
        try FileManager.default.removeItem(at: sandbox.root.appending(component: "Thumbnails"))
        let wallpaper = try await library.importFile(at: sandbox.makeGIF())
        #expect(wallpaper.thumbnailName == nil)
        #expect(library.wallpapers == [wallpaper])
    }

    @Test func failedIndexSaveLeavesNoFiles() async throws {
        let source = try sandbox.makeGIF()
        var changes = 0
        library.onChange = { _ in changes += 1 }
        try sandbox.setRootWritable(false)
        await #expect { try await library.importFile(at: source) } throws: { isStorageError($0) }
        #expect(changes == 0)
        #expect(library.wallpapers.isEmpty)
        #expect(try sandbox.contents("Wallpapers").isEmpty)
        #expect(try sandbox.contents("Thumbnails").isEmpty)
    }

    @Test func concurrentImportsAreAllKept() async throws {
        let source = try sandbox.makeGIF()
        let video = try await sandbox.makeVideo()
        let library = library
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<20 {
                group.addTask { _ = try await library.importFile(at: index.isMultiple(of: 4) ? video : source) }
            }
            try await group.waitForAll()
        }
        #expect(library.wallpapers.count == 20)
        #expect(Set(library.wallpapers.map(\.fileName)).count == 20)
        #expect(library.wallpapers.map(\.addedAt) == library.wallpapers.map(\.addedAt).sorted(by: >))
        #expect(try FileWallpaperLibrary(rootURL: sandbox.root).wallpapers == library.wallpapers)
    }
}

func isStorageError(_ error: any Error) -> Bool {
    if case LibraryError.storage = error { true } else { false }
}

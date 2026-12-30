import AnimatedBGCore
import Foundation
import Testing
@testable import WallpaperLibrary

@MainActor
struct LibraryIndexTests {
    let sandbox: Sandbox
    let library: FileWallpaperLibrary

    init() throws {
        sandbox = try Sandbox()
        library = try FileWallpaperLibrary(rootURL: sandbox.root)
    }

    private func reopen() throws -> FileWallpaperLibrary { try FileWallpaperLibrary(rootURL: sandbox.root) }

    @Test func persistsAcrossInstancesNewestFirst() async throws {
        let first = try await library.importFile(at: sandbox.makeGIF("a.gif"))
        let second = try await library.importFile(at: sandbox.makeGIF("b.gif"))
        #expect(try reopen().wallpapers == [second, first])
    }

    @Test func removeDeletesFiles() async throws {
        let wallpaper = try await library.importFile(at: sandbox.makeGIF())
        var notified: [Wallpaper]?
        library.onChange = { notified = $0 }
        try library.remove(id: wallpaper.id)
        #expect(notified == [])
        #expect(try sandbox.contents("Wallpapers").isEmpty)
        #expect(try sandbox.contents("Thumbnails").isEmpty)
        #expect(try reopen().wallpapers.isEmpty)
    }

    @Test func renameTrimsAndIgnoresEmptyNames() async throws {
        let wallpaper = try await library.importFile(at: sandbox.makeGIF())
        var changes = 0
        library.onChange = { _ in changes += 1 }
        try library.rename(id: wallpaper.id, to: "  Forêt \n")
        try library.rename(id: wallpaper.id, to: " \n ")
        #expect(changes == 1)
        #expect(library.wallpapers.map(\.name) == ["Forêt"])
        #expect(try reopen().wallpapers.map(\.name) == ["Forêt"])
    }

    @Test func failedSaveKeepsState() async throws {
        let wallpaper = try await library.importFile(at: sandbox.makeGIF())
        try sandbox.setRootWritable(false)
        #expect { try library.rename(id: wallpaper.id, to: "Autre") } throws: { isStorageError($0) }
        #expect { try library.remove(id: wallpaper.id) } throws: { isStorageError($0) }
        #expect(library.wallpapers == [wallpaper])
        #expect(try sandbox.contents("Wallpapers") == [wallpaper.fileName])
        #expect(try sandbox.contents("Thumbnails").count == 1)
        #expect(try reopen().wallpapers == [wallpaper])
    }

    @Test func dropsEntriesWithoutFile() async throws {
        let kept = try await library.importFile(at: sandbox.makeGIF("a.gif"))
        let lost = try await library.importFile(at: sandbox.makeGIF("b.gif"))
        try FileManager.default.removeItem(at: library.fileURL(for: lost))
        #expect(try reopen().wallpapers == [kept])
    }

    @Test func corruptIndexIsSetAside() throws {
        for content in ["{pas du json", "encore"] {
            try Data(content.utf8).write(to: sandbox.index)
            #expect(try reopen().wallpapers.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: sandbox.index.path))
        }
        #expect(try String(contentsOf: sandbox.index.appendingPathExtension("corrupt"), encoding: .utf8) == "{pas du json")
        #expect(try String(contentsOf: sandbox.index.appendingPathExtension("2.corrupt"), encoding: .utf8) == "encore")
    }

    @Test func namesCannotEscapeFolders() async throws {
        let good = try await library.importFile(at: sandbox.makeGIF())
        // Existing files outside the folders, so that only the name check can reject them.
        let outside = try sandbox.write(Data("secret".utf8), "secret.gif")
        var hostile = ["../library.json", "../../secret.gif", outside.path, "..", ".", ""].map {
            Wallpaper(name: "x", kind: .gif, fileName: $0)
        }
        hostile.append(Wallpaper(name: "ok", kind: .gif, fileName: good.fileName, thumbnailName: "../../secret.gif"))
        try JSONEncoder().encode(hostile).write(to: sandbox.index)

        let library = try reopen()
        #expect(library.wallpapers.map(\.name) == ["ok"])
        #expect(library.wallpapers.first?.thumbnailName == nil)
        try library.remove(id: #require(library.wallpapers.first).id)
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }
}

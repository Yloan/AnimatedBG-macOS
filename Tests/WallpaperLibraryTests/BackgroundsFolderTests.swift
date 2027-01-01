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

    @Test func publishesImageAndScript() throws {
        try folder.publish(imageURL: sandbox.write(Data("un".utf8), "a.jpg"))
        try folder.publish(imageURL: sandbox.write(Data("deux".utf8), "b.jpg"))
        #expect(try read(BackgroundsFolder.imageName) == Data("deux".utf8))
        let script = String(decoding: try read(BackgroundsFolder.scriptName), as: UTF8.self)
        #expect(script.hasPrefix("// ==UserScript==\n// @name "))
        #expect(script.contains("\nglobalThis.safariTranslucideFond = \"data:image/jpeg;base64,ZGV1eA==\";\n"))
    }

    @Test func noWallpaperRemovesImageButKeepsScript() throws {
        try folder.publish(imageURL: sandbox.write(Data("un".utf8), "a.jpg"))
        try folder.publish(imageURL: nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: sandbox.root.path) == [BackgroundsFolder.scriptName])
        #expect(String(decoding: try read(BackgroundsFolder.scriptName), as: UTF8.self).contains("Fond = \"\";"))
    }

    @Test func missingImageThrowsStorageError() {
        #expect { try folder.publish(imageURL: sandbox.folder.appending(component: "absent.jpg")) } throws: { isStorageError($0) }
    }
}

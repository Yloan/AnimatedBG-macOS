import AnimatedBGCore
import Foundation
import Testing
@testable import WallpaperLibrary

@MainActor
struct SettingsStoreTests {
    let sandbox: Sandbox

    init() throws { sandbox = try Sandbox() }

    @Test func defaultsThenPersistence() throws {
        let store = try FileSettingsStore(rootURL: sandbox.root)
        #expect(store.load() == AppSettings())
        let settings = AppSettings(defaultWallpaperID: UUID(), perDisplay: ["ecran": UUID()], scaling: .fit, volume: 0.3)
        try store.save(settings)
        #expect(store.load() == settings)
        #expect(try FileSettingsStore(rootURL: sandbox.root).load() == settings)
    }

    @Test func corruptFileIsSetAside() throws {
        _ = try FileSettingsStore(rootURL: sandbox.root)
        try Data("{".utf8).write(to: sandbox.settings)
        let store = try FileSettingsStore(rootURL: sandbox.root)
        #expect(store.load() == AppSettings())
        try store.save(AppSettings(volume: 0.1))
        #expect(try Data(contentsOf: sandbox.settings.appendingPathExtension("corrupt")) == Data("{".utf8))
    }

    @Test func unreadableFileIsNotTreatedAsCorrupt() throws {
        try FileSettingsStore(rootURL: sandbox.root).save(AppSettings(volume: 0.1))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: sandbox.settings.path)
        #expect { try FileSettingsStore(rootURL: sandbox.root) } throws: { isStorageError($0) }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: sandbox.settings.path)
        #expect(try FileSettingsStore(rootURL: sandbox.root).load().volume == 0.1)
    }

    @Test func failedSaveThrowsAndKeepsPreviousSettings() throws {
        let store = try FileSettingsStore(rootURL: sandbox.root)
        try sandbox.setRootWritable(false)
        #expect { try store.save(AppSettings(volume: 0.1)) } throws: { isStorageError($0) }
        #expect(store.load() == AppSettings())
    }
}

import AnimatedBGCore
import AVFoundation
import Testing
@testable import WallpaperLibrary

/// Works on a fake copy of the macOS wallpaper folder.
@MainActor @Suite struct LockScreenTests {
    let sandbox: Sandbox
    let system: URL

    init() throws {
        sandbox = try Sandbox()
        system = sandbox.folder.appending(component: "System")
        for folder in ["aerials/manifest", "Store"] {
            try FileManager.default.createDirectory(
                at: system.appending(path: folder), withIntermediateDirectories: true)
        }
        try writeAppleManifest()
    }

    private var manifest: URL { system.appending(path: "aerials/manifest/entries.json") }
    private var video: URL { system.appending(path: "aerials/videos/\(WallpaperManifest.assetID).mov") }

    private func writeAppleManifest() throws {
        let apple: [String: Any] = [
            "version": 1, "assets": [["id": "APPLE", "url-4K-SDR-240FPS": "https://a/b.mov"]],
            "categories": [["id": "CITY"]],
        ]
        try JSONSerialization.data(withJSONObject: apple).write(to: manifest)
    }

    private func json() throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? NSDictionary)
    }

    private func make(onRestart: @escaping () -> Void = {}) throws -> SystemLockScreen {
        try SystemLockScreen(rootURL: sandbox.root, systemFolder: system, restartWallpapers: onRestart)
    }

    private func select(_ assetID: String) throws {
        let choice = try PropertyListSerialization.data(
            fromPropertyList: ["assetID": assetID], format: .binary, options: 0)
        let store = ["Displays": ["A": ["Desktop": ["Choices": [["Configuration": choice]]]]]]
        try PropertyListSerialization.data(fromPropertyList: store, format: .binary, options: 0)
            .write(to: system.appending(path: "Store/Index.plist"))
    }

    @Test func installThenRemoveLeavesTheListOfAppleUnchanged() async throws {
        let before = try json()
        var restarts = 0
        let screen = try make { restarts += 1 }
        #expect(!screen.isInstalled)
        let id = UUID()
        let content = WallpaperContent(wallpaperID: id, url: try await sandbox.makeVideo(), kind: .video)
        try await screen.install(content)
        try await screen.install(content)
        #expect(screen.isInstalled && screen.wallpaperID == id && restarts == 2)
        #expect((try json()["assets"] as? [Any])?.count == 2)
        #expect((try json()["categories"] as? [Any])?.count == 2)
        let backup = sandbox.root.appending(path: "LockScreenBackup/entries.json")
        #expect(try JSONSerialization.jsonObject(with: Data(contentsOf: backup)) as? NSDictionary == before)

        try screen.remove()
        #expect(try json() == before)
        #expect(!screen.isInstalled && screen.wallpaperID == nil && restarts == 3)
        #expect(!FileManager.default.fileExists(atPath: video.path))
    }

    @Test func videoHasTheTemporalLayersThatUnlockingNeeds() async throws {
        let output = sandbox.folder.appending(component: "out.mov")
        try await LockScreenVideo.write(try await sandbox.makeVideo(), to: output, shortest: 3)
        let asset = AVURLAsset(url: output)
        #expect(abs(try await asset.load(.duration).seconds - 3) < 0.11)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let samples = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(samples)
        reader.startReading()
        var levels: [Int] = []
        while let sample = samples.copyNextSampleBuffer() {
            guard sample.numSamples > 0 else { continue }
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[String: Any]]
            let info = attachments?.first?[kCMSampleAttachmentKey_HEVCTemporalLevelInfo as String] as? [String: Any]
            levels.append(try #require(
                info?[kCMHEVCTemporalLevelInfoKey_TemporalLevel as String] as? Int, "sample without a level"))
        }
        #expect(levels.count == 30)
        #expect(Set(levels) == [0, 1])
    }

    @Test func rotatedVideoIsStoredUpright() async throws {
        let output = sandbox.folder.appending(component: "out.mov")
        try await LockScreenVideo.write(try await sandbox.makeVideo(rotated: true), to: output, shortest: 1)
        let track = try #require(try await AVURLAsset(url: output).loadTracks(withMediaType: .video).first)
        #expect(try await track.load(.naturalSize) == CGSize(width: 240, height: 320))
        #expect(try await track.load(.preferredTransform).isIdentity)
    }

    @Test func gifIsAccepted() async throws {
        let screen = try make()
        try await screen.install(WallpaperContent(wallpaperID: UUID(), url: try sandbox.makeGIF(), kind: .gif))
        #expect(screen.isInstalled)
    }

    @Test func selectionIsFoundInTheNestedChoices() throws {
        let screen = try make()
        #expect(!screen.isSelected)
        try select("APPLE")
        #expect(!screen.isSelected)
        try select(WallpaperManifest.assetID)
        #expect(screen.isSelected)
    }

    @Test func repairPutsTheEntryBackAfterAnUpdateOnly() async throws {
        var restarts = 0
        let screen = try make { restarts += 1 }
        try screen.repair()
        #expect(restarts == 0 && !screen.isInstalled)
        try await screen.install(WallpaperContent(wallpaperID: UUID(), url: try await sandbox.makeVideo(), kind: .video))
        try screen.repair()
        #expect(restarts == 1)
        try writeAppleManifest()
        #expect(!screen.isInstalled)
        try screen.repair()
        #expect(screen.isInstalled && restarts == 2)
    }

    @Test func failuresChangeNothing() async throws {
        let before = try json()
        let screen = try make { Issue.record("restarted") }
        let broken = try sandbox.write(Data("no".utf8), "broken.mp4")
        await #expect(throws: LibraryError.self) {
            try await screen.install(WallpaperContent(wallpaperID: UUID(), url: broken, kind: .video))
        }
        #expect(try json() == before)
        try FileManager.default.removeItem(at: manifest)
        await #expect(throws: LibraryError.lockScreenUnavailable) {
            try await screen.install(WallpaperContent(wallpaperID: UUID(), url: broken, kind: .video))
        }
    }
}

import AnimatedBGCore
import Foundation

@MainActor
public final class SystemLockScreen: LockScreenProviding {
    private struct Record: Codable { var wallpaperID: UUID }

    private let recordURL: URL
    private let backupFolder: URL
    private let manifestURL: URL
    private let selectionURL: URL
    private let videoURL: URL
    private let thumbnailURL: URL
    private let restartWallpapers: () -> Void

    public convenience init(rootURL: URL? = nil) throws {
        let support = try Storage.wrappingErrors {
            try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        }
        try self.init(
            rootURL: rootURL, systemFolder: support.appending(component: "com.apple.wallpaper"),
            restartWallpapers: Self.restartSystemWallpapers)
    }

    init(rootURL: URL?, systemFolder: URL, restartWallpapers: @escaping () -> Void) throws {
        let root = try Storage.prepareRoot(rootURL)
        recordURL = root.appending(component: "lock-screen.json")
        backupFolder = root.appending(component: "LockScreenBackup", directoryHint: .isDirectory)
        manifestURL = systemFolder.appending(path: "aerials/manifest/entries.json")
        selectionURL = systemFolder.appending(path: "Store/Index.plist")
        videoURL = systemFolder.appending(path: "aerials/videos/\(WallpaperManifest.assetID).mov")
        thumbnailURL = systemFolder.appending(path: "aerials/thumbnails/\(WallpaperManifest.assetID).png")
        self.restartWallpapers = restartWallpapers
    }

    public var isInstalled: Bool {
        (try? WallpaperManifest(contentsOf: manifestURL))?.hasEntry == true
            && FileManager.default.fileExists(atPath: videoURL.path)
    }

    public var wallpaperID: UUID? { isInstalled ? record?.wallpaperID : nil }

    public var isSelected: Bool {
        guard let data = try? Data(contentsOf: selectionURL),
              let selection = try? PropertyListSerialization.propertyList(from: data, format: nil)
        else { return false }
        return Self.mentionsVideo(selection)
    }

    public func install(_ content: WallpaperContent) async throws {
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { throw LibraryError.lockScreenUnavailable }
        let work = FileManager.default.temporaryDirectory.appending(component: "AnimatedBG-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            var source = content.url
            if content.kind == .gif {
                source = work.appending(component: "gif.mp4")
                try await GIFConverter.convert(content.url, to: source)
            }
            let video = work.appending(component: "video.mov")
            let thumbnail = work.appending(component: "thumbnail.png")
            try await LockScreenVideo.write(source, to: video)
            try await MediaInspector.writeThumbnail(of: source, kind: .video, to: thumbnail, type: .png)
            try put(video, at: videoURL)
            try put(thumbnail, at: thumbnailURL)
            try addEntry()
        } catch {
            throw LibraryError.storage(error.localizedDescription)
        }
        try Storage.save(Record(wallpaperID: content.wallpaperID), to: recordURL)
        restartWallpapers()
    }

    public func remove() throws {
        try Storage.wrappingErrors {
            if var manifest = try? WallpaperManifest(contentsOf: manifestURL), manifest.hasEntry {
                manifest.removeEntry()
                try manifest.write(to: manifestURL)
            }
            for file in [videoURL, thumbnailURL, recordURL] where FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
        restartWallpapers()
    }

    public func repair() throws {
        guard record != nil, !isInstalled, FileManager.default.fileExists(atPath: videoURL.path),
              FileManager.default.fileExists(atPath: manifestURL.path)
        else { return }
        try Storage.wrappingErrors { try addEntry() }
        restartWallpapers()
    }

    private var record: Record? {
        (try? Data(contentsOf: recordURL)).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    private func addEntry() throws {
        var manifest = try WallpaperManifest(contentsOf: manifestURL)
        if !manifest.hasEntry { try backUpManifest() }
        manifest.setEntry(video: videoURL, thumbnail: thumbnailURL)
        try manifest.write(to: manifestURL)
    }

    /// Keeps the latest list that Apple wrote.
    private func backUpManifest() throws {
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        try Data(contentsOf: manifestURL)
            .write(to: backupFolder.appending(component: manifestURL.lastPathComponent), options: .atomic)
    }

    private func put(_ file: URL, at destination: URL) throws {
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: file)
    }

    /// The choices are nested by display and by space, and their settings are property lists too.
    private static func mentionsVideo(_ value: Any) -> Bool {
        switch value {
        case let text as String: text == WallpaperManifest.assetID
        case let list as [Any]: list.contains(where: mentionsVideo)
        case let dictionary as [String: Any]: dictionary.values.contains(where: mentionsVideo)
        case let data as Data:
            (try? PropertyListSerialization.propertyList(from: data, format: nil)).map(mentionsVideo) ?? false
        default: false
        }
    }

    /// macOS only reads its list again when these programs start; it relaunches them by itself.
    private static func restartSystemWallpapers() {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/killall")
        process.arguments = ["WallpaperAgent", "WallpaperAerialsExtension"]
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }
}

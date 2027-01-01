import AnimatedBGCore
import Foundation

/// Wallpapers copied in `Wallpapers`, with their thumbnails in `Thumbnails` and their index in `library.json`.
/// `Reduced` holds the smaller copies that are played instead of videos larger than the screen.
@MainActor
public final class FileWallpaperLibrary: WallpaperLibraryProviding {
    public private(set) var wallpapers: [Wallpaper] = []
    public var onChange: (([Wallpaper]) -> Void)?

    private let indexURL: URL
    private let mediaFolder: URL
    private let thumbnailFolder: URL
    private let reducedFolder: URL
    private let importer: MediaImporter
    private let longestSide: Int
    private var isReducing = false

    public convenience init(rootURL: URL? = nil) throws {
        try self.init(rootURL: rootURL, longestSide: PanelSize.longestSide)
    }

    init(rootURL: URL?, longestSide: Int) throws {
        self.longestSide = longestSide
        let root = try Storage.prepareRoot(rootURL)
        indexURL = root.appending(component: "library.json")
        mediaFolder = root.appending(component: "Wallpapers", directoryHint: .isDirectory)
        thumbnailFolder = root.appending(component: "Thumbnails", directoryHint: .isDirectory)
        reducedFolder = root.appending(component: "Reduced", directoryHint: .isDirectory)
        importer = MediaImporter(mediaFolder: mediaFolder, thumbnailFolder: thumbnailFolder)
        try Storage.wrappingErrors {
            for folder in [mediaFolder, thumbnailFolder, reducedFolder] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
        }
        wallpapers = try (Storage.load([Wallpaper].self, from: indexURL) ?? [])
            .compactMap(validated)
            .sorted { $0.addedAt > $1.addedAt }
    }

    public func importFile(at url: URL) async throws -> Wallpaper {
        var wallpaper = try await importer.importFile(at: url)
        // Dated here so that the order stays right when imports overlap.
        wallpaper.addedAt = Date()
        do {
            try commit([wallpaper] + wallpapers)
        } catch {
            importer.removeFiles(of: wallpaper)
            throw error
        }
        return wallpaper
    }

    public func remove(id: UUID) throws {
        guard let wallpaper = wallpapers.first(where: { $0.id == id }) else { return }
        // The index goes first: if it cannot be saved, the wallpaper must remain usable.
        try commit(wallpapers.filter { $0.id != id })
        if let thumbnail = thumbnailURL(for: wallpaper) { try? FileManager.default.removeItem(at: thumbnail) }
        try? FileManager.default.removeItem(at: reducedURL(for: wallpaper))
        let file = originalURL(for: wallpaper)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try Storage.wrappingErrors { try FileManager.default.removeItem(at: file) }
    }

    public func rename(id: UUID, to name: String) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = wallpapers.firstIndex(where: { $0.id == id }),
              wallpapers[index].name != name
        else { return }
        var updated = wallpapers
        updated[index].name = name
        try commit(updated)
    }

    public func fileURL(for wallpaper: Wallpaper) -> URL {
        let reduced = reducedURL(for: wallpaper)
        return FileManager.default.fileExists(atPath: reduced.path) ? reduced : originalURL(for: wallpaper)
    }

    public func reduceLargeVideos() async {
        guard !isReducing else { return }
        isReducing = true
        defer { isReducing = false }
        var seen: Set<UUID> = []
        // Read again each time: the library can change during a reduction.
        while let wallpaper = wallpapers.first(where: { $0.kind == .video && !seen.contains($0.id) }) {
            seen.insert(wallpaper.id)
            await reduce(wallpaper)
        }
    }

    /// Best effort: the original keeps being played if this fails.
    private func reduce(_ wallpaper: Wallpaper) async {
        let original = originalURL(for: wallpaper)
        guard fileURL(for: wallpaper) == original,
              await VideoReducer.isNeeded(original, longestSide: longestSide)
        else { return }
        let work = FileManager.default.temporaryDirectory.appending(component: "AnimatedBG-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: work) }
        guard (try? await VideoReducer.reduce(original, to: work, longestSide: longestSide)) != nil,
              await MediaInspector.isReadable(work, kind: .video),
              wallpapers.contains(where: { $0.id == wallpaper.id }),
              (try? FileManager.default.moveItem(at: work, to: reducedURL(for: wallpaper))) != nil
        else { return }
        onChange?(wallpapers)
    }

    private func originalURL(for wallpaper: Wallpaper) -> URL {
        mediaFolder.appending(component: wallpaper.fileName)
    }

    private func reducedURL(for wallpaper: Wallpaper) -> URL {
        reducedFolder.appending(component: "\(wallpaper.id.uuidString).mov")
    }

    public func thumbnailURL(for wallpaper: Wallpaper) -> URL? {
        wallpaper.thumbnailName.map { thumbnailFolder.appending(component: $0) }
    }

    private func commit(_ updated: [Wallpaper]) throws {
        try Storage.save(updated, to: indexURL)
        wallpapers = updated
        onChange?(updated)
    }

    /// `library.json` can be edited by hand: its names must designate files inside our folders.
    private func validated(_ wallpaper: Wallpaper) -> Wallpaper? {
        guard isFile(wallpaper.fileName, in: mediaFolder) else { return nil }
        var wallpaper = wallpaper
        if let name = wallpaper.thumbnailName, !isFile(name, in: thumbnailFolder) { wallpaper.thumbnailName = nil }
        return wallpaper
    }

    private func isFile(_ name: String, in folder: URL) -> Bool {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), !name.contains(".."), !name.contains("\0")
        else { return false }
        var isDirectory: ObjCBool = false
        let path = folder.appending(component: name).path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }
}

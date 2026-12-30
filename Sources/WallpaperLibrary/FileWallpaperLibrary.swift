import AnimatedBGCore
import Foundation

/// Wallpapers copied in `Wallpapers`, with their thumbnails in `Thumbnails` and their index in `library.json`.
@MainActor
public final class FileWallpaperLibrary: WallpaperLibraryProviding {
    public private(set) var wallpapers: [Wallpaper] = []
    public var onChange: (([Wallpaper]) -> Void)?

    private let indexURL: URL
    private let mediaFolder: URL
    private let thumbnailFolder: URL
    private let importer: MediaImporter

    public init(rootURL: URL? = nil) throws {
        let root = try Storage.prepareRoot(rootURL)
        indexURL = root.appending(component: "library.json")
        mediaFolder = root.appending(component: "Wallpapers", directoryHint: .isDirectory)
        thumbnailFolder = root.appending(component: "Thumbnails", directoryHint: .isDirectory)
        importer = MediaImporter(mediaFolder: mediaFolder, thumbnailFolder: thumbnailFolder)
        try Storage.wrappingErrors {
            for folder in [mediaFolder, thumbnailFolder] {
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
        let file = fileURL(for: wallpaper)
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
        mediaFolder.appending(component: wallpaper.fileName)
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

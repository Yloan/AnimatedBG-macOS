import AnimatedBGCore
import Foundation

/// Copies a media file into the library folders. Runs off the main actor.
struct MediaImporter: Sendable {
    let mediaFolder: URL
    let thumbnailFolder: URL

    func importFile(at url: URL) async throws -> Wallpaper {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

        // `copyItem` would copy a symbolic link instead of the file it points to.
        let source = url.resolvingSymlinksInPath()
        let format = try MediaFormat.detect(at: source)
        let id = UUID()
        var wallpaper = Wallpaper(
            id: id, name: url.deletingPathExtension().lastPathComponent,
            kind: format.kind, fileName: "\(id.uuidString).\(format.rawValue)"
        )
        let copy = mediaFolder.appending(component: wallpaper.fileName)
        do {
            try Storage.wrappingErrors {
                try FileManager.default.copyItem(at: source, to: copy)
                // The copy inherits the Finder lock and permissions, which could prevent its removal.
                try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: copy.path)
                try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: copy.path)
            }
            // The copy is checked, not the source: its extension is known to match its content.
            guard await MediaInspector.isReadable(copy, kind: format.kind) else {
                throw LibraryError.unreadableFile(url.lastPathComponent)
            }
        } catch {
            removeFiles(of: wallpaper)
            throw error
        }

        let thumbnailName = "\(id.uuidString).jpg"
        let thumbnail = thumbnailFolder.appending(component: thumbnailName)
        if (try? await MediaInspector.writeThumbnail(of: copy, kind: format.kind, to: thumbnail)) != nil {
            wallpaper.thumbnailName = thumbnailName
        }
        return wallpaper
    }

    /// Best effort, for an import that failed.
    func removeFiles(of wallpaper: Wallpaper) {
        try? FileManager.default.removeItem(at: mediaFolder.appending(component: wallpaper.fileName))
        if let name = wallpaper.thumbnailName {
            try? FileManager.default.removeItem(at: thumbnailFolder.appending(component: name))
        }
    }
}

import AnimatedBGCore
import Foundation

/// Stub: replaced by task B.
@MainActor
public final class FileWallpaperLibrary: WallpaperLibraryProviding {
    public private(set) var wallpapers: [Wallpaper] = []
    public var onChange: (([Wallpaper]) -> Void)?
    public init(rootURL: URL? = nil) throws {}
    public func importFile(at url: URL) async throws -> Wallpaper { throw LibraryError.unsupportedFormat(url.pathExtension) }
    public func remove(id: UUID) throws {}
    public func rename(id: UUID, to name: String) throws {}
    public func fileURL(for wallpaper: Wallpaper) -> URL { URL(fileURLWithPath: wallpaper.fileName) }
    public func thumbnailURL(for wallpaper: Wallpaper) -> URL? { nil }
}

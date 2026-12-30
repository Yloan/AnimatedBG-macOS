import Foundation

/// What the engine must show on one display.
public struct WallpaperContent: Equatable, Sendable {
    public let wallpaperID: UUID
    public let url: URL
    public let kind: WallpaperKind
    public init(wallpaperID: UUID, url: URL, kind: WallpaperKind) {
        self.wallpaperID = wallpaperID
        self.url = url
        self.kind = kind
    }
}

/// Implemented by WallpaperEngine (`DesktopWallpaperEngine`, `init()`).
@MainActor
public protocol WallpaperRendering: AnyObject {
    var displays: [DisplayInfo] { get }
    /// Called after displays are connected, removed or rearranged.
    var onDisplaysChanged: (([DisplayInfo]) -> Void)? { get set }
    /// Shows `content` on the display; `nil` removes the window and reveals the system wallpaper.
    /// Setting equal content again must not restart playback.
    func setContent(_ content: WallpaperContent?, for display: DisplayID)
    func setPaused(_ paused: Bool, for display: DisplayID)
    func setScaling(_ mode: ScalingMode)
    func setAudio(muted: Bool, volume: Double)
    /// Closes every window and frees the players.
    func tearDown()
}

public enum LibraryError: LocalizedError, Equatable, Sendable {
    case unsupportedFormat(String)
    case unreadableFile(String)
    case storage(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let f): "Format non pris en charge : \(f)"
        case .unreadableFile(let f): "Fichier illisible : \(f)"
        case .storage(let m): "Erreur d'enregistrement : \(m)"
        }
    }
}

/// Implemented by WallpaperLibrary (`FileWallpaperLibrary`, `init(rootURL: URL? = nil) throws`).
@MainActor
public protocol WallpaperLibraryProviding: AnyObject {
    /// Newest first.
    var wallpapers: [Wallpaper] { get }
    var onChange: (([Wallpaper]) -> Void)? { get set }
    /// Copies the file into the library and creates its thumbnail. Throws `LibraryError`.
    func importFile(at url: URL) async throws -> Wallpaper
    func remove(id: UUID) throws
    func rename(id: UUID, to name: String) throws
    func fileURL(for wallpaper: Wallpaper) -> URL
    func thumbnailURL(for wallpaper: Wallpaper) -> URL?
}

/// Implemented by WallpaperLibrary (`FileSettingsStore`, `init(rootURL: URL? = nil) throws`).
@MainActor
public protocol SettingsStoring: AnyObject {
    func load() -> AppSettings
    func save(_ settings: AppSettings) throws
}

/// Implemented by PlaybackPolicy (`SystemPlaybackMonitor`, `init()`).
/// Reports system-caused reasons only, never `.user`, and applies the pause options in `settings`.
@MainActor
public protocol PlaybackMonitoring: AnyObject {
    /// Called with the display whose reasons changed.
    var onChange: ((DisplayID, Set<PauseReason>) -> Void)? { get set }
    func reasons(for display: DisplayID) -> Set<PauseReason>
    func update(settings: AppSettings)
    func start()
    func stop()
}

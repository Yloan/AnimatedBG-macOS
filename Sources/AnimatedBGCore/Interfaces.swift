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
    /// Displays whose wallpaper is entirely hidden by opaque windows. A translucent window, or
    /// any uncovered part, keeps the wallpaper visible.
    var hiddenDisplays: Set<DisplayID> { get }
    var onVisibilityChanged: ((DisplayID) -> Void)? { get set }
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
    case lockScreenUnavailable

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let f): "Format non pris en charge : \(f)"
        case .unreadableFile(let f): "Fichier illisible : \(f)"
        case .storage(let m): "Erreur d'enregistrement : \(m)"
        case .lockScreenUnavailable:
            "L'écran de verrouillage animé demande macOS 26. Si votre Mac est à jour, ouvrez une fois "
                + "Réglages Système > Fond d'écran, puis réessayez."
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
    /// The file to play: the reduced copy when there is one.
    func fileURL(for wallpaper: Wallpaper) -> URL
    /// Makes the missing copies of videos larger than the Mac's screen, and calls `onChange` after
    /// each one. The originals are kept.
    func reduceLargeVideos() async
    func thumbnailURL(for wallpaper: Wallpaper) -> URL?
}

/// Implemented by WallpaperLibrary (`FileSettingsStore`, `init(rootURL: URL? = nil) throws`).
@MainActor
public protocol SettingsStoring: AnyObject {
    func load() -> AppSettings
    func save(_ settings: AppSettings) throws
}

/// Implemented by PlaybackPolicy (`SystemPlaybackMonitor`, `init()`).
/// Reports the reasons that apply to every display, never `.user` nor `.covered`, and applies the
/// pause options in `settings`.
@MainActor
public protocol PlaybackMonitoring: AnyObject {
    /// Called when `reasons` changes.
    var onChange: (() -> Void)? { get set }
    var reasons: Set<PauseReason> { get }
    func update(settings: AppSettings)
    func start()
    func stop()
}

/// Implemented by WallpaperLibrary (`SystemLockScreen`, `init(rootURL: URL? = nil) throws`).
/// Adds one video to the animated wallpapers of macOS, the only ones it plays on the lock screen.
@MainActor
public protocol LockScreenProviding: AnyObject {
    var isInstalled: Bool { get }
    /// The library wallpaper the installed video was made from, when known.
    var wallpaperID: UUID? { get }
    /// Whether the user chose the video in System Settings. Later videos take its place there.
    var isSelected: Bool { get }
    /// Takes up to a minute or so: the video is encoded again. Throws `LibraryError`.
    func install(_ content: WallpaperContent) async throws
    func remove() throws
    /// Puts the video back if a macOS update dropped it from the list.
    func repair() throws
}

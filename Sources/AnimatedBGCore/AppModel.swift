import Foundation
import Observation

/// Single source of truth. The UI reads it and calls its methods; it drives the engine,
/// the library, the settings store and the playback monitor through their protocols.
@MainActor
@Observable
public final class AppModel {
    public private(set) var wallpapers: [Wallpaper] = []
    public private(set) var displays: [DisplayInfo] = []
    public private(set) var pauseReasons: [DisplayID: Set<PauseReason>] = [:]
    public private(set) var isImporting = false
    /// User-facing message; the UI shows it then calls `clearError()`.
    public private(set) var errorMessage: String?
    public private(set) var settings: AppSettings

    @ObservationIgnored private let engine: any WallpaperRendering
    @ObservationIgnored private let library: any WallpaperLibraryProviding
    @ObservationIgnored private let store: any SettingsStoring
    @ObservationIgnored private let monitor: any PlaybackMonitoring
    @ObservationIgnored private let publisher: (any CurrentWallpaperPublishing)?
    /// Last value given to `publisher`, so that it only works when the wallpaper changes.
    @ObservationIgnored private var published: SharedWallpaper??
    /// Applies the login item change; throws if macOS refuses it.
    @ObservationIgnored private let setLaunchAtLogin: (Bool) throws -> Void

    public init(
        engine: any WallpaperRendering, library: any WallpaperLibraryProviding,
        store: any SettingsStoring, monitor: any PlaybackMonitoring,
        publisher: (any CurrentWallpaperPublishing)? = nil,
        setLaunchAtLogin: @escaping (Bool) throws -> Void = { _ in }
    ) {
        self.engine = engine
        self.library = library
        self.store = store
        self.monitor = monitor
        self.publisher = publisher
        self.setLaunchAtLogin = setLaunchAtLogin
        self.settings = store.load()
    }

    public func start() {
        wallpapers = library.wallpapers
        displays = engine.displays
        library.onChange = { [weak self] in
            self?.wallpapers = $0
            self?.applyContent()
        }
        engine.onDisplaysChanged = { [weak self] in
            self?.displays = $0
            self?.applyAll()
        }
        engine.onVisibilityChanged = { [weak self] in self?.applyPause($0) }
        monitor.onChange = { [weak self] in
            guard let self else { return }
            displays.forEach { self.applyPause($0.id) }
        }
        monitor.update(settings: settings)
        monitor.start()
        applyAll()
    }

    public func stop() {
        monitor.stop()
        engine.tearDown()
    }

    // MARK: Actions

    /// Imports each file; the first one imported becomes the wallpaper when none is set.
    public func importFiles(_ urls: [URL]) async {
        isImporting = true
        defer { isImporting = false }
        var failures: [String] = []
        for url in urls {
            do {
                let wallpaper = try await library.importFile(at: url)
                if settings.defaultWallpaperID == nil { select(wallpaper.id) }
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        if !failures.isEmpty { errorMessage = failures.joined(separator: "\n") }
    }

    /// `display == nil` applies to every display and clears per-display choices.
    public func select(_ id: UUID?, for display: DisplayID? = nil) {
        updateSettings {
            if let display {
                $0.perDisplay[display.rawValue] = id
            } else {
                $0.defaultWallpaperID = id
                $0.perDisplay = [:]
            }
        }
    }

    public func removeWallpaper(_ id: UUID) {
        updateSettings {
            if $0.defaultWallpaperID == id { $0.defaultWallpaperID = nil }
            $0.perDisplay = $0.perDisplay.filter { $0.value != id }
        }
        attempt { try library.remove(id: id) }
    }

    public func renameWallpaper(_ id: UUID, to name: String) {
        attempt { try library.rename(id: id, to: name) }
    }

    public func togglePause() { updateSettings { $0.isPausedByUser.toggle() } }

    public func updateSettings(_ change: (inout AppSettings) -> Void) {
        var next = settings
        change(&next)
        next.volume = min(max(next.volume, 0), 1)
        guard next != settings else { return }
        if next.launchAtLogin != settings.launchAtLogin {
            do { try setLaunchAtLogin(next.launchAtLogin) } catch {
                errorMessage = error.localizedDescription
                next.launchAtLogin = settings.launchAtLogin
            }
        }
        settings = next
        attempt { try store.save(next) }
        monitor.update(settings: next)
        applyAll()
    }

    public func clearError() { errorMessage = nil }

    // MARK: Queries

    public func wallpaper(for display: DisplayID) -> Wallpaper? {
        guard let id = settings.wallpaperID(for: display) else { return nil }
        return wallpapers.first { $0.id == id }
    }

    public func thumbnailURL(for wallpaper: Wallpaper) -> URL? { library.thumbnailURL(for: wallpaper) }

    // MARK: Applying state

    private func applyAll() {
        engine.setScaling(settings.scaling)
        engine.setAudio(muted: settings.isMuted, volume: settings.volume)
        applyContent()
    }

    private func applyContent() {
        for display in displays {
            let content = wallpaper(for: display.id).map {
                WallpaperContent(wallpaperID: $0.id, url: library.fileURL(for: $0), kind: $0.kind)
            }
            engine.setContent(content, for: display.id)
            applyPause(display.id)
        }
    }

    /// Only the first display's wallpaper is shared.
    private func publishCurrentWallpaper() {
        guard let publisher, let display = displays.first else { return }
        let reasons = pauseReasons[display.id] ?? []
        let shared = wallpaper(for: display.id).flatMap { wallpaper in
            library.thumbnailURL(for: wallpaper).map {
                SharedWallpaper(
                    id: wallpaper.id, kind: wallpaper.kind, mediaURL: library.fileURL(for: wallpaper), imageURL: $0,
                    isPaused: !reasons.isDisjoint(with: [.user, .battery, .lowPowerMode]))
            }
        }
        guard published != .some(shared) else { return }
        published = .some(shared)
        attempt { try publisher.publish(shared) }
    }

    private func applyPause(_ display: DisplayID) {
        var reasons = monitor.reasons
        if settings.pauseWhenCovered && engine.hiddenDisplays.contains(display) { reasons.insert(.covered) }
        if settings.isPausedByUser { reasons.insert(.user) }
        if pauseReasons[display] != reasons { pauseReasons[display] = reasons }
        engine.setPaused(!reasons.isEmpty, for: display)
        if display == displays.first?.id { publishCurrentWallpaper() }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { errorMessage = error.localizedDescription }
    }
}

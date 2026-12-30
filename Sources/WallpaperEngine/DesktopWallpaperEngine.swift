import AnimatedBGCore
import AppKit

/// Shows one desktop-level window per display that has content.
@MainActor
public final class DesktopWallpaperEngine: WallpaperRendering {
    public var displays: [DisplayInfo] { screens.map(\.info) }
    public var onDisplaysChanged: (([DisplayInfo]) -> Void)?
    public var onVisibilityChanged: ((DisplayID) -> Void)?
    public var hiddenDisplays: Set<DisplayID> {
        Set(surfaces.filter { isOccluded($0.value.window) }.keys)
    }

    private(set) var surfaces: [DisplayID: WallpaperSurface] = [:]
    /// Main display first.
    private var screens: [Screen]
    /// Kept apart from the surfaces so that it survives content changes and reconnections.
    private var pausedDisplays: Set<DisplayID> = []
    private var scaling = ScalingMode.fill
    private var isMuted = true
    private var volume = 0.5

    private let readScreens: () -> [Screen]
    private let showsWindows: Bool
    private let isOccluded: (NSWindow) -> Bool

    public convenience init() {
        self.init(readScreens: Screen.connected, showsWindows: true)
    }

    /// Tests pass fake screens and keep the windows off screen.
    init(
        readScreens: @escaping () -> [Screen], showsWindows: Bool,
        isOccluded: @escaping (NSWindow) -> Bool = { $0.isVisible && !$0.occlusionState.contains(.visible) }
    ) {
        self.readScreens = readScreens
        self.showsWindows = showsWindows
        self.isOccluded = isOccluded
        screens = readScreens()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // The window server works out visibility itself, taking transparency into account.
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged),
            name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    }

    public func setContent(_ content: WallpaperContent?, for display: DisplayID) {
        guard surfaces[display]?.content != content else { return }
        let previous = surfaces.removeValue(forKey: display)
        if let content, let screen = screens.first(where: { $0.info.id == display }) {
            let surface = WallpaperSurface(
                content: content, screen: screen, replacing: previous, showsWindow: showsWindows)
            surface.player.setScaling(scaling)
            surface.player.setPaused(pausedDisplays.contains(display))
            surfaces[display] = surface
        } else {
            previous?.close()
        }
        applyAudio()
    }

    public func setPaused(_ paused: Bool, for display: DisplayID) {
        let changed = paused
            ? pausedDisplays.insert(display).inserted
            : pausedDisplays.remove(display) != nil
        guard changed else { return }
        surfaces[display]?.player.setPaused(paused)
        applyAudio()
    }

    public func setScaling(_ mode: ScalingMode) {
        guard mode != scaling else { return }
        scaling = mode
        surfaces.values.forEach { $0.player.setScaling(mode) }
    }

    public func setAudio(muted: Bool, volume: Double) {
        isMuted = muted
        self.volume = volume
        applyAudio()
    }

    public func tearDown() {
        NotificationCenter.default.removeObserver(self)
        surfaces.values.forEach { $0.close() }
        surfaces = [:]
    }

    /// The display allowed to emit sound: the first one playing a video, the main display first.
    var audibleDisplay: DisplayID? {
        screens.map(\.info.id).first {
            surfaces[$0]?.content.kind == .video && !pausedDisplays.contains($0)
        }
    }

    private func applyAudio() {
        let audible = audibleDisplay
        for (display, surface) in surfaces {
            surface.player.setAudio(muted: isMuted || display != audible, volume: volume)
        }
    }

    @objc private func occlusionChanged(_ notification: Notification) {
        let window = notification.object as? NSWindow
        guard let display = surfaces.first(where: { $0.value.window === window })?.key else { return }
        onVisibilityChanged?(display)
    }

    @objc private func screenParametersChanged() {
        let old = screens
        screens = readScreens()
        guard screens != old else { return }

        for (display, surface) in surfaces {
            if let screen = screens.first(where: { $0.info.id == display }) {
                surface.move(to: screen)
            } else {
                surface.close()
                surfaces[display] = nil
            }
        }
        applyAudio()

        let sameLayout = displays == old.map(\.info)
            && screens.map(\.frame.origin) == old.map(\.frame.origin)
        if !sameLayout { onDisplaysChanged?(displays) }
    }
}

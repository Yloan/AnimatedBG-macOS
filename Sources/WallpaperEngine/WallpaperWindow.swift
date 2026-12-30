import AppKit

/// Sits above the system wallpaper and behind the desktop icons, and never takes focus.
final class WallpaperWindow: NSWindow {
    init(frame: CGRect, layer: CALayer) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        isRestorable = false
        // Hiding the app (Cmd-H) must not hide the wallpaper.
        canHide = false
        hasShadow = false
        animationBehavior = .none
        backgroundColor = .black

        // Setting the layer before `wantsLayer` makes the view host it and keep it at its size.
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.layer = layer
        view.wantsLayer = true
        contentView = view
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit would otherwise be free to move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

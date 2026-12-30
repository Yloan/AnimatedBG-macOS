import AppKit
import SwiftUI

/// Brings a SwiftUI window to the front. An accessory app is usually inactive when its menu is
/// used, so `openWindow` and `openSettings` alone can leave the window behind the other apps.
@MainActor
final class FrontWindow {
    static let libraryID = "library"
    static let library = FrontWindow()
    static let settings = FrontWindow()

    private weak var window: NSWindow?
    private var isRequested = false

    func show(_ open: () -> Void) {
        isRequested = true
        NSApp.activate(ignoringOtherApps: true)
        open()
        raiseSoon()
    }

    fileprivate func attach(_ window: NSWindow) {
        self.window = window
        raiseSoon()
    }

    /// Deferred: the menu must finish closing, and a new window must first be set up by SwiftUI.
    private func raiseSoon() {
        DispatchQueue.main.async { [self] in
            guard isRequested, let window else { return }
            isRequested = false
            NSApp.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }

    fileprivate final class ReaderView: NSView {
        var front: FrontWindow?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { front?.attach(window) }
        }
    }
}

/// Tells a `FrontWindow` which window hosts the view.
struct WindowReader: NSViewRepresentable {
    let front: FrontWindow

    func makeNSView(context: Context) -> NSView {
        let view = FrontWindow.ReaderView()
        view.front = front
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

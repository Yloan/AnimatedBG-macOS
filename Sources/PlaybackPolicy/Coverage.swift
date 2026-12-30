import AnimatedBGCore
import CoreGraphics

/// A window as listed by the window server; `bounds` has a top-left origin.
struct WindowSnapshot {
    var ownerPID: Int32
    var layer: Int
    var alpha: Double
    var bounds: CGRect
}

/// A display and the part of it left free by the menu bar and the Dock, with a top-left origin.
struct DisplayArea {
    var id: DisplayID
    var visibleArea: CGRect
}

enum Coverage {
    /// Wide enough for the thin margin macOS can leave around tiled windows.
    static let tolerance: CGFloat = 10
    static let minimumAlpha = 0.99

    /// Displays hidden by a single window. A full-screen window contains the visible area too,
    /// including on notched screens where it may stop below the camera housing.
    static func coveredDisplays(
        _ displays: [DisplayArea], windows: [WindowSnapshot], ownPID: Int32
    ) -> Set<DisplayID> {
        let candidates = windows.filter {
            $0.layer == 0 && $0.alpha >= minimumAlpha && $0.ownerPID != ownPID
        }
        return Set(displays.filter { display in
            let required = display.visibleArea.insetBy(dx: tolerance, dy: tolerance)
            return !required.isEmpty && candidates.contains { $0.bounds.contains(required) }
        }.map(\.id))
    }

    /// AppKit's origin is the bottom-left corner of the primary screen, the window server's is
    /// its top-left corner.
    static func topLeftRect(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

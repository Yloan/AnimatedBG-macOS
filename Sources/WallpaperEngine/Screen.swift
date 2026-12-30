import AnimatedBGCore
import AppKit

/// The part of `NSScreen` the engine needs.
struct Screen: Equatable {
    let info: DisplayInfo
    let frame: CGRect
    let scale: CGFloat

    var pixelSize: CGSize {
        CGSize(width: frame.width * scale, height: frame.height * scale)
    }

    @MainActor
    static func connected() -> [Screen] {
        unique(NSScreen.screens.compactMap { screen in
            screen.stableDisplayID.map {
                Screen(
                    info: DisplayInfo(id: $0, name: screen.localizedName),
                    frame: screen.frame, scale: screen.backingScaleFactor)
            }
        })
    }

    /// Mirrored screens can report the same identifier; the first one wins.
    static func unique(_ screens: [Screen]) -> [Screen] {
        var seen: Set<DisplayID> = []
        return screens.filter { seen.insert($0.info.id).inserted }
    }
}

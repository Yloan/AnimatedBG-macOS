import AnimatedBGCore
import AppKit

/// Stub: replaced by task A.
@MainActor
public final class DesktopWallpaperEngine: WallpaperRendering {
    public var displays: [DisplayInfo] { [] }
    public var onDisplaysChanged: (([DisplayInfo]) -> Void)?
    public init() {}
    public func setContent(_ content: WallpaperContent?, for display: DisplayID) {}
    public func setPaused(_ paused: Bool, for display: DisplayID) {}
    public func setScaling(_ mode: ScalingMode) {}
    public func setAudio(muted: Bool, volume: Double) {}
    public func tearDown() {}
}

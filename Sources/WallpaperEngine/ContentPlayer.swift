import AnimatedBGCore
import AVFoundation
import os

let log = Logger(subsystem: "AnimatedBG", category: "WallpaperEngine")

/// Plays one file in a layer, in a loop. Starts playing once loaded, unless paused.
@MainActor
protocol ContentPlayer: AnyObject {
    var layer: CALayer { get }
    /// Called with `true` once the first frame is ready, and with `false` if the file cannot be
    /// played, which can also happen after a successful start.
    var onLoaded: ((Bool) -> Void)? { get set }
    func setPaused(_ paused: Bool)
    func setScaling(_ mode: ScalingMode)
    func setAudio(muted: Bool, volume: Double)
    /// Size of the display in pixels.
    func setPixelSize(_ size: CGSize)
    /// Frees the resources; the player cannot be used afterwards.
    func stop()
}

extension ScalingMode {
    var videoGravity: AVLayerVideoGravity {
        switch self {
        case .fill: .resizeAspectFill
        case .fit: .resizeAspect
        case .stretch: .resize
        }
    }

    var contentsGravity: CALayerContentsGravity {
        switch self {
        case .fill: .resizeAspectFill
        case .fit: .resizeAspect
        case .stretch: .resize
        }
    }
}

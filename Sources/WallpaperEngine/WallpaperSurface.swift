import AnimatedBGCore
import AppKit

/// One wallpaper on one display: a window and its player.
@MainActor
final class WallpaperSurface {
    let content: WallpaperContent
    let player: any ContentPlayer
    let window: WallpaperWindow
    /// Stays visible, frozen, until this surface has a frame to show: avoids a black flash.
    private var replaced: WallpaperSurface?

    init(content: WallpaperContent, screen: Screen, replacing: WallpaperSurface?, showsWindow: Bool) {
        self.content = content
        replaced = replacing
        replacing?.player.setPaused(true)
        player = switch content.kind {
        case .video: VideoPlayer(url: content.url)
        case .gif: GIFPlayer(url: content.url, pixelSize: screen.pixelSize)
        }
        window = WallpaperWindow(frame: screen.frame, layer: player.layer)
        // When loading fails the window stays hidden and the system wallpaper is visible.
        player.onLoaded = { [weak self] succeeded in
            guard let self else { return }
            if !succeeded {
                window.orderOut(nil)
            } else if showsWindow {
                window.orderFrontRegardless()
            }
            replaced?.close()
            replaced = nil
        }
    }

    func move(to screen: Screen) {
        window.setFrame(screen.frame, display: true)
        player.setPixelSize(screen.pixelSize)
        replaced?.move(to: screen)
    }

    func close() {
        player.onLoaded = nil
        player.stop()
        window.close()
        replaced?.close()
        replaced = nil
    }
}

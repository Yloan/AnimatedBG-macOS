import AnimatedBGCore
import AppKit
import AppUI
import PlaybackPolicy
import ServiceManagement
import SwiftUI
import WallpaperEngine
import WallpaperLibrary

@main
struct AnimatedBGApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene { AppScenes(model: delegate.model) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel

    override init() {
        do {
            model = AppModel(
                engine: DesktopWallpaperEngine(),
                library: try FileWallpaperLibrary(),
                store: try FileSettingsStore(),
                monitor: SystemPlaybackMonitor(),
                setLaunchAtLogin: { enabled in
                    if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                }
            )
        } catch {
            fatalError("Cannot open the library: \(error)")
        }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}

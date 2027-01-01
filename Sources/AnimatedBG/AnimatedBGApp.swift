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
                lockScreen: try SystemLockScreen(),
                setLaunchAtLogin: { enabled in
                    if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                }
            )
        } catch {
            // Going on with default data could overwrite the user's files.
            Self.showFatalError(error)
            exit(EXIT_FAILURE)
        }
        super.init()
    }

    private static func showFatalError(_ error: any Error) {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.activate()
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "AnimatedBG ne peut pas ouvrir sa bibliothèque"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "Quitter")
        alert.runModal()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }
}

import AnimatedBGCore
import SwiftUI

/// Every scene of the app: menu bar item, library window and settings.
public struct AppScenes: Scene {
    private let model: AppModel

    public init(model: AppModel) { self.model = model }

    public var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            MenuBarIcon(model: model)
        }
        .menuBarExtraStyle(.menu)

        libraryWindow

        Settings {
            SettingsView(model: model)
                .background(WindowReader(front: .settings))
        }
    }

    private var libraryWindow: some Scene {
        let window = Window("Fonds d'écran animés", id: FrontWindow.libraryID) {
            LibraryView(model: model)
                .background(WindowReader(front: .library))
        }
        .defaultSize(width: 820, height: 560)

        // The app also starts at login: it must not open its window by itself.
        if #available(macOS 15, *) {
            return window.defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
        } else {
            return window
        }
    }
}

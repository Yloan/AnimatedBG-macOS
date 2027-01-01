import AnimatedBGCore
import SwiftUI

struct MenuBarIcon: View {
    let model: AppModel

    var body: some View {
        let status = PlaybackStatus(model: model)
        Image(systemName: status.symbolName)
            .accessibilityLabel("AnimatedBG, \(status.text)")
    }
}

struct MenuContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let status = PlaybackStatus(model: model)
        Text(status.text)
        if model.errorMessage != nil {
            // The library window shows the message; a menu cannot present an alert.
            Button("Afficher l'erreur…", action: openLibrary)
        }
        Button(model.settings.isPausedByUser ? "Reprendre" : "Pause") { model.togglePause() }
            .disabled(status == .noWallpaper)

        Divider()

        wallpaperMenu
        LockScreenMenu(model: model, onStart: openLibrary)
        Toggle("Couper le son", isOn: model.binding(\.isMuted))

        Divider()

        Button("Ouvrir la bibliothèque…", action: openLibrary)
            .keyboardShortcut("o")
        Button("Réglages…") {
            FrontWindow.settings.show { openSettings() }
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quitter AnimatedBG") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func openLibrary() {
        FrontWindow.library.show { openWindow(id: FrontWindow.libraryID) }
    }

    private var wallpaperMenu: some View {
        let target = WallpaperTarget.allDisplays
        let selectedID = target.selectedID(settings: model.settings, displays: model.displays)
        return Menu(model.displays.count > 1 ? "Fond d'écran (tous les écrans)" : "Fond d'écran") {
            ForEach(model.wallpapers) { wallpaper in
                Toggle(wallpaper.name, isOn: Binding { wallpaper.id == selectedID } set: { _ in
                    model.select(wallpaper.id)
                })
            }
            Divider()
            Button(target.clearTitle(settings: model.settings)) { model.select(nil) }
                .disabled(!target.canClear(settings: model.settings))
        }
        .disabled(model.wallpapers.isEmpty)
    }
}

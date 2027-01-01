import AnimatedBGCore
import AppKit
import SwiftUI

/// Chooses the video of the lock screen, from the menu bar or from the library window.
struct LockScreenMenu: View {
    static let title = "Écran de verrouillage"

    let model: AppModel
    /// Shows the library window, which displays the progress and the next step.
    var onStart: () -> Void = {}

    var body: some View {
        Menu(Self.title, systemImage: "lock.display") {
            ForEach(model.wallpapers) { wallpaper in
                Toggle(wallpaper.name, isOn: Binding { wallpaper.id == model.lockScreenWallpaperID } set: { _ in
                    onStart()
                    Task { await model.showOnLockScreen(wallpaper) }
                })
            }
            Divider()
            Button("Ouvrir les réglages de macOS…", action: SystemWallpaperSettings.open)
            Button("Retirer de l'écran de verrouillage") {
                onStart()
                model.removeFromLockScreen()
            }
            .disabled(!model.isLockScreenInstalled)
        }
        .disabled(model.isPreparingLockScreen || (model.wallpapers.isEmpty && !model.isLockScreenInstalled))
    }
}

enum SystemWallpaperSettings {
    @MainActor static func open() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}

extension LockScreenNotice {
    var title: String {
        switch self {
        case .ready: "Votre écran de verrouillage est prêt"
        case .chooseInSystemSettings: "Encore une étape, une seule fois"
        case .chooseAnotherFirst: "macOS utilise encore cette vidéo"
        }
    }

    var message: String {
        switch self {
        case .ready:
            "Verrouillez le Mac avec Contrôle + Commande + Q pour voir la vidéo."
        case .chooseInSystemSettings:
            "Dans Réglages Système > Fond d'écran, descendez jusqu'à « AnimatedBG » et cliquez sur la vidéo.\n\n"
                + "Ensuite, vous pourrez changer de vidéo directement ici."
        case .chooseAnotherFirst:
            "Choisissez d'abord un autre fond dans Réglages Système > Fond d'écran, puis retirez la vidéo. "
                + "Sinon, l'écran de verrouillage deviendrait noir."
        }
    }
}

extension View {
    func lockScreenAlert(_ model: AppModel) -> some View {
        alert(
            model.lockScreenNotice?.title ?? "",
            isPresented: Binding { model.lockScreenNotice != nil } set: { if !$0 { model.clearLockScreenNotice() } },
            presenting: model.lockScreenNotice
        ) { notice in
            if notice == .ready {
                Button("OK") {}
            } else {
                Button("Ouvrir les réglages", action: SystemWallpaperSettings.open)
                Button("Plus tard", role: .cancel) {}
            }
        } message: { Text($0.message) }
    }
}

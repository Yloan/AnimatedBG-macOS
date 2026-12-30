import AnimatedBGCore
import Foundation

/// Where a click in the library applies.
enum WallpaperTarget: Hashable {
    case allDisplays
    case display(DisplayID)

    var displayID: DisplayID? {
        if case .display(let id) = self { id } else { nil }
    }

    /// Falls back to every display when the chosen one is unplugged or is the only one.
    func resolved(among displays: [DisplayInfo]) -> WallpaperTarget {
        guard displays.count > 1, displays.contains(where: { $0.id == displayID }) else { return .allDisplays }
        return self
    }

    /// The wallpaper to mark as selected; for every display, only one that they all share.
    func selectedID(settings: AppSettings, displays: [DisplayInfo]) -> UUID? {
        if let displayID { return settings.wallpaperID(for: displayID) }
        guard let first = displays.first else { return settings.defaultWallpaperID }
        let id = settings.wallpaperID(for: first.id)
        return displays.allSatisfy { settings.wallpaperID(for: $0.id) == id } ? id : nil
    }

    func canClear(settings: AppSettings) -> Bool {
        if let displayID { return settings.perDisplay[displayID.rawValue] != nil }
        return settings.defaultWallpaperID != nil || !settings.perDisplay.isEmpty
    }

    /// Clearing one display makes it follow the common wallpaper again, when there is one.
    func clearTitle(settings: AppSettings) -> String {
        displayID != nil && settings.defaultWallpaperID != nil
            ? "Utiliser le fond commun" : "Retirer le fond animé"
    }
}

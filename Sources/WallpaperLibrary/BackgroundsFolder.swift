import AnimatedBGCore
import Foundation

/// Keeps the current wallpaper in `~/Documents/backgrounds`:
/// - `fond-actuel.jpg`, a still image for any program;
/// - `Fond AnimatedBG.user.js`, for Safari. Web pages cannot read local files, but the Userscripts
///   extension reads its scripts from disk at each page load, so the pictures travel inside a script.
@MainActor
public final class BackgroundsFolder: CurrentWallpaperPublishing {
    static let imageName = "fond-actuel.jpg"
    static let scriptName = "Fond AnimatedBG.user.js"

    private let folder: URL
    private var animationTask: Task<Void, Never>?
    /// Wallpaper whose animation is being made.
    private var pendingID: UUID?
    /// When the wallpaper stopped; the desktop is frozen on that moment of the loop.
    private var pausedAt: Double?

    public init(folderURL: URL? = nil) {
        folder = folderURL ?? URL.documentsDirectory.appending(component: "backgrounds", directoryHint: .isDirectory)
    }

    /// Writes the still image at once. The animation takes a few seconds and follows.
    public func publish(_ wallpaper: SharedWallpaper?) throws {
        pausedAt = wallpaper?.isPaused == true ? WallpaperClock.now : nil
        // Only the pause changed: it is written with the animation.
        if let pendingID, pendingID == wallpaper?.id { return }
        animationTask?.cancel()
        animationTask = nil
        pendingID = nil
        if let wallpaper, let rest = finishedScript(for: wallpaper.id) {
            try Storage.wrappingErrors { try write(Self.header + Self.marker(wallpaper.id) + pauseLine + rest) }
            return
        }
        let image = try Storage.wrappingErrors {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let image = try wallpaper.map { try Data(contentsOf: $0.imageURL) }
            let imageCopy = folder.appending(component: Self.imageName)
            if let image {
                try image.write(to: imageCopy, options: .atomic)
            } else if FileManager.default.fileExists(atPath: imageCopy.path) {
                try FileManager.default.removeItem(at: imageCopy)
            }
            // Never removed: Userscripts would forget it until its menu is opened again.
            try write(Self.header + Self.stillLine(image))
            return image
        }
        guard let wallpaper, let image else { return }
        pendingID = wallpaper.id
        animationTask = Task { [weak self] in
            // Best effort: without it, Safari shows the still image.
            let sheet = try? await AnimationSheet.make(of: wallpaper.mediaURL, kind: wallpaper.kind)
            guard let self, !Task.isCancelled else { return }
            pendingID = nil
            guard let sheet else { return }
            try? write(Self.header + Self.marker(wallpaper.id) + pauseLine
                + Self.stillLine(image) + Self.animationLine(sheet))
        }
    }

    func waitForAnimation() async { await animationTask?.value }

    private var scriptURL: URL { folder.appending(component: Self.scriptName) }

    private func write(_ script: String) throws {
        try Data(script.utf8).write(to: scriptURL, options: .atomic)
    }

    /// What follows the pause line when the animation of this wallpaper is already in the script.
    /// Avoids making it again when the app starts or pauses.
    private func finishedScript(for id: UUID) -> Substring? {
        let start = Self.header + Self.marker(id)
        guard FileManager.default.fileExists(atPath: folder.appending(component: Self.imageName).path),
              let script = try? String(contentsOf: scriptURL, encoding: .utf8), script.hasPrefix(start)
        else { return nil }
        let body = script.dropFirst(start.count)
        return body.firstIndex(of: "\n").map { body[body.index(after: $0)...] }
    }

    /// Change the number when the format of the script changes.
    private static func marker(_ id: UUID) -> String { "// animation 2 \(id.uuidString)\n" }

    private var pauseLine: String { "globalThis.safariTranslucidePause = \(pausedAt.map { "\($0)" } ?? "null");\n" }

    /// Must stay the same: Userscripts only reads it again when its menu is opened.
    private static let header = """
        // ==UserScript==
        // @name         Fond AnimatedBG
        // @description  Fond d'écran actuel d'AnimatedBG, pour Safari translucide. Fichier généré, ne pas modifier.
        // @match        *://*/*
        // @run-at       document-start
        // @inject-into  content
        // @weight       999
        // @noframes
        // ==/UserScript==

        """

    private static func dataURL(_ jpeg: Data) -> String { "data:image/jpeg;base64,\(jpeg.base64EncodedString())" }

    private static func stillLine(_ image: Data?) -> String {
        "globalThis.safariTranslucideFond = \"\(image.map(dataURL) ?? "")\";\n"
    }

    private static func animationLine(_ sheet: AnimationSheet) -> String {
        """
        globalThis.safariTranslucideAnimation = { columns: \(AnimationSheet.columns), count: \(sheet.count), \
        width: \(sheet.frameWidth), height: \(sheet.frameHeight), duration: \(sheet.duration), \
        src: "\(dataURL(sheet.jpeg))" };

        """
    }
}

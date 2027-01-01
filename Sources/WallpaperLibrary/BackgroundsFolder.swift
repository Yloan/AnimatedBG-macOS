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

    public init(folderURL: URL? = nil) {
        folder = folderURL ?? URL.documentsDirectory.appending(component: "backgrounds", directoryHint: .isDirectory)
    }

    /// Writes the still image at once. The animation takes a few seconds and follows.
    public func publish(_ wallpaper: SharedWallpaper?) throws {
        animationTask?.cancel()
        animationTask = nil
        if let wallpaper, isComplete(for: wallpaper) { return }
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
            try write(Self.script(image: image))
            return image
        }
        guard let wallpaper, let image else { return }
        animationTask = Task { [weak self] in
            // Best effort: without it, Safari shows the still image.
            guard let sheet = try? await AnimationSheet.make(of: wallpaper.mediaURL, kind: wallpaper.kind),
                  !Task.isCancelled
            else { return }
            try? self?.write(Self.script(image: image, animation: sheet, id: wallpaper.id))
        }
    }

    func waitForAnimation() async { await animationTask?.value }

    private var scriptURL: URL { folder.appending(component: Self.scriptName) }

    private func write(_ script: String) throws {
        try Data(script.utf8).write(to: scriptURL, options: .atomic)
    }

    /// Avoids making the animation again each time the app starts.
    private func isComplete(for wallpaper: SharedWallpaper) -> Bool {
        guard FileManager.default.fileExists(atPath: folder.appending(component: Self.imageName).path),
              let script = try? String(contentsOf: scriptURL, encoding: .utf8)
        else { return false }
        return script.hasPrefix(Self.header + Self.marker(wallpaper.id))
    }

    /// Change the number when the format of the animation changes.
    private static func marker(_ id: UUID) -> String { "// animation 1 \(id.uuidString)\n" }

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

    private static func script(image: Data?, animation: AnimationSheet? = nil, id: UUID? = nil) -> String {
        var script = header
        if let id { script += marker(id) }
        script += "globalThis.safariTranslucideFond = \"\(image.map(dataURL) ?? "")\";\n"
        if let animation {
            script += """
                globalThis.safariTranslucideAnimation = { columns: \(AnimationSheet.columns), count: \(animation.count), \
                width: \(animation.frameWidth), height: \(animation.frameHeight), fps: \(animation.framesPerSecond), \
                src: "\(dataURL(animation.jpeg))" };

                """
        }
        return script
    }
}

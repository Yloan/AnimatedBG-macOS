import AnimatedBGCore
import Foundation

/// Keeps a still image of the current wallpaper in `~/Documents/backgrounds`:
/// - `fond-actuel.jpg`, for any program;
/// - `Fond AnimatedBG.user.js`, for Safari. Web pages cannot read local files, but the Userscripts
///   extension reads its scripts from disk at each page load, so the image travels inside a script.
@MainActor
public final class BackgroundsFolder: CurrentWallpaperPublishing {
    static let imageName = "fond-actuel.jpg"
    static let scriptName = "Fond AnimatedBG.user.js"

    private let folder: URL

    public init(folderURL: URL? = nil) {
        folder = folderURL ?? URL.documentsDirectory.appending(component: "backgrounds", directoryHint: .isDirectory)
    }

    public func publish(imageURL: URL?) throws {
        try Storage.wrappingErrors {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let image = try imageURL.map { try Data(contentsOf: $0) }
            let imageCopy = folder.appending(component: Self.imageName)
            if let image {
                try image.write(to: imageCopy, options: .atomic)
            } else if FileManager.default.fileExists(atPath: imageCopy.path) {
                try FileManager.default.removeItem(at: imageCopy)
            }
            // Never removed: Userscripts would forget it until its menu is opened again.
            try Data(Self.script(for: image).utf8)
                .write(to: folder.appending(component: Self.scriptName), options: .atomic)
        }
    }

    /// The header must stay the same: Userscripts only reads it again when its menu is opened.
    static func script(for image: Data?) -> String {
        let value = image.map { "data:image/jpeg;base64,\($0.base64EncodedString())" } ?? ""
        return """
            // ==UserScript==
            // @name         Fond AnimatedBG
            // @description  Fond d'écran actuel d'AnimatedBG, pour Safari translucide. Fichier généré, ne pas modifier.
            // @match        *://*/*
            // @run-at       document-start
            // @inject-into  content
            // @weight       999
            // @noframes
            // ==/UserScript==
            globalThis.safariTranslucideFond = "\(value)";

            """
    }
}

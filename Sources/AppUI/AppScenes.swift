import AnimatedBGCore
import SwiftUI

/// Stub: replaced by task D. The executable only embeds `AppScenes(model:)`.
public struct AppScenes: Scene {
    private let model: AppModel
    public init(model: AppModel) { self.model = model }
    public var body: some Scene {
        MenuBarExtra("AnimatedBG", systemImage: "play.rectangle.on.rectangle") {
            Button("Quitter") { NSApplication.shared.terminate(nil) }
        }
    }
}

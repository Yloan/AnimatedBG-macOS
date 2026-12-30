import AnimatedBGCore
import Foundation

/// Settings kept in `settings.json`.
@MainActor
public final class FileSettingsStore: SettingsStoring {
    private let url: URL
    private var settings: AppSettings

    public init(rootURL: URL? = nil) throws {
        url = try Storage.prepareRoot(rootURL).appending(component: "settings.json")
        settings = try Storage.load(AppSettings.self, from: url) ?? AppSettings()
    }

    public func load() -> AppSettings { settings }

    public func save(_ settings: AppSettings) throws {
        try Storage.save(settings, to: url)
        self.settings = settings
    }
}

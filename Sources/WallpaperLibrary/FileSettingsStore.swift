import AnimatedBGCore
import Foundation

/// Stub: replaced by task B.
@MainActor
public final class FileSettingsStore: SettingsStoring {
    public init(rootURL: URL? = nil) throws {}
    public func load() -> AppSettings { AppSettings() }
    public func save(_ settings: AppSettings) throws {}
}

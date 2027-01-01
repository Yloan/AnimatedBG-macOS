import Foundation

public enum WallpaperKind: String, Codable, Sendable, CaseIterable {
    case video
    case gif
}

/// A wallpaper imported in the library. `fileName` and `thumbnailName` are relative to
/// the library's folders; ask the `WallpaperLibraryProviding` for absolute URLs.
public struct Wallpaper: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var kind: WallpaperKind
    public var fileName: String
    public var thumbnailName: String?
    public var addedAt: Date

    public init(
        id: UUID = UUID(), name: String, kind: WallpaperKind,
        fileName: String, thumbnailName: String? = nil, addedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.fileName = fileName
        self.thumbnailName = thumbnailName
        self.addedAt = addedAt
    }
}

public enum ScalingMode: String, Codable, Sendable, CaseIterable {
    /// Covers the screen, cropping if needed.
    case fill
    /// Shows the whole image, with black bars if needed.
    case fit
    /// Distorts to the screen size.
    case stretch
}

/// Stable identifier of a physical display (survives reboot and reconnection).
public struct DisplayID: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

public struct DisplayInfo: Identifiable, Hashable, Sendable {
    public let id: DisplayID
    public let name: String
    public init(id: DisplayID, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    /// Wallpaper shown on displays that have no entry in `perDisplay`.
    public var defaultWallpaperID: UUID?
    /// Keyed by `DisplayID.rawValue`.
    public var perDisplay: [String: UUID]
    public var scaling: ScalingMode
    public var isMuted: Bool
    /// 0...1
    public var volume: Double
    public var isPausedByUser: Bool
    public var pauseOnBattery: Bool
    public var pauseInLowPowerMode: Bool
    public var pauseWhenCovered: Bool
    public var launchAtLogin: Bool

    public init(
        defaultWallpaperID: UUID? = nil, perDisplay: [String: UUID] = [:],
        scaling: ScalingMode = .fill, isMuted: Bool = true, volume: Double = 0.5,
        isPausedByUser: Bool = false, pauseOnBattery: Bool = true,
        pauseInLowPowerMode: Bool = true, pauseWhenCovered: Bool = true,
        launchAtLogin: Bool = false
    ) {
        self.defaultWallpaperID = defaultWallpaperID
        self.perDisplay = perDisplay
        self.scaling = scaling
        self.isMuted = isMuted
        self.volume = volume
        self.isPausedByUser = isPausedByUser
        self.pauseOnBattery = pauseOnBattery
        self.pauseInLowPowerMode = pauseInLowPowerMode
        self.pauseWhenCovered = pauseWhenCovered
        self.launchAtLogin = launchAtLogin
    }

    /// Missing keys fall back to defaults so that older settings files keep loading.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        defaultWallpaperID = try c.decodeIfPresent(UUID.self, forKey: .defaultWallpaperID)
        perDisplay = try c.decodeIfPresent([String: UUID].self, forKey: .perDisplay) ?? d.perDisplay
        scaling = try c.decodeIfPresent(ScalingMode.self, forKey: .scaling) ?? d.scaling
        isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) ?? d.isMuted
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? d.volume
        isPausedByUser = try c.decodeIfPresent(Bool.self, forKey: .isPausedByUser) ?? d.isPausedByUser
        pauseOnBattery = try c.decodeIfPresent(Bool.self, forKey: .pauseOnBattery) ?? d.pauseOnBattery
        pauseInLowPowerMode = try c.decodeIfPresent(Bool.self, forKey: .pauseInLowPowerMode) ?? d.pauseInLowPowerMode
        pauseWhenCovered = try c.decodeIfPresent(Bool.self, forKey: .pauseWhenCovered) ?? d.pauseWhenCovered
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
    }

    public func wallpaperID(for display: DisplayID) -> UUID? {
        perDisplay[display.rawValue] ?? defaultWallpaperID
    }
}

/// Why playback is suspended. Empty set = playing.
public enum PauseReason: String, Codable, Hashable, Sendable, CaseIterable {
    case user
    case battery
    case lowPowerMode
    case displayAsleep
    case sessionLocked
    /// Opaque windows hide the whole wallpaper of that display.
    case covered
}

public enum LockScreenNotice: Equatable, Sendable {
    case ready, chooseInSystemSettings, chooseAnotherFirst
}

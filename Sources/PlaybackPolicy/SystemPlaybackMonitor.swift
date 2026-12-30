import AnimatedBGCore
import AppKit

/// Stub: replaced by task C.
@MainActor
public final class SystemPlaybackMonitor: PlaybackMonitoring {
    public var onChange: ((DisplayID, Set<PauseReason>) -> Void)?
    public init() {}
    public func reasons(for display: DisplayID) -> Set<PauseReason> { [] }
    public func update(settings: AppSettings) {}
    public func start() {}
    public func stop() {}
}

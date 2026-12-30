import AnimatedBGCore
import AppKit

/// Watches the system and reports why playback must be suspended. Driven by notifications only:
/// nothing runs between two changes.
/// After `stop()`, the last known reasons stay readable but are no longer updated.
@MainActor
public final class SystemPlaybackMonitor: PlaybackMonitoring {
    public var onChange: (() -> Void)?
    public private(set) var reasons: Set<PauseReason> = []

    private(set) var isRunning = false
    private(set) var state = SystemState()
    private(set) var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var settings = AppSettings()

    private lazy var powerSource = PowerSourceObserver { [weak self] in
        self?.change { $0.onBattery = SystemReadings.isOnBattery }
    }
    private lazy var screenLock = ScreenLockObserver { [weak self] locked in
        self?.change { $0.screenLocked = locked }
    }

    public init() {}

    public func update(settings: AppSettings) {
        self.settings = settings
        refresh()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        state = SystemReadings.state
        powerSource.start()
        screenLock.start()
        observeLowPowerMode()
        observeSleepAndSession()
        refresh()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        powerSource.stop()
        screenLock.stop()
        for observer in observers { observer.center.removeObserver(observer.token) }
        observers = []
    }

    // MARK: Evaluation

    private func change(_ edit: (inout SystemState) -> Void) {
        edit(&state)
        refresh()
    }

    private func refresh() {
        guard isRunning else { return }
        let current = state.reasons(settings: settings)
        guard current != reasons else { return }
        reasons = current
        onChange?()
    }

    // MARK: Notifications

    private func observeLowPowerMode() {
        // Posted from any thread: hop to the main queue without blocking the sender.
        let token = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.change { $0.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
            }
        }
        observers.append((.default, token))
    }

    private func observeSleepAndSession() {
        observeWorkspace(NSWorkspace.screensDidSleepNotification) { $0.screensAsleep = true }
        observeWorkspace(NSWorkspace.screensDidWakeNotification) { $0.screensAsleep = false }
        observeWorkspace(NSWorkspace.willSleepNotification) { $0.systemAsleep = true }
        observeWorkspace(NSWorkspace.didWakeNotification) { $0.systemAsleep = false }
        observeWorkspace(NSWorkspace.sessionDidResignActiveNotification) { $0.sessionInactive = true }
        observeWorkspace(NSWorkspace.sessionDidBecomeActiveNotification) {
            $0.sessionInactive = false
            // The lock may have changed while the session was in the background.
            $0.screenLocked = SystemReadings.isScreenLocked
        }
    }

    /// Handled synchronously, so that playback is paused before the Mac goes to sleep.
    private func observeWorkspace(
        _ name: Notification.Name, edit: @escaping @MainActor (inout SystemState) -> Void
    ) {
        let center = NSWorkspace.shared.notificationCenter
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.change(edit) }
        }
        observers.append((center, token))
    }
}

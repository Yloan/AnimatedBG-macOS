import AnimatedBGCore
import AppKit

/// Watches the system and reports why playback must be suspended on each display.
/// After `stop()`, the last known reasons stay readable but are no longer updated.
@MainActor
public final class SystemPlaybackMonitor: PlaybackMonitoring {
    public var onChange: ((DisplayID, Set<PauseReason>) -> Void)?

    private(set) var isRunning = false
    private(set) var state = SystemState()
    private(set) var coverageTimer: Timer?
    private(set) var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var settings = AppSettings()
    private var announced = AnnouncedReasons()

    private lazy var powerSource = PowerSourceObserver { [weak self] in
        self?.change { $0.onBattery = SystemReadings.isOnBattery }
    }
    private lazy var screenLock = ScreenLockObserver { [weak self] locked in
        self?.change { $0.screenLocked = locked }
    }

    public init() {}

    public func reasons(for display: DisplayID) -> Set<PauseReason> { announced[display] }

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
        observeWindowsAndScreens()
        refresh()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        powerSource.stop()
        screenLock.stop()
        for observer in observers { observer.center.removeObserver(observer.token) }
        observers = []
        updateCoverageTimer()
    }

    // MARK: Evaluation

    private func change(_ edit: (inout SystemState) -> Void) {
        edit(&state)
        refresh()
    }

    private func refresh() {
        guard isRunning else { return }
        updateCoverageTimer()
        if state.needsCoverage(settings) { state.coveredDisplays = SystemReadings.coveredDisplays }
        let changed = announced.update(
            displays: SystemReadings.displayIDs, state: state, settings: settings)
        for display in changed { onChange?(display, announced[display]) }
    }

    /// Moving or resizing a window sends no notification without the Accessibility permission,
    /// hence the polling.
    private func updateCoverageTimer() {
        guard isRunning && state.needsCoverage(settings) else {
            coverageTimer?.invalidate()
            coverageTimer = nil
            return
        }
        guard coverageTimer == nil else { return }
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        coverageTimer = timer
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

    private func observeWindowsAndScreens() {
        let names = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
        ]
        for name in names { observeWorkspace(name) { _ in } }
        observe(NSApplication.didChangeScreenParametersNotification, in: .default) { _ in }
    }

    private func observeWorkspace(
        _ name: Notification.Name, edit: @escaping @MainActor (inout SystemState) -> Void
    ) {
        observe(name, in: NSWorkspace.shared.notificationCenter, edit: edit)
    }

    /// For notifications posted on the main thread: handled synchronously, so that playback is
    /// paused before the Mac goes to sleep.
    private func observe(
        _ name: Notification.Name, in center: NotificationCenter,
        edit: @escaping @MainActor (inout SystemState) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.change(edit) }
        }
        observers.append((center, token))
    }
}

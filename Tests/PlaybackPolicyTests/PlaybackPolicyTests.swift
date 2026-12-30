import AnimatedBGCore
import AppKit
import Testing
@testable import PlaybackPolicy

@Suite struct PauseRulesTests {
    private let allOff = AppSettings(pauseOnBattery: false, pauseInLowPowerMode: false)

    @Test func nothingToReport() {
        #expect(SystemState().reasons(settings: AppSettings()).isEmpty)
    }

    @Test func optionalReasonsFollowTheirOwnOption() {
        let state = SystemState(onBattery: true, lowPowerMode: true)
        #expect(state.reasons(settings: allOff).isEmpty)
        #expect(state.reasons(settings: AppSettings(pauseInLowPowerMode: false)) == [.battery])
        #expect(state.reasons(settings: AppSettings(pauseOnBattery: false)) == [.lowPowerMode])
    }

    @Test func sleepAndLockIgnoreTheOptions() {
        #expect(SystemState(screensAsleep: true).reasons(settings: allOff) == [.displayAsleep])
        #expect(SystemState(systemAsleep: true).reasons(settings: allOff) == [.displayAsleep])
        #expect(SystemState(screenLocked: true).reasons(settings: allOff) == [.sessionLocked])
        #expect(SystemState(sessionInactive: true).reasons(settings: allOff) == [.sessionLocked])
    }

    @Test func userPauseIsNeverReported() {
        #expect(SystemState().reasons(settings: AppSettings(isPausedByUser: true)).isEmpty)
    }
}

/// Reads the real system, so nothing here may depend on its state.
@MainActor
@Suite(.serialized) struct SystemPlaybackMonitorTests {
    @Test func startAndStopAreIdempotent() {
        let monitor = SystemPlaybackMonitor()
        monitor.stop()
        monitor.update(settings: AppSettings(isPausedByUser: true))
        #expect(!monitor.isRunning)

        for _ in 0..<2 {
            monitor.start()
            let count = monitor.observers.count
            monitor.start()
            #expect(monitor.isRunning && count > 0 && monitor.observers.count == count)
            #expect(monitor.reasons.isDisjoint(with: [.user, .covered]))
            monitor.stop()
            monitor.stop()
            #expect(!monitor.isRunning && monitor.observers.isEmpty)
        }
    }

    @Test func stoppedMonitorIsReleased() {
        var monitor: SystemPlaybackMonitor? = SystemPlaybackMonitor()
        weak let released = monitor
        monitor?.start()
        monitor?.stop()
        monitor = nil
        #expect(released == nil)
    }

    /// These notifications are posted inside this process only.
    @Test func onlyRealChangesAreAnnounced() {
        let monitor = SystemPlaybackMonitor()
        let center = NSWorkspace.shared.notificationCenter
        monitor.start()
        defer { monitor.stop() }
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        var announced: [Bool] = []
        monitor.onChange = { [unowned monitor] in announced.append(monitor.reasons.contains(.displayAsleep)) }
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification] {
            center.post(name: name, object: nil)
            center.post(name: name, object: nil)
        }
        #expect(announced == [true, false])
    }
}

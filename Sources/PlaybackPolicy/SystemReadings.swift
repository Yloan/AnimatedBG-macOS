import AppKit
import IOKit.ps

/// One-shot reads of the system state.
@MainActor
enum SystemReadings {
    static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue()
        else { return false }
        return source as String == kIOPMBatteryPowerKey
    }

    static var isScreenLocked: Bool {
        // Undocumented key, absent when unlocked.
        session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    static var isSessionInactive: Bool {
        !(session[kCGSessionOnConsoleKey as String] as? Bool ?? true)
    }

    static var state: SystemState {
        SystemState(
            onBattery: isOnBattery,
            lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
            screensAsleep: CGDisplayIsAsleep(CGMainDisplayID()) != 0,
            screenLocked: isScreenLocked,
            sessionInactive: isSessionInactive
        )
    }

    private static var session: [String: Any] {
        CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
    }
}

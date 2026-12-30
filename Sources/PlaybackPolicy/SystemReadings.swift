import AnimatedBGCore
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

    static var displayIDs: [DisplayID] { NSScreen.screens.compactMap(\.stableDisplayID) }

    static var coveredDisplays: Set<DisplayID> {
        Coverage.coveredDisplays(
            displayAreas, windows: windows, ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    /// Without an `NSApplication` instance (as in the tests), `visibleFrame` ignores the menu bar
    /// of secondary screens.
    static var displayAreas: [DisplayArea] {
        // The first screen is always the primary one, at the origin of both coordinate systems.
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        return NSScreen.screens.compactMap { screen in
            guard let id = screen.stableDisplayID else { return nil }
            let area = Coverage.topLeftRect(screen.visibleFrame, primaryHeight: primaryHeight)
            return DisplayArea(id: id, visibleArea: area)
        }
    }

    /// Reads only keys that do not need the Screen Recording permission (never the title).
    static var windows: [WindowSnapshot] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  let alpha = window[kCGWindowAlpha as String] as? Double,
                  let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary)
            else { return nil }
            return WindowSnapshot(ownerPID: pid, layer: layer, alpha: alpha, bounds: bounds)
        }
    }

    private static var session: [String: Any] {
        CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
    }
}

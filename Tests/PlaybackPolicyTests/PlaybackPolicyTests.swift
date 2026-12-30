import AnimatedBGCore
import AppKit
import Testing
@testable import PlaybackPolicy

private let main = DisplayID(rawValue: "main")
private let other = DisplayID(rawValue: "other")

@Suite struct PauseRulesTests {
    private let allOff = AppSettings(
        pauseOnBattery: false, pauseInLowPowerMode: false, pauseWhenCovered: false)

    @Test func nothingToReport() {
        #expect(SystemState().reasons(for: main, settings: AppSettings()).isEmpty)
    }

    @Test func optionalReasonsFollowTheirOwnOption() {
        let state = SystemState(onBattery: true, lowPowerMode: true, coveredDisplays: [main])
        #expect(state.reasons(for: main, settings: allOff).isEmpty)

        var settings = allOff
        settings.pauseOnBattery = true
        #expect(state.reasons(for: main, settings: settings) == [.battery])
        settings = allOff
        settings.pauseInLowPowerMode = true
        #expect(state.reasons(for: main, settings: settings) == [.lowPowerMode])
        settings = allOff
        settings.pauseWhenCovered = true
        #expect(state.reasons(for: main, settings: settings) == [.covered])
        #expect(state.reasons(for: other, settings: settings).isEmpty)
    }

    @Test func sleepAndLockIgnoreTheOptions() {
        #expect(SystemState(screensAsleep: true).reasons(for: main, settings: allOff) == [.displayAsleep])
        #expect(SystemState(systemAsleep: true).reasons(for: main, settings: allOff) == [.displayAsleep])
        #expect(SystemState(screenLocked: true).reasons(for: main, settings: allOff) == [.sessionLocked])
        #expect(SystemState(sessionInactive: true).reasons(for: main, settings: allOff) == [.sessionLocked])
    }

    @Test func userPauseIsNeverReported() {
        let settings = AppSettings(isPausedByUser: true)
        #expect(SystemState().reasons(for: main, settings: settings).isEmpty)
    }

    @Test func coverageIsWatchedOnlyWhenUseful() {
        #expect(SystemState().needsCoverage(AppSettings()))
        #expect(!SystemState().needsCoverage(allOff))
        #expect(!SystemState(screensAsleep: true).needsCoverage(AppSettings()))
        #expect(!SystemState(screenLocked: true).needsCoverage(AppSettings()))
    }

    @Test func onlyRealChangesAreAnnounced() {
        var announced = AnnouncedReasons()
        func update(_ displays: [DisplayID], _ state: SystemState) -> [DisplayID] {
            announced.update(displays: displays, state: state, settings: AppSettings())
        }
        #expect(update([main, other], SystemState()).isEmpty)
        #expect(update([main, other], SystemState(coveredDisplays: [other])) == [other])
        #expect(update([main, other], SystemState(coveredDisplays: [other])).isEmpty)
        // `other` is unplugged, then comes back uncovered.
        #expect(update([main], SystemState()).isEmpty)
        #expect(update([main, other], SystemState()) == [other])
        #expect(announced[other].isEmpty)
    }
}

@Suite struct CoverageTests {
    private let ownPID: Int32 = 1
    private let area = CGRect(x: 0, y: 25, width: 1440, height: 805)

    private func window(
        _ bounds: CGRect, pid: Int32 = 2, layer: Int = 0, alpha: Double = 1
    ) -> WindowSnapshot {
        WindowSnapshot(ownerPID: pid, layer: layer, alpha: alpha, bounds: bounds)
    }

    private func isCovered(by windows: WindowSnapshot...) -> Bool {
        !Coverage.coveredDisplays(
            [DisplayArea(id: main, visibleArea: area)], windows: windows, ownPID: ownPID).isEmpty
    }

    @Test func maximisedOrFullScreenWindowCovers() {
        #expect(isCovered(by: window(area)))
        #expect(isCovered(by: window(CGRect(x: 0, y: 0, width: 1440, height: 900))))
    }

    @Test func smallerOrMovedWindowDoesNotCover() {
        #expect(!isCovered())
        #expect(!isCovered(by: window(CGRect(x: 0, y: 25, width: 1400, height: 805))))
        #expect(!isCovered(by: window(area.offsetBy(dx: 50, dy: 0))))
    }

    @Test func toleranceAppliesToEachEdge() {
        let tolerance = Coverage.tolerance
        #expect(isCovered(by: window(area.insetBy(dx: tolerance, dy: tolerance))))
        #expect(!isCovered(by: window(area.insetBy(dx: tolerance + 1, dy: 0))))
        #expect(!isCovered(by: window(area.insetBy(dx: 0, dy: tolerance + 1))))
    }

    @Test func twoHalvesDoNotCover() {
        let halves = area.divided(atDistance: 720, from: .minXEdge)
        #expect(!isCovered(by: window(halves.slice), window(halves.remainder)))
    }

    @Test func ignoredWindows() {
        #expect(!isCovered(by: window(area, alpha: 0.9)))
        #expect(!isCovered(by: window(area, pid: ownPID)))
        #expect(!isCovered(by: window(area, layer: 20)))
        #expect(!isCovered(by: window(area, layer: -2_147_483_603)))
        // An ignored window does not hide the one that covers.
        #expect(isCovered(by: window(area, pid: ownPID), window(area)))
    }

    /// Secondary screens left of and above a 1440x900 primary, in AppKit coordinates.
    @Test func severalDisplays() {
        let left = CGRect(x: -1920, y: -100, width: 1920, height: 1080)
        let above = CGRect(x: 100, y: 900, width: 1280, height: 720)
        let leftArea = Coverage.topLeftRect(left, primaryHeight: 900)
        let aboveArea = Coverage.topLeftRect(above, primaryHeight: 900)
        #expect(leftArea == CGRect(x: -1920, y: -80, width: 1920, height: 1080))
        #expect(aboveArea == CGRect(x: 100, y: -720, width: 1280, height: 720))

        let leftID = DisplayID(rawValue: "left"), aboveID = DisplayID(rawValue: "above")
        let displays = [
            DisplayArea(id: main, visibleArea: area),
            DisplayArea(id: leftID, visibleArea: leftArea),
            DisplayArea(id: aboveID, visibleArea: aboveArea),
        ]
        func covered(_ windows: WindowSnapshot...) -> Set<DisplayID> {
            Coverage.coveredDisplays(displays, windows: windows, ownPID: ownPID)
        }
        #expect(covered(window(leftArea)) == [leftID])
        #expect(covered(window(aboveArea)) == [aboveID])
        #expect(covered(window(area), window(aboveArea)) == [main, aboveID])
    }

    @Test func menuBarAndDockAreConverted() {
        // 1440x900 screen, 25 pt menu bar, 70 pt Dock.
        let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)
        #expect(Coverage.topLeftRect(visible, primaryHeight: 900) == area)
    }
}

/// Reads the real system, so nothing here may depend on its state.
@MainActor
@Suite(.serialized) struct SystemPlaybackMonitorTests {
    @Test func startAndStopAreIdempotent() {
        let monitor = SystemPlaybackMonitor()
        monitor.stop()
        monitor.update(settings: AppSettings(isPausedByUser: true))
        #expect(!monitor.isRunning && monitor.coverageTimer == nil)

        for _ in 0..<2 {
            monitor.start()
            let count = monitor.observers.count
            monitor.start()
            #expect(monitor.isRunning && count > 0 && monitor.observers.count == count)
            for display in SystemReadings.displayIDs {
                #expect(!monitor.reasons(for: display).contains(.user))
            }
            monitor.stop()
            monitor.stop()
            #expect(!monitor.isRunning && monitor.observers.isEmpty && monitor.coverageTimer == nil)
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
    @Test func sleepNotificationsStopTheTimerAndAreAnnounced() {
        let monitor = SystemPlaybackMonitor()
        let center = NSWorkspace.shared.notificationCenter
        monitor.start()
        defer { monitor.stop() }
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        var announced: [DisplayID: Set<PauseReason>] = [:]
        monitor.onChange = { announced[$0] = $1 }
        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        #expect(monitor.state.screensAsleep && monitor.coverageTimer == nil)
        #expect(Set(announced.keys) == Set(SystemReadings.displayIDs))
        #expect(announced.values.allSatisfy { $0.contains(.displayAsleep) })

        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        #expect(!monitor.state.screensAsleep)
        #expect(announced.values.allSatisfy { !$0.contains(.displayAsleep) })
        #expect((monitor.coverageTimer != nil) == !monitor.state.isLocked)
    }

    @Test func timerFollowsTheOption() {
        let monitor = SystemPlaybackMonitor()
        monitor.start()
        defer { monitor.stop() }
        monitor.update(settings: AppSettings(pauseWhenCovered: false))
        #expect(monitor.coverageTimer == nil)
        monitor.update(settings: AppSettings())
        #expect((monitor.coverageTimer != nil) == monitor.state.needsCoverage(AppSettings()))
    }
}

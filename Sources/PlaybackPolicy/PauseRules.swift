import AnimatedBGCore

/// What the system currently looks like, independently of the user's options.
struct SystemState: Equatable {
    var onBattery = false
    var lowPowerMode = false
    var screensAsleep = false
    var systemAsleep = false
    var screenLocked = false
    /// Another user's session is on screen (fast user switching).
    var sessionInactive = false
    var coveredDisplays: Set<DisplayID> = []

    var isAsleep: Bool { screensAsleep || systemAsleep }
    var isLocked: Bool { screenLocked || sessionInactive }

    /// Nobody can see the windows while asleep or locked, so there is nothing to watch.
    func needsCoverage(_ settings: AppSettings) -> Bool {
        settings.pauseWhenCovered && !isAsleep && !isLocked
    }

    func reasons(for display: DisplayID, settings: AppSettings) -> Set<PauseReason> {
        var reasons: Set<PauseReason> = []
        if onBattery && settings.pauseOnBattery { reasons.insert(.battery) }
        if lowPowerMode && settings.pauseInLowPowerMode { reasons.insert(.lowPowerMode) }
        if isAsleep { reasons.insert(.displayAsleep) }
        if isLocked { reasons.insert(.sessionLocked) }
        if settings.pauseWhenCovered && coveredDisplays.contains(display) { reasons.insert(.covered) }
        return reasons
    }
}

/// The reasons last announced for each display. A disconnected display keeps its entry, so that
/// a change that happened in the meantime is announced when it comes back.
struct AnnouncedReasons {
    private var byDisplay: [DisplayID: Set<PauseReason>] = [:]

    subscript(display: DisplayID) -> Set<PauseReason> { byDisplay[display] ?? [] }

    /// Returns the displays whose reasons changed.
    mutating func update(
        displays: [DisplayID], state: SystemState, settings: AppSettings
    ) -> [DisplayID] {
        displays.filter { display in
            let reasons = state.reasons(for: display, settings: settings)
            guard reasons != self[display] else { return false }
            byDisplay[display] = reasons
            return true
        }
    }
}

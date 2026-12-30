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

    func reasons(settings: AppSettings) -> Set<PauseReason> {
        var reasons: Set<PauseReason> = []
        if onBattery && settings.pauseOnBattery { reasons.insert(.battery) }
        if lowPowerMode && settings.pauseInLowPowerMode { reasons.insert(.lowPowerMode) }
        if screensAsleep || systemAsleep { reasons.insert(.displayAsleep) }
        if screenLocked || sessionInactive { reasons.insert(.sessionLocked) }
        return reasons
    }
}

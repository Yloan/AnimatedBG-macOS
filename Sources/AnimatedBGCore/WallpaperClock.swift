import Foundation

/// Every loop follows the time of day: a loop of 10 s is always at its start when the number of
/// seconds since 1970 is a multiple of 10. Programs that show the same wallpaper (the desktop,
/// Safari) are therefore in step without talking to each other.
public enum WallpaperClock {
    public static var now: Double { Date().timeIntervalSince1970 }

    /// Position in the loop, from 0 up to but not including `duration`.
    public static func position(duration: Double, at time: Double = now) -> Double {
        guard duration > 0, duration.isFinite else { return 0 }
        let position = time.truncatingRemainder(dividingBy: duration)
        return position < 0 ? position + duration : position
    }

    /// Shortest way from one position to another, which may cross the end of the loop.
    /// Positive when `position` is late.
    public static func offset(from position: Double, to target: Double, duration: Double) -> Double {
        guard duration > 0, duration.isFinite else { return 0 }
        return (target - position).remainder(dividingBy: duration)
    }
}

import Testing
@testable import AnimatedBGCore

@Suite struct WallpaperClockTests {
    @Test func positionWrapsAround() {
        #expect(WallpaperClock.position(duration: 10, at: 1234) == 4)
        #expect(WallpaperClock.position(duration: 10, at: -1) == 9)
        #expect(WallpaperClock.position(duration: 0, at: 5) == 0)
        #expect(WallpaperClock.position(duration: .nan, at: 5) == 0)
    }

    @Test func offsetTakesTheShortestWay() {
        #expect(WallpaperClock.offset(from: 2, to: 3, duration: 10) == 1)
        #expect(WallpaperClock.offset(from: 9.5, to: 0.5, duration: 10) == 1)
        #expect(WallpaperClock.offset(from: 0.5, to: 9.5, duration: 10) == -1)
    }
}

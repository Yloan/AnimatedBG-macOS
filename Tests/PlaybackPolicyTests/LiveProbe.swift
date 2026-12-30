import Foundation
import Testing
@testable import PlaybackPolicy
@MainActor @Test func liveProbe() {
    print("LIVE", SystemReadings.state)
    print("LIVE areas", SystemReadings.displayAreas)
    let w = SystemReadings.windows
    print("LIVE windows", w.count, w.filter { $0.layer == 0 })
    print("LIVE covered", SystemReadings.coveredDisplays)
    let t = ContinuousClock().measure { for _ in 0..<50 { _ = SystemReadings.coveredDisplays } }
    print("LIVE 50 reads", t)
}

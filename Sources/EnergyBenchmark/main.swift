import AnimatedBGCore
import AppKit
import WallpaperEngine

// Compares the power drawn by the Mac while each wallpaper plays and while it is frozen on the
// same image. The wallpapers cover every screen; any key or mouse movement ends the run.
//
// Usage: EnergyBenchmark <seconds per measure> <rounds> <file>...
// Prints one line per measure: file, "frozen" or "playing", average watts.

let arguments = CommandLine.arguments
guard arguments.count > 3, let seconds = Double(arguments[1]), let rounds = Int(arguments[2]) else {
    print("Usage: EnergyBenchmark <seconds per measure> <rounds> <file>...")
    exit(EXIT_FAILURE)
}
guard let power = SystemPower() else {
    print("This Mac does not report its power.")
    exit(EXIT_FAILURE)
}
let files = arguments[3...].map { URL(fileURLWithPath: $0) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let activity = ProcessInfo.processInfo.beginActivity(
    options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Energy benchmark")
let engine = DesktopWallpaperEngine()

func secondsSinceInput() -> Double {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}

/// Leaves two seconds to settle, then averages.
@MainActor func measure() async throws -> Double {
    var values: [Double] = []
    let start = ContinuousClock.now
    while ContinuousClock.now - start < .seconds(seconds + 2) {
        try await Task.sleep(for: .milliseconds(200))
        if secondsSinceInput() < 1 {
            print("stopped by the user")
            exit(2)
        }
        if ContinuousClock.now - start > .seconds(2), let value = power.read() { values.append(value) }
    }
    return values.reduce(0, +) / Double(max(values.count, 1))
}

Task { @MainActor in
    for _ in 0..<rounds {
        for file in files {
            let content = WallpaperContent(
                wallpaperID: UUID(), url: file, kind: file.pathExtension.lowercased() == "gif" ? .gif : .video)
            for display in engine.displays {
                engine.setPaused(false, for: display.id)
                engine.setContent(content, for: display.id)
            }
            app.windows.forEach { $0.level = .screenSaver }
            try await Task.sleep(for: .seconds(1))
            for state in ["frozen", "playing"] {
                engine.displays.forEach { engine.setPaused(state == "frozen", for: $0.id) }
                print(file.lastPathComponent, state, String(format: "%.3f", try await measure()))
                fflush(stdout)
            }
        }
    }
    engine.tearDown()
    exit(EXIT_SUCCESS)
}
app.run()

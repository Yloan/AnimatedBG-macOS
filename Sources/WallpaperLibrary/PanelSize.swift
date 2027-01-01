import CoreGraphics

/// Real pixels of the Mac's own screen, whatever the chosen display scaling.
enum PanelSize {
    /// Longest side of the built-in screen, or of the largest one on a desktop Mac.
    static var longestSide: Int {
        var screens = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(screens.count), &screens, &count)
        let online = screens.prefix(Int(count))
        let side = online.first { CGDisplayIsBuiltin($0) != 0 }.flatMap(nativeSide)
            ?? online.compactMap(nativeSide).max()
        return side ?? 2560
    }

    private static func nativeSide(_ screen: CGDirectDisplayID) -> Int? {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(screen, options) as? [CGDisplayMode] ?? []
        return modes.filter { $0.ioFlags & UInt32(kDisplayModeNativeFlag) != 0 }
            .map { max($0.pixelWidth, $0.pixelHeight) }.max()
    }
}

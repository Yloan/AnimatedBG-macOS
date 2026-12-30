import AppKit

extension NSScreen {
    public var displayNumber: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// The only place where a `DisplayID` is derived from hardware; every module must use it.
    public var stableDisplayID: DisplayID? {
        guard let number = displayNumber else { return nil }
        if let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue(),
           let string = CFUUIDCreateString(nil, uuid) as String? {
            return DisplayID(rawValue: string)
        }
        return DisplayID(rawValue: "display-\(number)")
    }
}

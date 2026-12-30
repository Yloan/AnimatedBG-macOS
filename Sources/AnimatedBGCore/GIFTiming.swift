import Foundation
import ImageIO

public enum GIFTiming {
    /// Like browsers, treats delays under 0.02 s as unspecified and uses 0.1 s.
    public static func delay(gifProperties: [CFString: Any]?) -> TimeInterval {
        let delay = gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
            ?? gifProperties?[kCGImagePropertyGIFDelayTime] as? Double
            ?? 0
        // GIF delays are whole hundredths; the margin absorbs floating-point error.
        return delay < 0.0199 ? 0.1 : delay
    }
}

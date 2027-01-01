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

    /// Time at which each frame ends; the last one is the length of the loop.
    public static func frameEnds(of source: CGImageSource) -> [TimeInterval] {
        var end = 0.0
        return (0..<CGImageSourceGetCount(source)).map { index in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            end += delay(gifProperties: properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            return end
        }
    }
}

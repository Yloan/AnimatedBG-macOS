import AnimatedBGCore
import Foundation
import UniformTypeIdentifiers

/// Accepted container, recognised from the first bytes of the file.
enum MediaFormat: String {
    case mp4, m4v, mov, gif

    var kind: WallpaperKind { self == .gif ? .gif : .video }

    static func detect(at url: URL) throws -> MediaFormat {
        let name = url.lastPathComponent
        // Anything but a regular file is refused before opening it: reading a pipe would block.
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
              let handle = try? FileHandle(forReadingFrom: url)
        else { throw LibraryError.unreadableFile(name) }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 12) else { throw LibraryError.unreadableFile(name) }

        if let format = MediaFormat(header: header) { return format }
        // Unknown content under an accepted extension is a damaged file, except for formats
        // that are recognisably something else.
        let type = UTType(filenameExtension: url.pathExtension)
        let accepted: [UTType] = [.mpeg4Movie, .appleProtectedMPEG4Video, .quickTimeMovie, .gif]
        let hasAcceptedExtension = type.map(accepted.contains) == true || url.pathExtension.lowercased() == "m4v"
        throw hasAcceptedExtension && !isForeign(header)
            ? LibraryError.unreadableFile(name) : LibraryError.unsupportedFormat(name)
    }

    private init?(header: Data) {
        if header.starts(with: Data("GIF87a".utf8)) || header.starts(with: Data("GIF89a".utf8)) {
            self = .gif
            return
        }
        guard header.count >= 12 else { return nil }
        let brand = String(decoding: header[8..<12], as: UTF8.self)
        switch String(decoding: header[4..<8], as: UTF8.self) {
        case "ftyp" where Self.isStillOrAudio(brand): return nil
        case "ftyp" where brand == "qt  ": self = .mov
        case "ftyp" where brand.hasPrefix("M4V"): self = .m4v
        case "ftyp": self = .mp4
        // Old QuickTime files have no `ftyp` box.
        case "moov", "mdat", "wide", "free", "skip", "pnot": self = .mov
        default: return nil
        }
    }

    /// HEIF/AVIF pictures and M4A/M4B audio share the MP4 container.
    private static func isStillOrAudio(_ brand: String) -> Bool {
        ["heic", "heix", "heim", "heis", "hevc", "hevx", "mif1", "msf1", "avif", "avis"].contains(brand)
            || brand.hasPrefix("M4A") || brand.hasPrefix("M4B")
    }

    private static func isForeign(_ header: Data) -> Bool {
        let signatures: [[UInt8]] = [
            [0x1A, 0x45, 0xDF, 0xA3], // Matroska, WebM
            [0x89, 0x50, 0x4E, 0x47], // PNG
            [0xFF, 0xD8, 0xFF], // JPEG
            Array("RIFF".utf8), // AVI, WebP
        ]
        return signatures.contains { header.starts(with: $0) }
            || (header.count >= 8 && header[4..<8] == Data("ftyp".utf8))
    }
}

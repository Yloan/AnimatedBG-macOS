import Foundation
import UniformTypeIdentifiers

/// Sorts dropped or chosen files into those the library can import and the others.
struct ImportFiles: Equatable {
    static let extensions: Set<String> = ["mp4", "mov", "m4v", "gif"]
    static let contentTypes = extensions.sorted().compactMap { UTType(filenameExtension: $0) }

    var accepted: [URL] = []
    var rejected: [URL] = []

    init(_ urls: [URL]) {
        for url in urls {
            if url.isFileURL, Self.extensions.contains(url.pathExtension.lowercased()) {
                accepted.append(url)
            } else {
                rejected.append(url)
            }
        }
    }

    var rejectionMessage: String? {
        guard !rejected.isEmpty else { return nil }
        let names = rejected.map(\.lastPathComponent).joined(separator: ", ")
        return "Format non pris en charge : \(names).\nFormats acceptés : MP4, MOV, M4V et GIF."
    }
}

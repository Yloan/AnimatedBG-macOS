import AnimatedBGCore
import Foundation

/// Location and JSON files shared by the library and the settings store.
enum Storage {
    static func prepareRoot(_ rootURL: URL?) throws -> URL {
        try wrappingErrors {
            let root = try rootURL ?? FileManager.default
                .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appending(component: "AnimatedBG", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            return root
        }
    }

    /// Returns nil when the file is absent, or unusable: it is then kept under a `.corrupt` name.
    /// Throws if it cannot be read or moved aside, since the next save would overwrite it.
    static func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try wrappingErrors { try Data(contentsOf: url) }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            try wrappingErrors { try FileManager.default.moveItem(at: url, to: freeBackupURL(for: url)) }
            return nil
        }
    }

    static func save(_ value: some Encodable, to url: URL) throws {
        try wrappingErrors {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(value).write(to: url, options: .atomic)
        }
    }

    static func wrappingErrors<T>(_ work: () throws -> T) throws -> T {
        do { return try work() } catch { throw LibraryError.storage(error.localizedDescription) }
    }

    /// `library.json.corrupt`, then `library.json.2.corrupt`... so that no backup is overwritten.
    private static func freeBackupURL(for url: URL) -> URL {
        var backup = url.appendingPathExtension("corrupt")
        var number = 2
        while FileManager.default.fileExists(atPath: backup.path) {
            backup = url.appendingPathExtension("\(number).corrupt")
            number += 1
        }
        return backup
    }
}

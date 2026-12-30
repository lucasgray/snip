import Foundation

public struct Inbox {
    public struct Message: Codable, Equatable {
        public var image: String
        public var note: String
    }

    public struct Receipt {
        let waiting: URL

        public var isPickedUp: Bool {
            !FileManager.default.fileExists(atPath: waiting.path)
        }

        public func withdraw() -> Bool {
            (try? FileManager.default.removeItem(at: waiting)) != nil
        }
    }

    let root: URL

    public init(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/snip")
    ) {
        self.root = root
    }

    public func saveShot(_ png: Data, now: Date = Date()) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss-SSS"

        let file = try folder("shots").appending(path: "snip-\(formatter.string(from: now)).png")
        try png.write(to: file, options: .atomic)

        return file
    }

    public func send(image: URL, note: String, to sessionId: String) throws -> Receipt {
        let file = try folder("inbox/\(sessionId)").appending(path: "\(UUID().uuidString).json")
        let message = Message(image: image.path, note: note)
        try JSONEncoder().encode(message).write(to: file, options: .atomic)

        return Receipt(waiting: file)
    }

    public func removeShots(olderThan cutoff: Date) {
        let shots = (try? FileManager.default.contentsOfDirectory(
            at: root.appending(path: "shots"),
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []

        for shot in shots where shot.lastPathComponent.hasPrefix("snip-") {
            let modified = try? shot.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate

            if let modified, modified < cutoff {
                try? FileManager.default.removeItem(at: shot)
            }
        }
    }

    public static func prompt(image: String, note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let screenshot = "Screenshot: \(image)"

        return trimmed.isEmpty ? screenshot : "\(trimmed)\n\n\(screenshot)"
    }

    private func folder(_ path: String) throws -> URL {
        let folder = root.appending(path: path)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        return folder
    }
}

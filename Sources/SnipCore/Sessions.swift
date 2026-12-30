import Foundation

public struct Target: Equatable {
    public var sessionId: String
    public var title: String
    public var folder: String
    public var branch: String?

    public var isRunning: Bool
    public var isBusy: Bool
    public var lastActivity: Date

    public init(
        sessionId: String,
        title: String,
        folder: String,
        branch: String?,
        isRunning: Bool,
        isBusy: Bool,
        lastActivity: Date
    ) {
        self.sessionId = sessionId
        self.title = title
        self.folder = folder
        self.branch = branch
        self.isRunning = isRunning
        self.isBusy = isBusy
        self.lastActivity = lastActivity
    }

    public var worktree: String {
        (folder as NSString).lastPathComponent
    }

    public func matches(_ query: String) -> Bool {
        let haystack = [title, worktree, branch ?? ""].joined(separator: " ").lowercased()

        return query.lowercased().split(separator: " ").allSatisfy { haystack.contains($0) }
    }
}

public struct SessionStore {
    struct RunningRecord: Decodable {
        var pid: Int32
        var sessionId: String
        var cwd: String
        var name: String?
        var status: String?
        var kind: String?
        var updatedAt: Double?
    }

    struct DesktopRecord: Decodable {
        var cliSessionId: String?
        var title: String?
        var cwd: String?
        var worktreePath: String?
        var branch: String?
        var isArchived: Bool?
        var lastActivityAt: Double?
    }

    static let recentDays: Double = 14

    let runningFolder: URL
    let desktopFolder: URL
    let isAlive: (Int32) -> Bool

    public init(
        runningFolder: URL = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: ".claude/sessions"),
        desktopFolder: URL = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Claude/claude-code-sessions"),
        isAlive: @escaping (Int32) -> Bool = { kill($0, 0) == 0 }
    ) {
        self.runningFolder = runningFolder
        self.desktopFolder = desktopFolder
        self.isAlive = isAlive
    }

    public func targets(now: Date = Date()) -> [Target] {
        let desktop = desktopRecords(since: now.addingTimeInterval(-Self.recentDays * 86_400))
        let running = runningRecords()
        let runningIds = Set(running.map(\.sessionId))

        let open = running.map { record in
            let app = desktop[record.sessionId]

            return Target(
                sessionId: record.sessionId,
                title: app?.title ?? record.name ?? (record.cwd as NSString).lastPathComponent,
                folder: record.cwd,
                branch: Self.branch(in: record.cwd) ?? app?.branch,
                isRunning: true,
                isBusy: record.status == "busy",
                lastActivity: Self.date(app?.lastActivityAt ?? record.updatedAt)
            )
        }

        let closed = desktop.compactMap { id, record -> Target? in
            guard
                !runningIds.contains(id),
                record.isArchived != true,
                let folder = record.worktreePath ?? record.cwd,
                FileManager.default.fileExists(atPath: folder)
            else { return nil }

            return Target(
                sessionId: id,
                title: record.title ?? (folder as NSString).lastPathComponent,
                folder: folder,
                branch: Self.branch(in: folder) ?? record.branch,
                isRunning: false,
                isBusy: false,
                lastActivity: Self.date(record.lastActivityAt)
            )
        }

        return (open + closed).sorted {
            $0.isRunning != $1.isRunning ? $0.isRunning : $0.lastActivity > $1.lastActivity
        }
    }

    public static func branch(in folder: String) -> String? {
        let dotGit = URL(fileURLWithPath: folder).appending(path: ".git")
        var gitFolder = dotGit

        if let link = try? String(contentsOf: dotGit, encoding: .utf8), link.hasPrefix("gitdir: ") {
            gitFolder = URL(fileURLWithPath: link.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines))
        }

        guard
            let head = try? String(contentsOf: gitFolder.appending(path: "HEAD"), encoding: .utf8),
            head.hasPrefix("ref: refs/heads/")
        else { return nil }

        return head.dropFirst(16).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func runningRecords() -> [RunningRecord] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: runningFolder,
            includingPropertiesForKeys: nil
        )) ?? []

        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { decode(RunningRecord.self, at: $0) }
            .filter { $0.kind == nil || $0.kind == "interactive" }
            .filter { isAlive($0.pid) }
    }

    private func desktopRecords(since cutoff: Date) -> [String: DesktopRecord] {
        guard
            let files = FileManager.default.enumerator(
                at: desktopFolder,
                includingPropertiesForKeys: [.contentModificationDateKey]
            )
        else { return [:] }

        var records: [String: DesktopRecord] = [:]

        for case let file as URL in files where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate

            guard
                let modified, modified >= cutoff,
                let record = decode(DesktopRecord.self, at: file),
                let id = record.cliSessionId,
                Self.date(record.lastActivityAt) >= cutoff
            else { continue }

            records[id] = record
        }

        return records
    }

    private func decode<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func date(_ milliseconds: Double?) -> Date {
        Date(timeIntervalSince1970: (milliseconds ?? 0) / 1000)
    }
}

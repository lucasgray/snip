import AppKit
import SnipCore

final class Sender {
    private static let runningTimeout: TimeInterval = 5
    private static let openingTimeout: TimeInterval = 25

    private let inbox: Inbox

    init(inbox: Inbox) {
        self.inbox = inbox
    }

    func send(png: Data, note: String, to target: Target) throws {
        let image = try inbox.saveShot(png)
        let receipt = try inbox.send(image: image, note: note, to: target.sessionId)

        if !target.isRunning {
            openInDesktop(target)
            Toast.show("Opening \(target.title)…")
        }

        waitForPickup(
            receipt,
            target: target,
            prompt: Inbox.prompt(image: image.path, note: note),
            deadline: Date().addingTimeInterval(target.isRunning ? Self.runningTimeout : Self.openingTimeout)
        )
    }

    private func waitForPickup(_ receipt: Inbox.Receipt, target: Target, prompt: String, deadline: Date) {
        if receipt.isPickedUp {
            Toast.show(target.isBusy ? "Queued for \(target.title)" : "Sent to \(target.title)")
            return
        }

        if Date() >= deadline {
            guard receipt.withdraw() else {
                Toast.show("Sent to \(target.title)")
                return
            }

            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(prompt, forType: .string)
            Toast.show("\(target.title) isn't listening. Copied: press ⌘V in the chat.")
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.waitForPickup(receipt, target: target, prompt: prompt, deadline: deadline)
        }
    }

    private func openInDesktop(_ target: Target) {
        let claude = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin/claude")
        let process = Process()
        process.executableURL = claude
        process.arguments = ["--desktop", "--resume", target.sessionId]
        process.currentDirectoryURL = URL(fileURLWithPath: target.folder)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        try? process.run()
    }
}

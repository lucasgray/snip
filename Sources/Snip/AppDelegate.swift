import AppKit
import Carbon.HIToolbox
import SnipCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let keepShotsFor: TimeInterval = 14 * 86_400
    private static let shortcuts = [
        KeyCombo(keyCode: kVK_ANSI_4, modifiers: cmdKey | shiftKey, label: "⌘⇧4"),
        KeyCombo(keyCode: kVK_ANSI_4, modifiers: optionKey | shiftKey, label: "⌥⇧4"),
        KeyCombo(keyCode: kVK_ANSI_S, modifiers: optionKey | shiftKey, label: "⌥⇧S"),
    ]

    private let inbox = Inbox()
    private let store = SessionStore()
    private lazy var sender = Sender(inbox: inbox)

    private var statusItem: NSStatusItem?
    private var hotKeys: HotKeys?
    private var editor: EditorWindowController?
    private var isCapturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        statusItem = makeStatusItem()

        let hotKeys = HotKeys(Self.shortcuts) { [weak self] in self?.capture() }
        self.hotKeys = hotKeys

        if !hotKeys.unavailable.isEmpty {
            let taken = hotKeys.unavailable.map(\.label).joined(separator: " and ")
            Toast.show("\(taken) is taken by another app.")
        }

        inbox.removeShots(olderThan: Date().addingTimeInterval(-Self.keepShotsFor))
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let shot = urls.first.flatMap(Shot.init(file:)) else { return }

        edit(shot)
    }

    @objc private func capture() {
        guard !isCapturing else { return }

        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            Toast.show("Allow Snip under Screen Recording in System Settings, then reopen it.")
            return
        }

        isCapturing = true
        editor?.close()

        Capture.selectRegion { [weak self] shot in
            self?.isCapturing = false

            if let shot { self?.edit(shot) }
        }
    }

    private func edit(_ shot: Shot) {
        let editor = EditorWindowController(shot: shot, sender: sender)
        self.editor = editor
        editor.present()

        DispatchQueue.global(qos: .userInitiated).async { [store] in
            let targets = store.targets()
            DispatchQueue.main.async { editor.show(targets: targets) }
        }
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "scissors", accessibilityDescription: "Snip")
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = "Take a snip (⌘⇧4). Right-click for more."

        return item
    }

    @objc private func statusItemClicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { return capture() }

        let menu = NSMenu()
        let snip = NSMenuItem(title: "Take a Snip", action: #selector(capture), keyEquivalent: "4")
        snip.keyEquivalentModifierMask = [.command, .shift]
        snip.target = self
        menu.addItem(snip)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Snip", action: #selector(NSApplication.terminate), keyEquivalent: "q")

        guard let button = statusItem?.button else { return }

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    private func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")

        let editItem = NSMenuItem()
        editItem.submenu = edit

        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(editItem)

        return main
    }
}

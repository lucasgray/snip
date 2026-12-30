import AppKit
import SnipCore

final class EditorWindow: NSWindow {
    var onKey: (NSEvent) -> Bool = { _ in false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onKey(event) || super.performKeyEquivalent(with: event)
    }
}

final class NoteView: NSTextView {
    override func changeColor(_ sender: Any?) {}
}

final class EditorWindowController: NSObject, NSWindowDelegate, NSTextViewDelegate, NSSearchFieldDelegate {
    private static let sidebarWidth: CGFloat = 300
    private static let toolbarHeight: CGFloat = 48
    private static let padding: CGFloat = 16
    private static let hairline = CGColor(gray: 0, alpha: 0.14)

    private let sender: Sender
    private let canvas: CanvasView
    private let window: EditorWindow

    private let targets = TargetList()
    private let search = NSSearchField()
    private let note = NoteView()
    private let sendButton = NSButton(title: "Send  ↩", target: nil, action: nil)

    private var toolButtons: [NSButton] = []
    private var shownTool: Tool?
    private var isClosing = false
    private let paletteBar = PaletteBar(palette: Palette())

    init(shot: Shot, sender: Sender) {
        self.sender = sender
        canvas = CanvasView(shot: shot)
        window = EditorWindow(
            contentRect: Self.frame(for: shot),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()

        window.title = "Snip"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .white
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.delegate = self
        window.contentMinSize = NSSize(width: 760, height: 440)
        window.contentView = makeContent()
        window.onKey = { [weak self] in self?.handle($0) ?? false }

        canvas.onChange = { [weak self] in self?.refreshToolbar() }
        canvas.onSubmit = { [weak self] in self?.focusNote() }
        canvas.onCancel = { [weak self] in self?.close() }
        targets.onChange = { [weak self] in self?.refreshSendButton() }

        canvas.onInkKey = { [weak self] in self?.paletteBar.select(at: $0) }
        paletteBar.onSelect = { [weak self] in self?.canvas.select(ink: $0) }
        paletteBar.onEdit = { [weak self] in self?.window.makeFirstResponder(self?.canvas) }
        paletteBar.select(at: 0)

        refreshToolbar()
        refreshSendButton()
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        Motion.show(window, slidingFrom: -Motion.slide) { window.makeKeyAndOrderFront(nil) }
        window.makeFirstResponder(canvas)
    }

    func close() {
        guard !isClosing else { return }

        isClosing = true
        window.ignoresMouseEvents = true
        paletteBar.closePicker()
        Motion.hide(window)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()

        return false
    }

    func show(targets: [Target]) {
        self.targets.show(targets)
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline):
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true { return false }
            send()
            return true
        case #selector(NSResponder.insertTab):
            window.makeFirstResponder(search)
            return true
        case #selector(NSResponder.insertBacktab), #selector(NSResponder.cancelOperation):
            window.makeFirstResponder(canvas)
            return true
        default:
            return false
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp):
            targets.move(by: -1)
            return true
        case #selector(NSResponder.moveDown):
            targets.move(by: 1)
            return true
        case #selector(NSResponder.insertNewline), #selector(NSResponder.insertTab), #selector(NSResponder.insertBacktab):
            focusNote()
            return true
        case #selector(NSResponder.cancelOperation):
            if search.stringValue.isEmpty {
                window.makeFirstResponder(canvas)
            } else {
                search.stringValue = ""
                targets.query = ""
            }
            return true
        default:
            return false
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        targets.query = search.stringValue
    }

    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])

        if modifiers == .control, event.keyCode == 8 {
            canvas.copy(nil)
            return true
        }

        guard modifiers == .command else { return false }

        switch event.keyCode {
        case 36, 76: send()
        case 125: targets.move(by: 1)
        case 126: targets.move(by: -1)
        case 40: window.makeFirstResponder(search)
        case 13: close()
        default: return false
        }

        return true
    }

    @objc private func send() {
        guard !isClosing else { return }
        guard let target = targets.selected, let png = canvas.png() else { return NSSound.beep() }

        do {
            try sender.send(png: png, note: note.string, to: target)
            targets.rememberSelection()
            close()
        } catch {
            Toast.show("Could not save the snip: \(error.localizedDescription)")
        }
    }

    @objc private func toolClicked(_ button: NSButton) {
        canvas.select(tool: Tool.allCases[button.tag])
        window.makeFirstResponder(canvas)
    }

    private func focusNote() {
        window.makeFirstResponder(note)
    }

    private func refreshToolbar() {
        guard shownTool != canvas.tool else { return }

        for button in toolButtons {
            let tool = Tool.allCases[button.tag]
            let isSelected = tool == canvas.tool
            if isSelected || tool == shownTool { Motion.crossfade(button) }

            button.contentTintColor = isSelected ? .white : .labelColor
            button.layer?.backgroundColor = isSelected ? NSColor.controlAccentColor.cgColor : nil
        }

        shownTool = canvas.tool
    }

    private func refreshSendButton() {
        let canSend = targets.selected != nil
        guard sendButton.isEnabled != canSend else { return }

        Motion.crossfade(sendButton)
        sendButton.isEnabled = canSend
    }

    private static func frame(for shot: Shot) -> NSRect {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = shot.size.width + sidebarWidth + padding * 2
        let height = shot.size.height + toolbarHeight + padding

        return NSRect(
            x: 0,
            y: 0,
            width: min(max(width, 820), screen.width * 0.92),
            height: min(max(height, 500), screen.height * 0.92)
        )
    }

    private func makeContent() -> NSView {
        let content = NSView()
        content.wantsLayer = true
        content.layer?.backgroundColor = .white

        let toolbar = makeToolbar()
        let sidebar = makeSidebar()

        for view in [canvas, toolbar, sidebar] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }

        NSLayoutConstraint.activate([
            toolbar.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            toolbar.topAnchor.constraint(equalTo: content.topAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: Self.toolbarHeight),

            canvas.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.padding),
            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.padding),
            canvas.trailingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: -Self.padding),

            sidebar.topAnchor.constraint(equalTo: content.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            sidebar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.sidebarWidth),
        ])

        return content
    }

    private func makeToolbar() -> NSView {
        toolButtons = Tool.allCases.enumerated().map { index, tool in
            let image = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: tool.label) ?? NSImage()
            let button = NSButton(image: image, target: self, action: #selector(toolClicked))
            button.tag = index
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 7
            button.toolTip = "\(tool.label) (\(tool.key.uppercased()))"
            button.widthAnchor.constraint(equalToConstant: 34).isActive = true
            button.heightAnchor.constraint(equalToConstant: 28).isActive = true

            return button
        }

        let toolbar = NSStackView(views: toolButtons + [paletteBar])
        toolbar.spacing = 6
        toolButtons.last.map { toolbar.setCustomSpacing(20, after: $0) }

        return toolbar
    }

    private func makeSidebar() -> NSView {
        search.placeholderString = "Send to…  ⌘K"
        search.delegate = self
        search.font = Typeface.rounded(13)

        note.delegate = self
        note.font = Typeface.rounded(14)
        note.isRichText = false
        note.allowsUndo = true
        note.textContainerInset = NSSize(width: 6, height: 8)
        note.isVerticallyResizable = true
        note.autoresizingMask = [.width]
        note.setAccessibilityLabel("Note")

        let noteScroll = NSScrollView()
        noteScroll.documentView = note
        noteScroll.hasVerticalScroller = true
        noteScroll.autohidesScrollers = true
        noteScroll.scrollerStyle = .overlay
        noteScroll.translatesAutoresizingMaskIntoConstraints = false

        let noteBox = NSView()
        noteBox.wantsLayer = true
        noteBox.layer?.cornerRadius = 8
        noteBox.layer?.borderWidth = 1
        noteBox.layer?.borderColor = CGColor(gray: 0, alpha: 0.28)
        noteBox.addSubview(noteScroll)

        sendButton.target = self
        sendButton.action = #selector(send)
        sendButton.bezelStyle = .rounded
        sendButton.font = Typeface.rounded(14, .bold)
        sendButton.controlSize = .large
        sendButton.bezelColor = .controlAccentColor

        let hint = NSTextField(labelWithString: "Note for Claude")
        hint.font = Typeface.rounded(11, .semibold)
        hint.textColor = .secondaryLabelColor

        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = Self.hairline

        let sidebar = NSView()

        for view in [divider, search, targets, hint, noteBox, sendButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            sidebar.addSubview(view)
        }

        for view in [search, hint, noteBox, sendButton] {
            view.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12).isActive = true
            view.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -12).isActive = true
        }

        NSLayoutConstraint.activate([
            divider.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            divider.topAnchor.constraint(equalTo: sidebar.topAnchor),
            divider.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            search.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 12),
            targets.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 6),
            targets.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            targets.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            targets.bottomAnchor.constraint(equalTo: hint.topAnchor, constant: -10),
            hint.bottomAnchor.constraint(equalTo: noteBox.topAnchor, constant: -4),
            noteBox.heightAnchor.constraint(equalToConstant: 96),
            noteBox.bottomAnchor.constraint(equalTo: sendButton.topAnchor, constant: -10),

            noteScroll.leadingAnchor.constraint(equalTo: noteBox.leadingAnchor, constant: 2),
            noteScroll.trailingAnchor.constraint(equalTo: noteBox.trailingAnchor, constant: -2),
            noteScroll.topAnchor.constraint(equalTo: noteBox.topAnchor, constant: 2),
            noteScroll.bottomAnchor.constraint(equalTo: noteBox.bottomAnchor, constant: -2),

            sendButton.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -14),
        ])

        return sidebar
    }
}

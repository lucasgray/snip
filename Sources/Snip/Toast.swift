import AppKit
import SnipCore

enum Toast {
    private static var panel: NSPanel?
    private static var hide: DispatchWorkItem?

    static func show(_ message: String) {
        hide?.cancel()
        if let panel, panel.isVisible { Motion.hide(panel) }

        let label = NSTextField(labelWithString: message)
        label.font = Typeface.rounded(13, .semibold)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        let background = NSView()
        background.wantsLayer = true
        background.layer?.backgroundColor = .white
        background.layer?.borderWidth = 1
        background.layer?.borderColor = CGColor(gray: 0, alpha: 0.14)
        background.layer?.cornerRadius = 12
        background.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: background.centerYAnchor),
        ])

        let size = NSSize(width: min(560, label.intrinsicContentSize.width + 34), height: 42)
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let frame = NSRect(x: screen.midX - size.width / 2, y: screen.maxY - 60, width: size.width, height: size.height)

        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.appearance = NSAppearance(named: .aqua)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = background
        Motion.show(panel, slidingFrom: Motion.slide) { panel.orderFrontRegardless() }
        self.panel = panel

        let work = DispatchWorkItem { Motion.hide(panel) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }
}

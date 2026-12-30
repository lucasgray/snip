import AppKit
import SnipCore

final class PaletteBar: NSStackView {
    private static let swatchSize: CGFloat = 26

    private(set) var palette: Palette
    private var selected: Int? = 0
    private var editing: Int?
    private var isRemoving = false
    private var swatches: [Swatch] = []

    var onSelect: (Ink) -> Void = { _ in }
    var onEdit: () -> Void = {}

    init(palette: Palette) {
        self.palette = palette
        super.init(frame: .zero)
        spacing = 2
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func select(at index: Int) {
        guard palette.inks.indices.contains(index) else { return }

        selected = index
        refresh()
        onSelect(palette.inks[index])
    }

    func closePicker() {
        guard editing != nil else { return }

        editing = nil
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
        Motion.hide(NSColorPanel.shared) { self.editing != nil }
    }

    @objc func pickerChanged(_ panel: NSColorPanel) {
        guard let editing, let ink = Ink(panel.color) else { return }

        palette.change(at: editing, to: ink)
        select(at: editing)
    }

    @objc func addInk() {
        guard !isRemoving, let index = palette.add() else { return }

        rebuild()
        let added = swatches[index]
        added.isHidden = true
        window?.layoutIfNeeded()

        Motion.run {
            added.isHidden = false
            window?.layoutIfNeeded()
        }

        edit(at: index)
    }

    @objc private func swatchClicked(_ swatch: Swatch) {
        if NSApp.currentEvent?.clickCount == 2 { return edit(at: swatch.tag) }

        if editing != nil, editing != swatch.tag { return edit(at: swatch.tag) }

        select(at: swatch.tag)
    }

    @objc private func changeInk(_ item: NSMenuItem) {
        edit(at: item.tag)
    }

    @objc private func makeDefault(_ item: NSMenuItem) {
        guard !isRemoving else { return }

        closePicker()
        Motion.crossfade(self)
        palette.makeDefault(at: item.tag)
        rebuild()
        select(at: 0)
    }

    @objc private func removeInk(_ item: NSMenuItem) {
        guard !isRemoving else { return }

        let index = item.tag
        isRemoving = true
        closePicker()

        Motion.run {
            swatches[index].isHidden = true
            window?.layoutIfNeeded()
        } then: {
            self.isRemoving = false
            self.palette.remove(at: index)
            self.rebuild()
            self.select(at: min(index, self.palette.inks.count - 1))
        }
    }

    @objc private func resetInks() {
        guard !isRemoving else { return }

        closePicker()
        Motion.crossfade(self)
        palette.reset()
        rebuild()
        select(at: 0)
    }

    private func edit(at index: Int) {
        guard !isRemoving else { return }

        select(at: index)
        onEdit()

        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.level = .modalPanel
        panel.isContinuous = true
        panel.color = palette.inks[index].color
        editing = index
        panel.setTarget(self)
        panel.setAction(#selector(pickerChanged))

        if panel.isVisible {
            Motion.run { panel.animator().alphaValue = 1 }
        } else {
            Motion.show(panel, slidingFrom: Motion.slide) { panel.orderFront(nil) }
        }
    }

    private func rebuild() {
        arrangedSubviews.forEach { $0.removeFromSuperview() }

        swatches = palette.inks.indices.map { index in
            let swatch = Swatch(target: self, action: #selector(swatchClicked))
            swatch.tag = index
            swatch.menu = menu(at: index)

            return swatch
        }

        let add = NSButton(
            image: NSImage(systemSymbolName: "plus", accessibilityDescription: "New color") ?? NSImage(),
            target: self,
            action: #selector(addInk)
        )
        add.isBordered = false
        add.toolTip = palette.canAdd ? "New color" : "The palette holds \(Palette.limit) colors"
        add.isEnabled = palette.canAdd

        for view in swatches + [add] {
            view.widthAnchor.constraint(equalToConstant: Self.swatchSize).isActive = true
            view.heightAnchor.constraint(equalToConstant: Self.swatchSize).isActive = true
            addArrangedSubview(view)
        }

        refresh()
    }

    private func refresh() {
        for (swatch, ink) in zip(swatches, palette.inks) {
            let title = "Color \(swatch.tag + 1), \(ink.hex)"
            swatch.ink = ink
            swatch.isPicked = swatch.tag == selected
            swatch.toolTip = "\(title). Double-click to change, right-click for more."
            swatch.setAccessibilityLabel(title)
        }
    }

    private func menu(at index: Int) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let change = NSMenuItem(title: "Change Color…", action: #selector(changeInk), keyEquivalent: "")
        let first = NSMenuItem(title: "Make Default", action: #selector(makeDefault), keyEquivalent: "")
        first.isEnabled = index != 0
        let remove = NSMenuItem(title: "Remove", action: #selector(removeInk), keyEquivalent: "")
        remove.isEnabled = palette.canRemove
        let reset = NSMenuItem(title: "Reset to Neon Colors", action: #selector(resetInks), keyEquivalent: "")

        for item in [change, first, remove, .separator(), reset] {
            item.target = self
            item.tag = index
            menu.addItem(item)
        }

        return menu
    }
}

final class Swatch: NSButton {
    var ink = Ink.pink {
        didSet { needsDisplay = true }
    }

    var isPicked = false {
        didSet {
            guard isPicked != oldValue else { return }

            Motion.crossfade(self)
            needsDisplay = true
        }
    }

    convenience init(target: AnyObject, action: Selector) {
        self.init(title: "", target: target, action: action)
        isBordered = false
    }

    override func draw(_ dirtyRect: NSRect) {
        let dot = NSBezierPath(ovalIn: bounds.insetBy(dx: 4.5, dy: 4.5))
        ink.color.setFill()
        dot.fill()
        NSColor(white: 0, alpha: 0.18).setStroke()
        dot.lineWidth = 1
        dot.stroke()

        guard isPicked else { return }

        let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
        NSColor.black.setStroke()
        ring.lineWidth = 2
        ring.stroke()
    }
}

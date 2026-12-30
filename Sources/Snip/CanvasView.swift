import AppKit
import SnipCore

final class CanvasView: NSView, NSTextFieldDelegate {
    let shot: Shot

    var onChange: () -> Void = {}
    var onSubmit: () -> Void = {}
    var onCancel: () -> Void = {}

    private(set) var tool = Tool.arrow
    private(set) var ink = Ink.pink
    private(set) var history = AnnotationHistory()

    private var draft: Annotation?
    private var textField: NSTextField?
    private var typing: Annotation?
    private var move: Move?
    private var hovered: Int?

    private struct Move {
        let index: Int
        let grip: Grip
        let origin: CGPoint
        let original: Annotation
        var current: Annotation
    }

    init(shot: Shot) {
        self.shot = shot
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var zoom: CGFloat {
        min(1, bounds.width / shot.size.width, bounds.height / shot.size.height)
    }

    private var imageRect: CGRect {
        let size = CGSize(width: shot.size.width * zoom, height: shot.size.height * zoom)

        return CGRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    func select(tool: Tool) {
        commitText()
        self.tool = tool
        window?.invalidateCursorRects(for: self)
        onChange()
    }

    func select(ink: Ink) {
        self.ink = ink
        typing?.ink = ink
        textField?.textColor = ink.textColor
        needsDisplay = true
        onChange()
    }

    func png() -> Data? {
        commitText()

        return Renderer.png(image: shot.image, scale: shot.scale, annotations: history.items)
    }

    @objc func undo(_ sender: Any?) {
        history.undo()
        needsDisplay = true
    }

    @objc func redo(_ sender: Any?) {
        history.redo()
        needsDisplay = true
    }

    @objc func copy(_ sender: Any?) {
        guard let png = png() else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        Toast.show("Copied")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.interpolationQuality = .high
        context.draw(shot.image, in: imageRect)

        context.saveGState()
        context.clip(to: imageRect)
        context.translateBy(x: imageRect.minX, y: imageRect.minY)
        context.scaleBy(x: zoom, y: zoom)
        visibleItems.forEach(Renderer.draw)
        draft.map(Renderer.draw)
        typing.map(Renderer.drawBubble)
        typing.map(drawHandles)

        for (index, item) in visibleItems.enumerated() where item.tool == .text || index == move?.index ?? hovered {
            drawHandles(item)
        }

        context.restoreGState()

        context.setStrokeColor(CGColor(gray: 0, alpha: 0.14))
        context.stroke(imageRect.insetBy(dx: 0.5, dy: 0.5), width: 1)
    }

    override func resetCursorRects() {
        addCursorRect(imageRect, cursor: tool == .text ? .iBeam : .crosshair)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        guard imageRect.contains(convert(event.locationInWindow, from: nil)) else { return hover(nil) }

        let target = grab(at: imagePoint(event))
        hover(target?.index)

        if target != nil {
            NSCursor.openHand.set()
        } else {
            (tool == .text ? NSCursor.iBeam : NSCursor.crosshair).set()
        }
    }

    override func mouseExited(with event: NSEvent) {
        hover(nil)
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        let wasTyping = textField != nil
        commitText()
        window?.makeFirstResponder(self)

        let point = imagePoint(event)

        if let grabbed = grab(at: point) {
            move = grabbed
            NSCursor.closedHand.set()
            return
        }

        if tool == .text {
            if !wasTyping { beginText(pointingAt: point) }
            return
        }

        draft = Annotation(tool: tool, ink: ink, start: point, end: point)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = imagePoint(event)
        draft?.end = point

        if let move {
            let offset = CGVector(dx: point.x - move.origin.x, dy: point.y - move.origin.y)
            self.move?.current = move.original.moved(move.grip, by: offset, in: shot.size)
        }

        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let draft { history.add(draft) }

        if let move, move.current.start != move.original.start || move.current.end != move.original.end {
            history.replace(at: move.index, with: move.current)
        }

        draft = nil
        move = nil
        needsDisplay = true
        mouseMoved(with: event)
    }

    override func keyDown(with event: NSEvent) {
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let hasModifier = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty

        if key == "\r" || key == "\u{3}" || key == "\t" { return onSubmit() }
        if key == "\u{1b}" { return onCancel() }
        if key == "\u{7f}" { return undo(nil) }

        guard !hasModifier else { return super.keyDown(with: event) }

        if let tool = Tool.allCases.first(where: { $0.key == key }) { return select(tool: tool) }

        if let number = Int(key), let ink = Ink(rawValue: number - 1) { return select(ink: ink) }

        super.keyDown(with: event)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline), #selector(NSResponder.insertTab):
            commitText()
            window?.makeFirstResponder(self)
            return true
        case #selector(NSResponder.cancelOperation):
            discardText()
            window?.makeFirstResponder(self)
            return true
        default:
            return false
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        sizeTextField()
    }

    private func imagePoint(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)

        return CGPoint(
            x: min(max((point.x - imageRect.minX) / zoom, 0), shot.size.width),
            y: min(max((point.y - imageRect.minY) / zoom, 0), shot.size.height)
        )
    }

    private var visibleItems: [Annotation] {
        var items = history.items
        if let move { items[move.index] = move.current }

        return items
    }

    private func grab(at point: CGPoint) -> Move? {
        for (index, item) in history.items.enumerated().reversed() {
            if let grip = item.grip(at: point) {
                return Move(index: index, grip: grip, origin: point, original: item, current: item)
            }
        }

        return nil
    }

    private func hover(_ index: Int?) {
        guard hovered != index else { return }

        hovered = index
        needsDisplay = true
    }

    private func drawHandles(_ annotation: Annotation) {
        let radius = 5 / zoom

        for handle in annotation.handles {
            let circle = NSBezierPath(ovalIn: CGRect(
                x: handle.point.x - radius,
                y: handle.point.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            circle.lineWidth = 2.5 / zoom

            NSColor.white.setFill()
            annotation.ink.color.setStroke()
            circle.fill()
            circle.stroke()
        }
    }

    private func beginText(pointingAt tip: CGPoint) {
        let field = NSTextField()
        field.font = NSFont(descriptor: Renderer.font().fontDescriptor, size: Renderer.font().pointSize * zoom)
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = false
        field.textColor = ink.textColor
        field.delegate = self
        field.cell?.isScrollable = true

        typing = Annotation(
            tool: .text,
            ink: ink,
            start: Bubble.textStart(pointingAt: tip, in: shot.size),
            end: tip
        )
        textField = field
        addSubview(field)
        sizeTextField()
        window?.makeFirstResponder(field)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = ink.textColor
    }

    private func sizeTextField() {
        guard let textField, var typing else { return }

        typing.text = textField.stringValue
        typing = Bubble.fitted(typing, in: shot.size)
        self.typing = typing

        let text = Bubble(typing).textRect
        textField.frame = CGRect(
            x: imageRect.minX + text.minX * zoom - 2,
            y: imageRect.minY + text.minY * zoom,
            width: text.width * zoom + 12,
            height: text.height * zoom
        )
        needsDisplay = true
    }

    private func commitText() {
        if let typing { history.add(typing) }

        discardText()
    }

    private func discardText() {
        let field = textField
        textField = nil
        typing = nil
        field?.removeFromSuperview()
        needsDisplay = true
    }
}

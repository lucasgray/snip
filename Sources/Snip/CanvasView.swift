import AppKit
import SnipCore

final class CanvasView: NSView, NSTextFieldDelegate {
    let shot: Shot

    var onChange: () -> Void = {}
    var onInkKey: (Int) -> Void = { _ in }
    var onSubmit: () -> Void = {}
    var onCancel: () -> Void = {}

    private(set) var tool = Tool.arrow
    private(set) var ink = Ink.pink
    private(set) var history = AnnotationHistory()

    private var draft: Annotation?
    private var textField: NSTextField?
    private let textBox = NSView()
    private(set) var typing: Annotation?
    private var move: Move?
    private var hovered: Int?

    private var ticker: Timer?
    private var arrival = Tween(from: 1)
    private var recolor = Tween(from: 1)
    private var previousInk = Ink.pink
    private var growth = Tween(from: 1)
    private var previousCanvas: CGRect
    private var targetCanvas: CGRect
    private var leaving: Leaving?
    private var step: Step?
    private var handleFades: [Int: Tween] = [:]

    private struct Leaving {
        let annotation: Annotation
        let fade = Tween(from: 1, to: 0)
    }

    private struct Step {
        let previous: [Annotation]
        let progress = Tween()
    }

    private struct Layer {
        let annotation: Annotation
        let presence: CGFloat
    }

    private struct Move {
        let index: Int
        let grip: Grip
        let origin: CGPoint
        let original: Annotation
        var current: Annotation
    }

    init(shot: Shot) {
        self.shot = shot
        previousCanvas = CGRect(origin: .zero, size: shot.size)
        targetCanvas = previousCanvas
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var canvas: CGRect {
        let amount = growth.value

        return CGRect(
            x: previousCanvas.minX + (targetCanvas.minX - previousCanvas.minX) * amount,
            y: previousCanvas.minY + (targetCanvas.minY - previousCanvas.minY) * amount,
            width: previousCanvas.width + (targetCanvas.width - previousCanvas.width) * amount,
            height: previousCanvas.height + (targetCanvas.height - previousCanvas.height) * amount
        )
    }

    private var zoom: CGFloat {
        min(1, bounds.width / canvas.width, bounds.height / canvas.height)
    }

    private var origin: CGPoint {
        CGPoint(x: canvasRect.minX - canvas.minX * zoom, y: canvasRect.minY - canvas.minY * zoom)
    }

    private var canvasRect: CGRect {
        let size = CGSize(width: canvas.width * zoom, height: canvas.height * zoom)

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
        previousInk = shownInk
        recolor = Tween()
        self.ink = ink
        typing?.ink = ink
        textField?.textColor = ink.textColor
        (textField?.currentEditor() as? NSTextView)?.insertionPointColor = ink.textColor
        animate()
        onChange()
    }

    func png() -> Data? {
        commitText()

        return Renderer.png(image: shot.image, scale: shot.scale, annotations: history.items)
    }

    @objc func undo(_ sender: Any?) {
        step = Step(previous: history.items)
        history.undo()
        fitCanvas()
        animate()
    }

    @objc func redo(_ sender: Any?) {
        step = Step(previous: history.items)
        history.redo()
        fitCanvas()
        animate()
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
        context.saveGState()
        context.clip(to: move?.original.tool == .text ? bounds : canvasRect)
        context.translateBy(x: origin.x, y: origin.y)
        context.scaleBy(x: zoom, y: zoom)
        context.draw(shot.image, in: CGRect(origin: .zero, size: shot.size))

        let layers = layers
        for layer in layers {
            draw(layer, in: context) { Renderer.draw(layer.annotation) }
        }

        draft.map(Renderer.draw)

        if let leaving {
            let layer = Layer(annotation: leaving.annotation, presence: leaving.fade.value)
            draw(layer, in: context) {
                Renderer.drawBubble(leaving.annotation)
                Renderer.draw(leaving.annotation)
            }
        }

        if var bubble = typing {
            bubble.ink = shownInk
            draw(Layer(annotation: bubble, presence: arrival.value), in: context) {
                Renderer.drawBubble(bubble)
                drawHandles(bubble, presence: 1, hover: 1)
            }
        }

        for (index, layer) in layers.enumerated() {
            drawHandles(layer.annotation, presence: layer.presence, hover: handlePresence(index))
        }

        context.restoreGState()

        context.setStrokeColor(CGColor(gray: 0, alpha: 0.14))
        context.stroke(canvasRect.insetBy(dx: 0.5, dy: 0.5), width: 1)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        placeTextField()
    }

    override func resetCursorRects() {
        addCursorRect(canvasRect, cursor: tool == .text ? .iBeam : .crosshair)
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
        guard canvasRect.contains(convert(event.locationInWindow, from: nil)) else { return hover(nil) }

        let target = grab(at: imagePoint(event))
        hover(target?.index)

        switch target?.grip {
        case .leftEdge, .rightEdge: NSCursor.resizeLeftRight.set()
        case .some: NSCursor.openHand.set()
        case nil: (tool == .text ? NSCursor.iBeam : NSCursor.crosshair).set()
        }
    }

    override func mouseExited(with event: NSEvent) {
        hover(nil)
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        let wasTyping = textField != nil
        step = nil
        commitText()
        window?.makeFirstResponder(self)

        let point = imagePoint(event)

        if let grabbed = grab(at: point) {
            move = grabbed
            if grabbed.grip != .leftEdge, grabbed.grip != .rightEdge { NSCursor.closedHand.set() }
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
            self.move?.current = move.original.moved(move.grip, by: offset, in: canvas)
        }

        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let draft { history.add(draft) }

        if let move, move.current != move.original {
            history.replace(at: move.index, with: move.current)
        }

        draft = nil
        move = nil
        fitCanvas()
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

        if let number = Int(key), number > 0 { return onInkKey(number - 1) }

        super.keyDown(with: event)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline) where NSApp.currentEvent?.modifierFlags.contains(.shift) == true:
            textView.insertNewlineIgnoringFieldEditor(nil)
            return true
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
            x: min(max((point.x - origin.x) / zoom, canvas.minX), canvas.maxX),
            y: min(max((point.y - origin.y) / zoom, canvas.minY), canvas.maxY)
        )
    }

    private var layers: [Layer] {
        var items = history.items
        if let move { items[move.index] = move.current }

        guard let step else { return items.map { Layer(annotation: $0, presence: 1) } }

        let progress = step.progress.value

        return (0..<max(items.count, step.previous.count)).map { index in
            guard items.indices.contains(index) else {
                return Layer(annotation: step.previous[index], presence: 1 - progress)
            }

            guard step.previous.indices.contains(index) else {
                return Layer(annotation: items[index], presence: progress)
            }

            return Layer(annotation: step.previous[index].moved(toward: items[index], by: progress), presence: 1)
        }
    }

    private var shownInk: Ink {
        previousInk.blended(toward: ink, by: recolor.value)
    }

    private var isAnimating: Bool {
        arrival.isRunning
            || recolor.isRunning
            || growth.isRunning
            || leaving?.fade.isRunning == true
            || step?.progress.isRunning == true
            || handleFades.values.contains(where: \.isRunning)
    }

    private func animate() {
        needsDisplay = true
        guard ticker == nil else { return }

        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }

            self.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func tick() {
        placeTextField()
        needsDisplay = true
        guard !isAnimating else { return }

        ticker?.invalidate()
        ticker = nil
        step = nil
        leaving = nil
        handleFades = handleFades.filter { $0.value.to > 0 }
    }

    private func draw(_ layer: Layer, in context: CGContext, content: () -> Void) {
        guard layer.presence < 1 else { return content() }
        guard layer.presence > 0 else { return }

        let annotation = layer.annotation
        let anchor = annotation.tool == .text
            ? annotation.end
            : CGPoint(x: (annotation.start.x + annotation.end.x) / 2, y: (annotation.start.y + annotation.end.y) / 2)
        let scale = 0.8 + 0.2 * layer.presence

        context.saveGState()
        context.translateBy(x: anchor.x, y: anchor.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -anchor.x, y: -anchor.y)
        context.setAlpha(layer.presence)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        content()
        context.endTransparencyLayer()
        context.restoreGState()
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

        for (changed, target) in [(hovered, 0), (index, 1)] as [(Int?, CGFloat)] {
            guard let changed else { continue }

            handleFades[changed] = Tween(from: handleFades[changed]?.value ?? 0, to: target)
        }

        hovered = index
        animate()
    }

    private func handlePresence(_ index: Int) -> CGFloat {
        handleFades[index]?.value ?? (index == move?.index ? 1 : 0)
    }

    private func drawHandles(_ annotation: Annotation, presence: CGFloat, hover: CGFloat) {
        for handle in annotation.handles {
            let isAlwaysShown = annotation.tool == .text && handle.grip == .end
            let presence = isAlwaysShown ? presence : presence * hover
            guard presence > 0 else { continue }

            let radius = 5 / zoom * presence
            let circle = NSBezierPath(ovalIn: CGRect(
                x: handle.point.x - radius,
                y: handle.point.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            circle.lineWidth = 2.5 / zoom * presence

            NSColor.white.setFill()
            annotation.ink.color.setStroke()
            circle.fill()
            circle.stroke()
        }
    }

    private func beginText(pointingAt tip: CGPoint) {
        let field = NSTextField()
        field.font = Renderer.font()
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = false
        field.textColor = ink.textColor
        field.delegate = self
        field.usesSingleLineMode = false
        field.maximumNumberOfLines = 0
        field.cell?.wraps = true
        field.cell?.isScrollable = false

        let start = Bubble.textStart(pointingAt: tip, in: targetCanvas)
        typing = Annotation(
            tool: .text,
            ink: ink,
            start: start,
            end: tip,
            wrapWidth: Bubble.wrapWidth(from: start, in: targetCanvas)
        )
        textField = field
        arrival = Tween()
        textBox.addSubview(field)
        addSubview(textBox)
        sizeTextField()
        animate()
        window?.makeFirstResponder(field)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = ink.textColor
    }

    private func sizeTextField() {
        guard let textField, var typing else { return }

        let old = typing
        typing.text = textField.stringValue

        typing = Bubble.growingAwayFromTip(typing, from: old)
        typing = Bubble.fittedAcross(typing, in: targetCanvas)
        self.typing = typing

        fitCanvas()
        placeTextField()
        needsDisplay = true
    }

    private func placeTextField() {
        guard let textField, let typing else { return }

        let text = Bubble(typing).textRect
        let size = CGSize(
            width: Bubble.wraps(typing) ? typing.wrapWidth + 4 : text.width + 12,
            height: text.height
        )
        textBox.frame = CGRect(
            x: origin.x + (text.minX - 2) * zoom,
            y: origin.y + text.minY * zoom,
            width: size.width * zoom,
            height: size.height * zoom
        )
        textBox.setBoundsSize(size)
        textField.frame = CGRect(origin: .zero, size: size)
    }

    private func fitCanvas() {
        let target = Bubble.canvas(for: shot.size, holding: history.items + [typing].compactMap { $0 })
        guard target != targetCanvas else { return }

        previousCanvas = canvas
        targetCanvas = target
        growth = Tween()
        window?.invalidateCursorRects(for: self)
        animate()
    }

    private func commitText() {
        guard let typing, typing.isVisible else { return discardText() }

        history.add(typing)
        endTyping()
    }

    private func discardText() {
        guard let typing else { return }

        leaving = Leaving(annotation: typing)
        endTyping()
        animate()
    }

    private func endTyping() {
        let field = textField
        textField = nil
        typing = nil
        field?.removeFromSuperview()
        textBox.removeFromSuperview()
        fitCanvas()
        needsDisplay = true
    }
}

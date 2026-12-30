import AppKit

public struct Bubble {
    static let padding = CGSize(width: 18, height: 12)
    static let cornerRadius: CGFloat = 18
    static let tailHalfWidth: CGFloat = 11
    static let minTextWidth: CGFloat = 28
    static let minWrapWidth: CGFloat = 180
    static let minResizedWidth: CGFloat = 44
    static let margin: CGFloat = 8

    public let textRect: CGRect
    public let body: CGRect
    public let tip: CGPoint

    public init(_ annotation: Annotation) {
        let size = Self.measure(annotation.text, wrappingAt: annotation.wrapWidth)

        textRect = CGRect(
            x: annotation.start.x,
            y: annotation.start.y - size.height / 2,
            width: annotation.isResized ? annotation.wrapWidth : max(size.width, Self.minTextWidth),
            height: size.height
        )
        body = textRect.insetBy(dx: -Self.padding.width, dy: -Self.padding.height)
        tip = annotation.end
    }

    public static func textStart(pointingAt tip: CGPoint, in canvas: CGRect) -> CGPoint {
        CGPoint(x: tip.x + 30, y: tip.y + 100 > canvas.maxY ? tip.y - 58 : tip.y + 58)
    }

    public static func wrapWidth(from start: CGPoint, in canvas: CGRect) -> CGFloat {
        max(canvas.maxX - margin - padding.width - start.x, minWrapWidth)
    }

    public static func wraps(_ annotation: Annotation) -> Bool {
        measure(annotation.text, wrappingAt: .greatestFiniteMagnitude).width > annotation.wrapWidth
    }

    public static func growingAwayFromTip(_ annotation: Annotation, from old: Annotation) -> Annotation {
        let added = Bubble(annotation).body.height - Bubble(old).body.height
        var grown = annotation
        grown.start.y += annotation.start.y >= annotation.end.y ? added / 2 : -added / 2

        return grown
    }

    static func resized(_ annotation: Annotation, by offset: CGFloat, isLeftEdge: Bool, in canvas: CGRect) -> Annotation {
        let old = Bubble(annotation)
        let room = isLeftEdge ? old.body.minX - canvas.minX - margin : canvas.maxX - margin - old.body.maxX
        let widest = max(old.textRect.width + room, minResizedWidth)
        let width = min(max(old.textRect.width + (isLeftEdge ? -offset : offset), minResizedWidth), widest)

        var resized = annotation
        resized.wrapWidth = width
        resized.isResized = true
        if isLeftEdge { resized.start.x = old.textRect.maxX - width }

        return growingAwayFromTip(resized, from: annotation)
    }

    public static func fitted(_ annotation: Annotation, in canvas: CGRect) -> Annotation {
        let body = Bubble(annotation).body
        var fitted = fittedAcross(annotation, in: canvas)
        fitted.start.y += shift(from: body.minY, to: body.maxY, within: canvas.minY, canvas.maxY)

        return fitted
    }

    public static func fittedAcross(_ annotation: Annotation, in canvas: CGRect) -> Annotation {
        let body = Bubble(annotation).body
        var fitted = annotation
        fitted.start.x += shift(from: body.minX, to: body.maxX, within: canvas.minX, canvas.maxX)

        return fitted
    }

    public static func canvas(for size: CGSize, holding annotations: [Annotation]) -> CGRect {
        let image = CGRect(origin: .zero, size: size)
        let canvas = annotations
            .filter { $0.tool == .text }
            .map { Bubble($0).body.insetBy(dx: -margin, dy: -margin) }
            .reduce(image) { $0.union($1) }

        return canvas == image ? image : canvas.integral
    }

    func draw() {
        NSBezierPath(roundedRect: body, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius).fill()

        guard !body.contains(tip) else { return }

        let tail = tailPath()
        tail.fill()
        tail.stroke()
    }

    private func tailPath() -> NSBezierPath {
        let insetX = min(body.width / 2, Self.cornerRadius + 4)
        let insetY = min(body.height / 2, Self.cornerRadius + 4)
        let root = CGPoint(
            x: min(max(tip.x, body.minX + insetX), body.maxX - insetX),
            y: min(max(tip.y, body.minY + insetY), body.maxY - insetY)
        )
        let length = max(hypot(tip.x - root.x, tip.y - root.y), 1)
        let across = CGVector(
            dx: -(tip.y - root.y) / length * Self.tailHalfWidth,
            dy: (tip.x - root.x) / length * Self.tailHalfWidth
        )

        let path = NSBezierPath()
        path.lineWidth = 3
        path.lineJoinStyle = .round
        path.move(to: CGPoint(x: root.x + across.dx, y: root.y + across.dy))
        path.line(to: tip)
        path.line(to: CGPoint(x: root.x - across.dx, y: root.y - across.dy))
        path.close()

        return path
    }

    private static func measure(_ text: String, wrappingAt width: CGFloat) -> CGSize {
        let font = Renderer.font()
        let limit = CGSize(width: width, height: .greatestFiniteMagnitude)

        func bounds(_ line: String) -> CGRect {
            (line as NSString).boundingRect(with: limit, options: .usesLineFragmentOrigin, attributes: [.font: font])
        }

        let singleLine = bounds("A").height
        let paragraphs = text.components(separatedBy: "\n").map(bounds)
        let lineCount = paragraphs.reduce(0) { $0 + max(1, ($1.height / singleLine).rounded()) }

        return CGSize(
            width: ceil(paragraphs.map(\.width).max() ?? 0),
            height: lineCount * singleLine
        )
    }

    private static func shift(from low: CGFloat, to high: CGFloat, within start: CGFloat, _ end: CGFloat) -> CGFloat {
        if low < start + margin || high - low > end - start - margin * 2 { return start + margin - low }

        return min(0, end - margin - high)
    }
}

import AppKit

public struct Bubble {
    static let padding = CGSize(width: 18, height: 12)
    static let cornerRadius: CGFloat = 18
    static let tailHalfWidth: CGFloat = 11
    static let minTextWidth: CGFloat = 28

    public let textRect: CGRect
    public let body: CGRect
    public let tip: CGPoint

    public init(_ annotation: Annotation) {
        let size = (annotation.text as NSString).size(withAttributes: [.font: Renderer.font()])
        let lineHeight = ceil(Renderer.font().ascender - Renderer.font().descender)
        let height = lineHeight * CGFloat(annotation.text.components(separatedBy: "\n").count)

        textRect = CGRect(
            x: annotation.start.x,
            y: annotation.start.y - height / 2,
            width: max(ceil(size.width), Self.minTextWidth),
            height: height
        )
        body = textRect.insetBy(dx: -Self.padding.width, dy: -Self.padding.height)
        tip = annotation.end
    }

    public static func textStart(pointingAt tip: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: tip.x + 30, y: tip.y + 100 > size.height ? tip.y - 58 : tip.y + 58)
    }

    public static func fitted(_ annotation: Annotation, in size: CGSize) -> Annotation {
        let body = Bubble(annotation).body
        var fitted = annotation
        fitted.start.x += shift(from: body.minX, to: body.maxX, limit: size.width)
        fitted.start.y += shift(from: body.minY, to: body.maxY, limit: size.height)

        return fitted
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

    private static func shift(from low: CGFloat, to high: CGFloat, limit: CGFloat) -> CGFloat {
        let margin: CGFloat = 4

        if low < margin || high - low > limit - margin * 2 { return margin - low }

        return min(0, limit - margin - high)
    }
}

import AppKit

public enum Renderer {
    static let lineWidth: CGFloat = 4
    static let fontSize: CGFloat = 17
    static let snapDegrees: CGFloat = 12

    public static func font() -> NSFont {
        Typeface.rounded(fontSize, .bold)
    }

    public static func draw(_ annotation: Annotation) {
        guard annotation.isVisible else { return }

        annotation.ink.color.set()

        switch annotation.tool {
        case .arrow: drawArrow(annotation)
        case .strike: drawStrike(annotation)
        case .box: drawBox(annotation)
        case .text: drawText(annotation)
        }
    }

    public static func drawBubble(_ annotation: Annotation) {
        annotation.ink.color.set()
        Bubble(annotation).draw()
    }

    public static func strikeEnd(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let degrees = abs(atan2(end.y - start.y, abs(end.x - start.x))) * 180 / .pi

        return degrees <= snapDegrees ? CGPoint(x: end.x, y: start.y) : end
    }

    public static func png(image: CGImage, scale: CGFloat, annotations: [Annotation]) -> Data? {
        let size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let canvas = Bubble.canvas(for: size, holding: annotations)

        guard
            let context = CGContext(
                data: nil,
                width: Int((canvas.width * scale).rounded()),
                height: Int((canvas.height * scale).rounded()),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }

        if canvas.size != size {
            context.setFillColor(.white)
            context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        }

        context.translateBy(x: -canvas.minX * scale, y: -canvas.minY * scale)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.scaleBy(x: scale, y: scale)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        annotations.forEach(draw)
        NSGraphicsContext.restoreGraphicsState()

        guard let output = context.makeImage() else { return nil }

        return NSBitmapImageRep(cgImage: output).representation(using: .png, properties: [:])
    }

    private static func drawArrow(_ annotation: Annotation) {
        let start = annotation.start
        let end = annotation.end
        let length = hypot(end.x - start.x, end.y - start.y)
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head = min(18, length * 0.6)
        let spread = CGFloat.pi / 6

        let shaftEnd = CGPoint(
            x: end.x - cos(angle) * head * 0.7,
            y: end.y - sin(angle) * head * 0.7
        )
        let shaft = NSBezierPath()
        shaft.lineWidth = lineWidth
        shaft.lineCapStyle = .round
        shaft.move(to: start)
        shaft.line(to: shaftEnd)
        shaft.stroke()

        let tip = NSBezierPath()
        tip.lineJoinStyle = .round
        tip.move(to: end)
        tip.line(to: CGPoint(x: end.x - cos(angle - spread) * head, y: end.y - sin(angle - spread) * head))
        tip.line(to: CGPoint(x: end.x - cos(angle + spread) * head, y: end.y - sin(angle + spread) * head))
        tip.close()
        tip.fill()
    }

    private static func drawStrike(_ annotation: Annotation) {
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.move(to: annotation.start)
        path.line(to: strikeEnd(from: annotation.start, to: annotation.end))
        path.stroke()
    }

    private static func drawBox(_ annotation: Annotation) {
        let rect = CGRect(
            x: min(annotation.start.x, annotation.end.x),
            y: min(annotation.start.y, annotation.end.y),
            width: abs(annotation.end.x - annotation.start.x),
            height: abs(annotation.end.y - annotation.start.y)
        )
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.lineWidth = lineWidth
        path.stroke()
    }

    private static func drawText(_ annotation: Annotation) {
        let string = NSAttributedString(
            string: annotation.text,
            attributes: [.font: font(), .foregroundColor: annotation.ink.textColor]
        )

        drawBubble(annotation)
        string.draw(with: Bubble(annotation).textRect, options: .usesLineFragmentOrigin)
    }
}

import AppKit

public enum Tool: String, CaseIterable {
    case arrow, text, strike, box

    public var key: String {
        switch self {
        case .arrow: "a"
        case .text: "t"
        case .strike: "s"
        case .box: "b"
        }
    }

    public var symbol: String {
        switch self {
        case .arrow: "arrow.up.right"
        case .text: "textformat"
        case .strike: "strikethrough"
        case .box: "rectangle"
        }
    }

    public var label: String {
        switch self {
        case .arrow: "Arrow"
        case .text: "Text"
        case .strike: "Strikeout"
        case .box: "Box"
        }
    }
}

public struct Annotation: Equatable {
    public var tool: Tool
    public var ink: Ink
    public var start: CGPoint
    public var end: CGPoint
    public var text: String
    public var wrapWidth: CGFloat
    public var isResized = false

    public init(
        tool: Tool,
        ink: Ink,
        start: CGPoint,
        end: CGPoint,
        text: String = "",
        wrapWidth: CGFloat = .greatestFiniteMagnitude
    ) {
        self.tool = tool
        self.ink = ink
        self.start = start
        self.end = end
        self.text = text
        self.wrapWidth = wrapWidth
    }

    public func moved(toward other: Annotation, by amount: CGFloat) -> Annotation {
        var moved = other
        moved.start.x = start.x + (other.start.x - start.x) * amount
        moved.start.y = start.y + (other.start.y - start.y) * amount
        moved.end.x = end.x + (other.end.x - end.x) * amount
        moved.end.y = end.y + (other.end.y - end.y) * amount

        if wrapWidth != other.wrapWidth {
            let width = Bubble(self).textRect.width
            moved.wrapWidth = width + (Bubble(other).textRect.width - width) * amount
            moved.isResized = true
        }

        return moved
    }

    public var isVisible: Bool {
        tool == .text
            ? !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            : hypot(end.x - start.x, end.y - start.y) >= 4
    }
}

public struct AnnotationHistory {
    public private(set) var items: [Annotation] = []
    private var past: [[Annotation]] = []
    private var future: [[Annotation]] = []

    public init() {}

    public mutating func add(_ annotation: Annotation) {
        guard annotation.isVisible else { return }

        record()
        items.append(annotation)
    }

    public mutating func replace(at index: Int, with annotation: Annotation) {
        record()
        items[index] = annotation
    }

    public mutating func undo() {
        guard let previous = past.popLast() else { return }

        future.append(items)
        items = previous
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }

        past.append(items)
        items = next
    }

    private mutating func record() {
        past.append(items)
        future = []
    }
}

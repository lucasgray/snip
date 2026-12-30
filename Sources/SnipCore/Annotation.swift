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

public enum Ink: Int, CaseIterable {
    case pink, cyan, purple, lime, yellow

    public var color: NSColor {
        switch self {
        case .pink: NSColor(srgbRed: 1.0, green: 0.08, blue: 0.58, alpha: 1)
        case .cyan: NSColor(srgbRed: 0.0, green: 0.9, blue: 1.0, alpha: 1)
        case .purple: NSColor(srgbRed: 0.69, green: 0.15, blue: 1.0, alpha: 1)
        case .lime: NSColor(srgbRed: 0.22, green: 1.0, blue: 0.08, alpha: 1)
        case .yellow: NSColor(srgbRed: 1.0, green: 0.93, blue: 0.0, alpha: 1)
        }
    }

    public var textColor: NSColor {
        switch self {
        case .pink, .purple: .white
        case .cyan, .lime, .yellow: .black
        }
    }

    public var name: String {
        String(describing: self).capitalized
    }
}

public struct Annotation {
    public var tool: Tool
    public var ink: Ink
    public var start: CGPoint
    public var end: CGPoint
    public var text: String

    public init(tool: Tool, ink: Ink, start: CGPoint, end: CGPoint, text: String = "") {
        self.tool = tool
        self.ink = ink
        self.start = start
        self.end = end
        self.text = text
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

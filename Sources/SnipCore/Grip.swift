import AppKit

public enum Grip {
    case whole, start, end, startXEndY, endXStartY, leftEdge, rightEdge

    static let handleRadius: CGFloat = 12
    static let lineRadius: CGFloat = 9
}

extension Annotation {
    private var drawnEnd: CGPoint {
        tool == .strike ? Renderer.strikeEnd(from: start, to: end) : end
    }

    public var handles: [(grip: Grip, point: CGPoint)] {
        switch tool {
        case .text:
            [
                (.end, end),
                (.rightEdge, CGPoint(x: Bubble(self).body.maxX, y: Bubble(self).body.midY)),
                (.leftEdge, CGPoint(x: Bubble(self).body.minX, y: Bubble(self).body.midY)),
            ]
        case .arrow, .strike:
            [(.end, drawnEnd), (.start, start)]
        case .box:
            [
                (.end, end),
                (.start, start),
                (.startXEndY, CGPoint(x: start.x, y: end.y)),
                (.endXStartY, CGPoint(x: end.x, y: start.y)),
            ]
        }
    }

    public func grip(at point: CGPoint) -> Grip? {
        let size = hypot(drawnEnd.x - start.x, drawnEnd.y - start.y)
        let reach = tool == .text ? Grip.handleRadius : min(Grip.handleRadius, max(size / 3, 4))

        if let handle = handles.first(where: { Self.distance($0.point, point) <= reach }) { return handle.grip }

        return isOnBody(point) ? .whole : nil
    }

    public func moved(_ grip: Grip, by offset: CGVector, in canvas: CGRect) -> Annotation {
        var moved = self
        moved.end = drawnEnd

        switch grip {
        case .whole where tool == .text:
            moved.start = start + offset
            return Bubble.fitted(moved, in: canvas)
        case .whole:
            moved.start = start + offset
            moved.end = drawnEnd + offset
        case .start:
            moved.start = start + offset
        case .end:
            moved.end = drawnEnd + offset
        case .startXEndY:
            moved.start.x += offset.dx
            moved.end.y += offset.dy
        case .endXStartY:
            moved.end.x += offset.dx
            moved.start.y += offset.dy
        case .leftEdge, .rightEdge:
            return Bubble.resized(self, by: offset.dx, isLeftEdge: grip == .leftEdge, in: canvas)
        }

        return moved
    }

    private func isOnBody(_ point: CGPoint) -> Bool {
        switch tool {
        case .text:
            return Bubble(self).body.contains(point)
        case .arrow, .strike:
            return Self.distance(from: point, toLine: start, drawnEnd) <= Grip.lineRadius
        case .box:
            let corners = [start, CGPoint(x: end.x, y: start.y), end, CGPoint(x: start.x, y: end.y)]

            return corners.indices.contains {
                Self.distance(from: point, toLine: corners[$0], corners[($0 + 1) % 4]) <= Grip.lineRadius
            }
        }
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func distance(from point: CGPoint, toLine a: CGPoint, _ b: CGPoint) -> CGFloat {
        let line = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let lengthSquared = line.dx * line.dx + line.dy * line.dy

        guard lengthSquared > 0 else { return distance(point, a) }

        let along = ((point.x - a.x) * line.dx + (point.y - a.y) * line.dy) / lengthSquared
        let clamped = min(max(along, 0), 1)

        return distance(point, CGPoint(x: a.x + line.dx * clamped, y: a.y + line.dy * clamped))
    }
}

private func + (point: CGPoint, offset: CGVector) -> CGPoint {
    CGPoint(x: point.x + offset.dx, y: point.y + offset.dy)
}

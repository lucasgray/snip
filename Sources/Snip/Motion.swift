import AppKit

enum Motion {
    static let duration: TimeInterval = 0.2
    static let slide: CGFloat = 10

    static var isReduced = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var now = { ProcessInfo.processInfo.systemUptime }

    static func ease(_ time: CGFloat) -> CGFloat {
        let time = min(max(time, 0), 1)

        return time * time * (3 - 2 * time)
    }

    static func run(_ changes: () -> Void, then completion: @escaping () -> Void = {}) {
        let isReduced = isReduced()

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = isReduced ? 0 : duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = !isReduced
            changes()
        }, completionHandler: isReduced ? nil : completion)

        if isReduced { completion() }
    }

    static func crossfade(_ view: NSView) {
        guard !isReduced() else { return }

        view.wantsLayer = true
        let transition = CATransition()
        transition.type = .fade
        transition.duration = duration
        transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        view.layer?.add(transition, forKey: "crossfade")
    }

    static func show(_ window: NSWindow, slidingFrom offset: CGFloat, order: () -> Void) {
        let frame = window.frame
        window.alphaValue = 0
        if !isReduced() { window.setFrameOrigin(NSPoint(x: frame.minX, y: frame.minY + offset)) }
        order()

        run {
            window.animator().alphaValue = 1
            window.animator().setFrame(frame, display: true)
        }
    }

    static func hide(_ window: NSWindow, unless isNeeded: @escaping () -> Bool = { false }) {
        run {
            window.animator().alphaValue = 0
        } then: {
            guard !isNeeded() else { return }

            window.orderOut(nil)
            window.alphaValue = 1
        }
    }
}

struct Tween {
    let from: CGFloat
    let to: CGFloat
    private let start = Motion.now()

    var value: CGFloat {
        from + (to - from) * Motion.ease(elapsed)
    }

    var isRunning: Bool { elapsed < 1 }

    private var elapsed: CGFloat {
        Motion.isReduced() ? 1 : CGFloat((Motion.now() - start) / Motion.duration)
    }

    init(from: CGFloat = 0, to: CGFloat = 1) {
        self.from = from
        self.to = to
    }
}

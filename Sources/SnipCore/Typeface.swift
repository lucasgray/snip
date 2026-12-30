import AppKit

public enum Typeface {
    public static func rounded(_ size: CGFloat, _ weight: NSFont.Weight = .medium) -> NSFont {
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let descriptor = system.fontDescriptor.withDesign(.rounded)

        return descriptor.flatMap { NSFont(descriptor: $0, size: size) } ?? system
    }
}

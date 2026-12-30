import AppKit

public struct Ink: Codable, Equatable {
    public static let pink = Ink(red: 1.0, green: 0.08, blue: 0.58)
    public static let cyan = Ink(red: 0.0, green: 0.9, blue: 1.0)
    public static let purple = Ink(red: 0.69, green: 0.15, blue: 1.0)
    public static let lime = Ink(red: 0.22, green: 1.0, blue: 0.08)
    public static let yellow = Ink(red: 1.0, green: 0.93, blue: 0.0)

    public static let offBlack = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)

    static let whiteTextLimit = 0.36

    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }

        red = min(max(color.redComponent, 0), 1)
        green = min(max(color.greenComponent, 0), 1)
        blue = min(max(color.blueComponent, 0), 1)
    }

    public var color: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    public var textColor: NSColor {
        luminance < Self.whiteTextLimit ? .white : Self.offBlack
    }

    public func blended(toward other: Ink, by amount: Double) -> Ink {
        Ink(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    public var hex: String {
        let parts = [red, green, blue].map { Int(($0 * 255).rounded()) }

        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }

    private var luminance: Double {
        func linear(_ part: Double) -> Double {
            part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }

        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

public struct Palette {
    public static let neon: [Ink] = [.pink, .cyan, .purple, .lime, .yellow]
    public static let limit = 9

    static let key = "palette"
    static let extras = [
        Ink(red: 1.0, green: 0.4, blue: 0.0),
        Ink(red: 0.1, green: 0.35, blue: 1.0),
        Ink(red: 1.0, green: 0.1, blue: 0.15),
        Ink(red: 0.0, green: 0.8, blue: 0.6),
    ]

    public private(set) var inks: [Ink]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Ink].self, from: $0) } ?? []
        inks = saved.isEmpty ? Self.neon : Array(saved.prefix(Self.limit))
    }

    public var canAdd: Bool { inks.count < Self.limit }

    public var canRemove: Bool { inks.count > 1 }

    public mutating func add() -> Int? {
        guard canAdd else { return nil }

        inks.append(Self.extras.first { !inks.contains($0) } ?? .pink)
        save()

        return inks.count - 1
    }

    public mutating func change(at index: Int, to ink: Ink) {
        guard inks.indices.contains(index) else { return }

        inks[index] = ink
        save()
    }

    public mutating func remove(at index: Int) {
        guard canRemove, inks.indices.contains(index) else { return }

        inks.remove(at: index)
        save()
    }

    public mutating func makeDefault(at index: Int) {
        guard inks.indices.contains(index) else { return }

        inks.insert(inks.remove(at: index), at: 0)
        save()
    }

    public mutating func reset() {
        inks = Self.neon
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(inks), forKey: Self.key)
    }
}

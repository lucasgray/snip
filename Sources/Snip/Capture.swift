import AppKit

struct Shot {
    let image: CGImage
    let scale: CGFloat

    init?(file: URL) {
        guard
            let data = try? Data(contentsOf: file),
            let bitmap = NSBitmapImageRep(data: data),
            let image = bitmap.cgImage
        else { return nil }

        self.image = image
        self.scale = max(1, CGFloat(bitmap.pixelsWide) / max(1, bitmap.size.width))
    }

    var size: CGSize {
        CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }
}

enum Capture {
    static func selectRegion(completion: @escaping (Shot?) -> Void) {
        let file = FileManager.default.temporaryDirectory.appending(path: "snip-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", "-o", file.path]
        process.terminationHandler = { _ in
            let shot = Shot(file: file)
            try? FileManager.default.removeItem(at: file)
            DispatchQueue.main.async { completion(shot) }
        }

        do {
            try process.run()
        } catch {
            completion(nil)
        }
    }
}

import AppKit

@MainActor
struct Card {
    static let width = 1080
    static let height = 1440
    static let ink = NSColor(srgbRed: 0.10, green: 0.12, blue: 0.11, alpha: 1)
    static let muted = NSColor(srgbRed: 0.34, green: 0.38, blue: 0.36, alpha: 1)
    static let green = NSColor(srgbRed: 0.20, green: 0.39, blue: 0.30, alpha: 1)
    static let hairline = NSColor(srgbRed: 0.86, green: 0.88, blue: 0.86, alpha: 1)
    static let paper = NSColor(srgbRed: 0.97, green: 0.968, blue: 0.954, alpha: 1)
    static let panel = NSColor(srgbRed: 0.995, green: 0.994, blue: 0.978, alpha: 1)
    static let tint = NSColor(srgbRed: 0.898, green: 0.931, blue: 0.890, alpha: 1)

    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: CGFloat(Self.height) - y - height, width: width, height: height)
    }

    func rounded(_ box: CGRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil) {
        let shape = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        fill.setFill()
        shape.fill()
        if let stroke {
            stroke.setStroke()
            shape.lineWidth = 1.5
            shape.stroke()
        }
    }

    func text(_ title: String, x: CGFloat, y: CGFloat, size: CGFloat,
              weight: NSFont.Weight = .regular, color: NSColor? = nil, tracking: CGFloat = 0) {
        let label = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color ?? Self.ink,
            .kern: tracking
        ])
        let bounds = label.size()
        label.draw(at: NSPoint(x: x, y: CGFloat(Self.height) - y - bounds.height))
    }

    func dot(_ x: CGFloat, _ y: CGFloat, diameter: CGFloat = 11) {
        Self.green.setFill()
        NSBezierPath(ovalIn: rect(x, y, diameter, diameter)).fill()
    }

    func line(from x1: CGFloat, y y1: CGFloat, to x2: CGFloat, y y2: CGFloat,
              width: CGFloat = 2, color: NSColor? = nil) {
        (color ?? Self.hairline).setStroke()
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.move(to: CGPoint(x: x1, y: CGFloat(Self.height) - y1))
        path.line(to: CGPoint(x: x2, y: CGFloat(Self.height) - y2))
        path.stroke()
    }

    func image(_ image: NSImage, box: CGRect) {
        image.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1)
    }

    func save(_ url: URL, drawing: () -> Void) throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Self.width, pixelsHigh: Self.height,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        Self.paper.setFill()
        rect(0, 0, CGFloat(Self.width), CGFloat(Self.height)).fill()
        drawing()
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}

@main
struct RenderCards {
    @MainActor
    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let appIcon = NSImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))!
        let shelf = NSImage(contentsOf: out.appendingPathComponent("shelf-window.png"))!
        let workspace = NSWorkspace.shared
        let wechat = workspace.icon(forFile: "/Applications/WeChat.app")
        let muse = workspace.icon(forFile: "/Applications/Muse.app")
        let card = Card()

        try card.save(out.appendingPathComponent("01-cover.png")) {
            card.dot(82, 103)
            card.text("我做的 Mac 菜单栏收纳工具", x: 108, y: 87, size: 32, weight: .medium, color: Card.muted)
            card.text("ShelterBar", x: 72, y: 194, size: 128, weight: .bold, tracking: -4)
            card.text("安装后直接打开", x: 78, y: 354, size: 98, weight: .bold, tracking: -2)

            card.rounded(card.rect(76, 540, 928, 566), radius: 52, fill: Card.panel, stroke: Card.hairline)
            card.image(appIcon, box: card.rect(140, 640, 338, 338))
            card.line(from: 522, y: 652, to: 522, y: 991)
            card.rounded(card.rect(580, 716, 57, 57), radius: 28.5, fill: Card.tint)
            card.line(from: 596, y: 746, to: 605, y: 755, width: 4.5, color: Card.green)
            card.line(from: 605, y: 755, to: 622, y: 734, width: 4.5, color: Card.green)
            card.text("通过 Apple 公证", x: 578, y: 811, size: 47, weight: .semibold)
            card.text("Developer ID 签名", x: 580, y: 892, size: 29, weight: .medium, color: Card.muted)

            card.line(from: 80, y: 1228, to: 1000, y: 1228)
            card.text("v0.5.19", x: 81, y: 1270, size: 35, weight: .semibold)
            card.text("Apple 芯片 · macOS 14 及以上", x: 492, y: 1273, size: 31, color: Card.muted)
        }

        try card.save(out.appendingPathComponent("02-continuous-drag.png")) {
            card.dot(82, 103)
            card.text("Mac 扩展屏实测", x: 108, y: 87, size: 32, weight: .medium, color: Card.green)
            card.text("连续收纳", x: 74, y: 184, size: 112, weight: .bold, tracking: -3)
            card.text("开一次就够", x: 74, y: 318, size: 112, weight: .bold, tracking: -3)
            card.text("保持收纳栏打开，把两个图标先后拖进去。", x: 80, y: 489, size: 37, color: Card.muted)

            for x in [CGFloat(76), 588] {
                card.rounded(card.rect(x, 611, 416, 260), radius: 39, fill: Card.panel, stroke: Card.hairline)
            }
            card.image(wechat, box: card.rect(125, 642, 112, 112))
            card.image(muse, box: card.rect(637, 642, 112, 112))
            card.text("先拖微信", x: 128, y: 769, size: 42, weight: .semibold)
            card.text("再拖 Muse", x: 640, y: 769, size: 42, weight: .semibold)
            card.line(from: 515, y: 740, to: 563, y: 740, width: 3.5, color: Card.green)
            card.line(from: 553, y: 730, to: 563, y: 740, width: 3.5, color: Card.green)
            card.line(from: 553, y: 750, to: 563, y: 740, width: 3.5, color: Card.green)

            card.rounded(card.rect(76, 973, 928, 258), radius: 42, fill: Card.panel, stroke: Card.hairline)
            card.text("收纳完成后的界面", x: 110, y: 1007, size: 29, weight: .medium, color: Card.muted)
            card.image(shelf, box: card.rect(100, 1078, 880, 115.24))
            card.text("ShelterBar v0.5.19", x: 80, y: 1302, size: 30, weight: .medium, color: Card.muted)
        }
    }
}

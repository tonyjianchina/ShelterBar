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

@MainActor
extension Card {
    func background(icon: NSImage) {
        let gradients: [(NSColor, CGPoint)] = [
            (NSColor(srgbRed: 0.59, green: 0.92, blue: 0.96, alpha: 0.68), CGPoint(x: 1105, y: 1430)),
            (NSColor(srgbRed: 0.83, green: 0.94, blue: 0.64, alpha: 0.63), CGPoint(x: -70, y: -50))
        ]
        for (color, center) in gradients {
            NSGradient(starting: color, ending: color.withAlphaComponent(0))?.draw(
                fromCenter: center, radius: 0, toCenter: center, radius: 900, options: []
            )
        }
        image(icon, box: rect(72, 59, 61, 61))
        text("ShelterBar", x: 149, y: 67, size: 38, weight: .bold, tracking: -0.6)
        text("v0.5.19", x: 873, y: 72, size: 31, weight: .medium, color: Self.muted)
    }

    func heading(_ upper: String, _ lower: String, summary: String) {
        let size: CGFloat = 87
        let font = NSFont.systemFont(ofSize: size, weight: .bold)
        let width = NSAttributedString(string: lower, attributes: [.font: font, .kern: -1.2]).size().width
        let yellow = NSColor(srgbRed: 1, green: 0.823, blue: 0.227, alpha: 0.94)
        rounded(rect(69, 376, width + 20, 24), radius: 9, fill: yellow)
        text(upper, x: 73, y: 193, size: size, weight: .bold, tracking: -1.2)
        text(lower, x: 73, y: 305, size: size, weight: .bold, tracking: -1.2)
        text(summary, x: 77, y: 453, size: 37, weight: .medium, color: Self.muted)
    }

    func softPanel(_ box: CGRect, radius: CGFloat = 39, tint: CGFloat = 0.90) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.11)
        shadow.shadowBlurRadius = 33
        shadow.shadowOffset = NSSize(width: 0, height: -13)
        shadow.set()
        rounded(box, radius: radius, fill: NSColor.white.withAlphaComponent(tint))
        NSGraphicsContext.restoreGraphicsState()
    }

    func step(_ heading: String, _ description: String, at y: CGFloat, number: Int) {
        softPanel(rect(72, y, 936, 154), radius: 30)
        rounded(rect(110, y + 34, 62, 62), radius: 20, fill: Self.ink)
        text(String(number), x: 130, y: y + 42, size: 36, weight: .bold,
             color: NSColor(srgbRed: 0.91, green: 0.97, blue: 0.69, alpha: 1))
        text(heading, x: 203, y: y + 28, size: 38, weight: .semibold)
        text(description, x: 203, y: y + 91, size: 28, color: Self.muted)
    }

    func bubble(_ title: String, _ summary: String, at x: CGFloat, y: CGFloat, width: CGFloat) {
        softPanel(rect(x, y, width, 115), radius: 20, tint: 0.98)
        text(title, x: x + 24, y: y + 16, size: 34, weight: .semibold)
        text(summary, x: x + 24, y: y + 66, size: 24, color: Self.muted)
    }

    func shelfImage(_ shelf: NSImage, top: CGFloat) {
        softPanel(rect(101, top + 11, 880, 95), radius: 26, tint: 0.6)
        image(shelf, box: rect(89, top, 902, 118.12))
    }
}

@main
struct RenderCards {
    @MainActor
    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let appIcon = NSImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))!
        let shelf = NSImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))!
        let folder = NSWorkspace.shared.icon(forFile: "/Applications")
        let card = Card()

        try card.save(out.appendingPathComponent("01-cover.png")) {
            card.background(icon: appIcon)
            card.heading("Mac 菜单栏收纳箱", "安装后直接打开",
                         summary: "我做的 ShelterBar 已通过 Apple 公证。")
            card.softPanel(card.rect(72, 574, 936, 688), radius: 46, tint: 0.74)
            card.shelfImage(shelf, top: 685)

            card.line(from: 230, y: 799, to: 230, y: 876, width: 2.5, color: Card.muted)
            card.line(from: 869, y: 799, to: 869, y: 876, width: 2.5, color: Card.muted)
            card.bubble("收纳栏", "闲置图标拖到这里", at: 117, y: 870, width: 290)
            card.bubble("图钉和更多", "固定收纳栏或找回图标", at: 608, y: 870, width: 331)

            card.text("常用的留在上面，", x: 129, y: 1041, size: 49, weight: .bold)
            card.text("其余的拖进收纳栏。", x: 129, y: 1105, size: 49, weight: .bold)
            card.text("Mac 实机截图", x: 130, y: 1199, size: 27, color: Card.muted)
            card.text("Apple 芯片 · macOS 14 及以上", x: 76, y: 1323, size: 30, color: Card.muted)
        }

        try card.save(out.appendingPathComponent("02-install.png")) {
            card.background(icon: appIcon)
            card.heading("第一次打开，", "省掉「仍要打开」",
                         summary: "Developer ID 签名 · 通过 Apple 公证")

            card.softPanel(card.rect(72, 557, 936, 372), radius: 42, tint: 0.88)
            card.image(appIcon, box: card.rect(203, 618, 156, 156))
            card.image(folder, box: card.rect(721, 606, 161, 161))
            card.line(from: 429, y: 692, to: 645, y: 692, width: 5, color: Card.green)
            card.line(from: 623, y: 670, to: 645, y: 692, width: 5, color: Card.green)
            card.line(from: 623, y: 714, to: 645, y: 692, width: 5, color: Card.green)
            card.text("ShelterBar", x: 191, y: 804, size: 36, weight: .semibold)
            card.text("应用程序", x: 723, y: 804, size: 36, weight: .semibold)
            card.text("DMG 安装示意", x: 106, y: 874, size: 24, color: Card.muted)
            card.step("打开 DMG，拖进「应用程序」", "安装好后，在「应用程序」里双击 ShelterBar。", at: 975, number: 1)
            card.step("按提示开启使用权限", "开启辅助功能和输入监控，就可以开始拖图标。", at: 1155, number: 2)
        }

        try card.save(out.appendingPathComponent("03-continuous-drag.png")) {
            card.background(icon: appIcon)
            card.heading("微信、Muse", "一次开栏连着拖",
                         summary: "扩展屏实测，只打开一次收纳栏。")

            card.step("先拖微信", "把菜单栏里的微信拖进收纳栏。", at: 559, number: 1)
            card.step("接着拖 Muse", "收纳栏保持打开，直接拖下一个。", at: 735, number: 2)
            card.softPanel(card.rect(72, 943, 936, 365), radius: 44, tint: 0.76)

            card.shelfImage(shelf, top: 995)
            card.line(from: 345, y: 1106, to: 345, y: 1162, width: 2.5, color: Card.muted)
            card.line(from: 576, y: 1106, to: 576, y: 1162, width: 2.5, color: Card.muted)
            card.bubble("Muse", "已收纳", at: 238, y: 1142, width: 198)
            card.bubble("微信", "已收纳", at: 500, y: 1142, width: 192)
            card.text("扩展屏实机截图", x: 77, y: 1344, size: 26, color: Card.muted)
        }
    }
}

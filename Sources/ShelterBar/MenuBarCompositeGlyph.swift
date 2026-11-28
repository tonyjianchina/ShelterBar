import AppKit

/// The macOS 27 region API returns composited screen pixels, not a transparent
/// status-window image. Decode that format before it can reach either cache.
enum MenuBarCompositeGlyph {
    static func make(from source: CGImage, logicalSize: CGSize, hasCount: Bool = false) -> NSImage? {
        let width = source.width, height = source.height
        guard width >= 8, height >= 8, width <= 4096, height <= 400,
              logicalSize.width > 0, logicalSize.height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: info) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return nil }

        // Transparent native captures already have a matte; leave it alone.
        let opaque = stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] >= 250 }.count
        if opaque > width * height * 9 / 10 {
            // Status items have empty top/bottom padding. Four corner samples
            // model the smooth wallpaper gradient without flood-filling holes
            // in a glyph (e.g. Ollama's eyes or a coloured notification badge).
            func corner(_ x0: Int, _ y0: Int) -> [Double] {
                (0..<3).map { channel in
                    var values: [UInt8] = []
                    for y in y0..<(y0 + 2) { for x in x0..<(x0 + 2) {
                        values.append(pixels[(y * width + x) * 4 + channel])
                    } }
                    return Double(values.sorted()[values.count / 2])
                }
            }
            let tl = corner(0, 0), tr = corner(width - 2, 0)
            let bl = corner(0, height - 2), br = corner(width - 2, height - 2)
            var foreground = [UInt8](repeating: 0, count: pixels.count)
            for y in 0..<height { for x in 0..<width {
                let i = (y * width + x) * 4
                let fx = Double(x) / Double(width - 1), fy = Double(y) / Double(height - 1)
                let bg = (0..<3).map { c in
                    (tl[c] * (1 - fx) + tr[c] * fx) * (1 - fy) + (bl[c] * (1 - fx) + br[c] * fx) * fy
                }
                let rgb = (0..<3).map { Double(pixels[i + $0]) }
                guard zip(rgb, bg).map({ abs($0 - $1) }).max()! > 8 else { continue }

                // Fit a neutral foreground first. This unmixes tinted edge
                // pixels rather than preserving a blue halo around white ink.
                func neutral(_ value: Double) -> (alpha: Double, error: Double) {
                    let axis = bg.map { value - $0 }
                    let norm = axis.map { $0 * $0 }.reduce(0, +)
                    let dot = (0..<3).map { (rgb[$0] - bg[$0]) * axis[$0] }.reduce(0, +)
                    let alpha = min(1, max(0, dot / max(1, norm)))
                    let error = (0..<3).map { abs(bg[$0] + alpha * axis[$0] - rgb[$0]) }.max()!
                    return (alpha, error)
                }
                let white = neutral(255), black = neutral(0)
                let light = white.error < black.error
                let fit = light ? white : black
                let alpha: Double
                let channels: [Double]
                if fit.error <= 8 {
                    alpha = fit.alpha
                    channels = Array(repeating: light ? 255 : 0, count: 3)
                } else {
                    // A single composite does not determine the alpha of
                    // genuinely coloured artwork. Preserve its sampled colour
                    // rather than guessing and changing badge saturation.
                    alpha = 1
                    channels = rgb
                }
                guard alpha > 0.04 else { continue }
                foreground[i + 3] = UInt8(min(255, max(0, (alpha * 255).rounded())))
                for c in 0..<3 {
                    foreground[i + c] = UInt8(min(Double(foreground[i + 3]), max(0, (channels[c] * alpha).rounded())))
                }
            } }
            pixels = foreground
        }

        func inkBounds() -> CGRect? {
            var left = width, right = -1, top = height, bottom = -1
            for y in 0..<height { for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 40 {
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            } }
            guard right >= left, bottom >= top else { return nil }
            return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        }
        guard let ink = inkBounds() else { return nil }
        // A stale AX rectangle can include the system overflow chevron with a
        // few points of background at the edge. A real off-center glyph has
        // more padding. Measure it in points so Retina captures behave alike.
        let scale = CGFloat(width) / logicalSize.width
        let left = ink.minX, right = CGFloat(width) - ink.maxX
        let narrowAndOffCenter = ink.width < CGFloat(width) * 0.65
            && abs(left - right) > max(6, CGFloat(width) * 0.18)
        if narrowAndOffCenter, min(left, right) <= 6 * scale { return nil }

        var cropToInk = narrowAndOffCenter
        if !narrowAndOffCenter, hasCount, logicalSize.width > logicalSize.height {
            // Crop a count only when a clear gap separates it from the glyph.
            // An ambiguous numeric title leaves the captured artwork intact.
            let columns = (0..<width).map { x in
                (0..<height).contains { y in pixels[(y * width + x) * 4 + 3] > 40 }
            }
            let start = Int(ink.minX)
            let minIcon = Int(Double(height) * 0.5), maxIcon = Int(Double(height) * 1.3)
            let gap = max(2, Int(scale))
            let upper = min(width - gap, start + maxIcon)
            if start + minIcon < upper {
                let candidates = (start + minIcon)..<upper
                if let split = candidates.first(where: { x in
                    columns[x..<(x + gap)].allSatisfy { !$0 } && columns[(x + gap)...].contains(true)
                }) {
                    for y in 0..<height { for x in split..<width {
                            let i = (y * width + x) * 4
                            for c in 0..<4 { pixels[i + c] = 0 }
                    } }
                    cropToInk = true
                }
            }
        }
        guard let remaining = inkBounds(),
              let provider = CGDataProvider(data: Data(pixels) as CFData),
              let decoded = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: info),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        guard cropToInk else { return MenuBarGlyphImage.make(from: decoded, logicalSize: logicalSize) }
        // Preserve the glyph's original scale and all vertical detail.
        let pad = 3 * scale
        let cropLeft = max(0, floor(remaining.minX - pad))
        let cropRight = min(CGFloat(width), ceil(remaining.maxX + pad))
        let crop = CGRect(x: cropLeft, y: 0, width: cropRight - cropLeft, height: CGFloat(height))
        guard let icon = decoded.cropping(to: crop) else { return nil }
        return MenuBarGlyphImage.make(
            from: icon,
            logicalSize: CGSize(width: crop.width / scale, height: logicalSize.height)
        )
    }
}

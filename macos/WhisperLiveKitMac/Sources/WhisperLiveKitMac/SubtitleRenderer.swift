import AppKit
import CoreText
import DesktopBridge
import SwiftUI

struct CaptionColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double

    var color: Color {
        get { Color(red: red, green: green, blue: blue) }
        set {
            guard let rgb = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            red = rgb.redComponent
            green = rgb.greenComponent
            blue = rgb.blueComponent
        }
    }

    func cgColor(alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

struct SubtitleStyle: Codable, Equatable {
    enum Position: String, CaseIterable, Codable { case top, center, bottom }
    var font = "Helvetica Neue"
    var bold = true
    var size = 68.0
    var text = CaptionColor(red: 1, green: 1, blue: 1)
    var box = CaptionColor(red: 0, green: 0, blue: 0)
    var opacity = 0.72
    var position = Position.bottom
    var inset = 8.0
    var lines = 2
    var hold = 5.0
    var partials = true
}

struct SubtitleFrame {
    static let width = 1920
    static let height = 1080
    let image: CGImage
    let bgra: Data

    static func wrappedLines(_ string: NSAttributedString, limit: Int, width: CGFloat) -> [CTLine] {
        let typesetter = CTTypesetterCreateWithAttributedString(string)
        var offset = 0
        var lines = [CTLine]()
        while offset < string.length {
            let count = CTTypesetterSuggestLineBreak(typesetter, offset, width)
            guard count > 0 else { break }
            lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: offset, length: count)))
            offset += count
        }
        return Array(lines.suffix(limit))
    }

    init?(text: String, style: SubtitleStyle) {
        let w = Self.width, h = Self.height
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: format), let bytes = context.data else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let font = NSFontManager.shared.font(withFamily: style.font, traits: style.bold ? .boldFontMask : [],
                                             weight: style.bold ? 9 : 5, size: style.size)
            ?? NSFont.systemFont(ofSize: style.size, weight: style.bold ? .bold : .regular)
        let string = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: NSColor(cgColor: style.text.cgColor()) ?? .white
        ])
        let lines = Self.wrappedLines(string, limit: style.lines, width: CGFloat(w) * 0.88)
        let step = ceil(font.ascender - font.descender + 0.25 * style.size)
        let block = CGFloat(lines.count) * step
        let margin = min(CGFloat(h) * style.inset / 100, (CGFloat(h) - block) / 2)
        let bottom: CGFloat
        switch style.position {
        case .bottom: bottom = margin
        case .center: bottom = (CGFloat(h) - block) / 2
        case .top: bottom = CGFloat(h) - block - margin
        }
        for (i, line) in lines.reversed().enumerated() {
            let width = ceil(CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
            let x = (CGFloat(w) - width) / 2
            let y = bottom + CGFloat(i) * step
            let box = CGRect(x: x - 20, y: y + 1, width: width + 40, height: step - 2)
            context.setFillColor(style.box.cgColor(alpha: style.opacity))
            context.addPath(CGPath(roundedRect: box, cornerWidth: 10, cornerHeight: 10, transform: nil))
            context.fillPath()
            context.textPosition = CGPoint(x: x, y: y - font.descender + style.size * 0.125)
            CTLineDraw(line, context)
        }
        guard let image = context.makeImage() else { return nil }
        self.image = image
        var pixels = Data(bytes: bytes, count: w * h * 4)
        pixels.withUnsafeMutableBytes { raw in
            wlk_straight_alpha(raw.bindMemory(to: UInt8.self).baseAddress, Int32(w * h))
        }
        bgra = pixels
    }
}

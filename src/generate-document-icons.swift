// Rebuild the checked-in document icons with: swift src/generate-document-icons.swift
import AppKit
import CoreText
import ImageIO

struct Family {
    let name: String, letter: String
    let ink: NSColor, paper: NSColor, rule: NSColor

    init(_ name: String, _ letter: String, _ ink: Int, _ paper: Int, _ rule: Int) {
        func color(_ rgb: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255,
                    blue: CGFloat(rgb & 255)/255, alpha: 1)
        }
        self.name = name
        self.letter = letter
        self.ink = color(ink)
        self.paper = color(paper)
        self.rule = color(rule)
    }
}

// These are the four document colors used by the Home cards.
let families = [Family("HWP", "한", 0x096c88, 0xd3eaf0, 0x6ba9b8),
                Family("Word", "W", 0x275ea1, 0xdce7f7, 0x84a5ce),
                Family("Excel", "X", 0x24724e, 0xdcede1, 0x87b59a),
                Family("PowerPoint", "P", 0xa7462b, 0xf6e1d7, 0xca9680)]
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func shade(_ color: NSColor, toward target: NSColor, by fraction: CGFloat) -> CGColor {
    color.blended(withFraction: fraction, of: target)!.usingColorSpace(.sRGB)!.cgColor
}

func fill(_ path: CGPath, in g: CGContext, from top: CGColor, to bottom: CGColor) {
    let box = path.boundingBoxOfPath
    g.saveGState()
    g.addPath(path)
    g.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
    g.drawLinearGradient(gradient, start: CGPoint(x: box.minX, y: box.minY),
                        end: CGPoint(x: box.maxX, y: box.maxY), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    g.restoreGState()
}

func drawIcon(_ family: Family, pixels: Int) -> CGImage {
    let g = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: CGFloat(pixels))
    g.scaleBy(x: CGFloat(pixels)/128, y: -CGFloat(pixels)/128)
    let tiny = pixels <= 32
    let page = CGMutablePath()
    page.move(to: CGPoint(x: 33, y: 9))
    page.addLine(to: CGPoint(x: 82, y: 9))
    page.addQuadCurve(to: CGPoint(x: 85, y: 10.5), control: CGPoint(x: 84, y: 9))
    page.addLine(to: CGPoint(x: 109.5, y: 35))
    page.addQuadCurve(to: CGPoint(x: 111, y: 38), control: CGPoint(x: 111, y: 36))
    page.addLine(to: CGPoint(x: 111, y: 111))
    page.addQuadCurve(to: CGPoint(x: 103, y: 119), control: CGPoint(x: 111, y: 119))
    page.addLine(to: CGPoint(x: 33, y: 119))
    page.addQuadCurve(to: CGPoint(x: 25, y: 111), control: CGPoint(x: 25, y: 119))
    page.addLine(to: CGPoint(x: 25, y: 17))
    page.addQuadCurve(to: CGPoint(x: 33, y: 9), control: CGPoint(x: 25, y: 9))
    page.closeSubpath()
    func outline(_ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        g.setStrokeColor(color)
        g.setLineWidth(width)
        g.addPath(path)
        g.strokePath()
    }
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -2), blur: 2.5, color: NSColor.black.withAlphaComponent(0.2).cgColor)
    g.setFillColor(family.paper.cgColor)
    g.addPath(page)
    g.fillPath()
    g.restoreGState()
    fill(page, in: g, from: shade(family.paper, toward: .white, by: 0.8), to: family.paper.cgColor)
    outline(page, shade(family.rule, toward: .white, by: 0.22), tiny ? 2.9 : 1.0)
    let fold = CGMutablePath()
    fold.move(to: CGPoint(x: 83, y: 9.8))
    fold.addLine(to: CGPoint(x: 110.4, y: 37.2))
    fold.addLine(to: CGPoint(x: 89, y: 37.2))
    fold.addQuadCurve(to: CGPoint(x: 83, y: 31.2), control: CGPoint(x: 83, y: 37.2))
    fold.closeSubpath()
    fill(fold, in: g, from: shade(family.rule, toward: .white, by: 0.12), to: shade(family.rule, toward: .white, by: 0.42))

    func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        let path = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                          cornerWidth: min(1.6,h/2), cornerHeight: min(1.6,h/2), transform: nil)
        g.addPath(path)
        g.fillPath()
    }
    g.setFillColor(family.rule.cgColor)
    if !tiny {
        switch family.name {
        case "Excel":
            let table = CGRect(x: 39, y: 50, width: 58, height: 53)
            outline(CGPath(roundedRect: table, cornerWidth: 2, cornerHeight: 2, transform: nil), family.rule.cgColor, 2.1)
            bar(39, 50, 58, 7)
            for y in [69, 80, 91] { bar(39, CGFloat(y), 58, 2) }
            for x in [58, 77] { bar(CGFloat(x), 53, 2, 48) }
        case "PowerPoint":
            let slide = CGRect(x: 38, y: 52, width: 61, height: 43)
            outline(CGPath(roundedRect: slide, cornerWidth: 2, cornerHeight: 2, transform: nil), family.rule.cgColor, 2.5)
            bar(44, 58, 44, 3)
            for (x,h) in [(72,9),(79,15),(86,20)] { bar(CGFloat(x), CGFloat(89-h), 5, CGFloat(h)) }
            bar(57, 102, 26, 2.8)
        default:
            for (y,w) in [(50,53),(61,58),(72,51),(83,57),(94,52),(105,33)] {
                bar(39, CGFloat(y), CGFloat(w), 3)
            }
        }
    }

    // Enlarge the label at small raster sizes. It remains legible in a window title bar.
    let badge = pixels == 16 ? CGRect(x: 5, y: 31, width: 92, height: 75) :
        (tiny ? CGRect(x: 8, y: 36, width: 76, height: 63) : CGRect(x: 12, y: 40, width: 58, height: 55))
    let badgePath = CGPath(roundedRect: badge, cornerWidth: tiny ? 11 : 7, cornerHeight: tiny ? 11 : 7, transform: nil)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 1.8, color: NSColor.black.withAlphaComponent(0.22).cgColor)
    g.setFillColor(family.ink.cgColor)
    g.addPath(badgePath)
    g.fillPath()
    g.restoreGState()
    fill(badgePath, in: g, from: shade(family.ink, toward: .white, by: 0.09), to: shade(family.ink, toward: .black, by: 0.10))
    let font = CTFontCreateWithName((family.name == "HWP" ? "AppleSDGothicNeo-Bold" : "HelveticaNeue-Bold") as CFString, 80, nil)
    var ch = family.letter.utf16.first!, glyph: CGGlyph = 0
    precondition(CTFontGetGlyphsForCharacters(font, &ch, &glyph, 1))
    let letter = CTFontCreatePathForGlyph(font, glyph, nil)!
    let bounds = letter.boundingBoxOfPath
    let scale = min(badge.width * (tiny ? 0.77 : 0.72)/bounds.width, badge.height * (tiny ? 0.71 : 0.58)/bounds.height)
    g.translateBy(x: badge.midX, y: badge.midY)
    g.scaleBy(x: scale, y: -scale)
    g.translateBy(x: -bounds.midX, y: -bounds.midY)
    g.setFillColor(NSColor.white.cgColor)
    g.addPath(letter)
    g.fillPath()
    return g.makeImage()!
}

let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("resources/icons")
let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporary) }
for family in families {
    let iconset = temporary.appendingPathComponent(family.name + ".iconset")
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    for points in [16, 32, 128, 256, 512] {
        for density in [1, 2] {
            let name = "icon_\(points)x\(points)" + (density == 2 ? "@2x" : "") + ".png"
            let png = CGImageDestinationCreateWithURL(iconset.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(png, drawIcon(family, pixels: points*density), nil)
            precondition(CGImageDestinationFinalize(png))
        }
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = ["-c","icns","-o",directory.appendingPathComponent(family.name + ".icns").path,iconset.path]
    try process.run()
    process.waitUntilExit()
    precondition(process.terminationStatus == 0)
}

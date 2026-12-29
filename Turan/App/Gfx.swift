import ImageIO
import SwiftUI
import UIKit

func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> UIColor { UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: min(max(a, 0), 1)) }
func hexc(_ v: UInt32, _ a: Double = 1) -> UIColor { rgb(Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255), a) }
func ink(_ c: UIColor) -> Color { Color(uiColor: c) }

/// Картинки из Res (те же, что на Android).
@MainActor enum Pics {
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage {
        if let i = cache[name] { return i }
        var out = UIImage()
        if let u = Bundle.main.url(forResource: name, withExtension: "webp"), let s = CGImageSourceCreateWithURL(u as CFURL, nil),
           let i = CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) { out = UIImage(cgImage: i) }
        cache[name] = out
        return out
    }
    /// Большие фоны и карты других городов в памяти не держим
    static func freeBig(keep look: Int) { for k in cache.keys where (k.hasPrefix("bg_") || k.hasPrefix("map_")) && !k.contains("_\(look + 1)_") { cache[k] = nil } }

    private static let tiles = ["tile_1_kumgan", "tile_2_non", "tile_3_emerald", "tile_4_shield", "tile_5_pichoq", "tile_6_doppi", "tile_7_helmet", "tile_8_chest", "tile_9_sickle", "tile_10_mace"]
    private static let artifacts = ["artifact_1_astrolabe", "artifact_2_kumgan", "artifact_3_column", "artifact_4_suzani", "artifact_5_lagan", "artifact_6_bracelet"]
    private static let cities = ["1_samarkand", "2_bukhara", "3_khiva", "4_shahrisabz", "5_kokand", "6_termez"]
    static func tile(_ i: Int) -> UIImage { image(tiles[i]) }
    static func tileGlow(_ i: Int) -> UIImage { image(tiles[i] + "_fx") }
    static func artifact(_ look: Int) -> UIImage { image(artifacts[look]) }
    static func background(_ look: Int) -> UIImage { image("bg_" + cities[look]) }
    static func chapterMap(_ look: Int) -> UIImage { image("map_" + cities[look]) }
    static func tool(_ t: Tool) -> UIImage { image("tool_\(t)") }
}

/// Рисует картинку размера size точек с плотностью экрана.
func render(_ size: CGSize, opaque: Bool = false, scale: CGFloat? = nil, _ paint: (CGContext) -> Void) -> UIImage {
    let f = UIGraphicsImageRendererFormat(); f.opaque = opaque; f.scale = scale ?? UIScreen.main.scale
    return UIGraphicsImageRenderer(size: size, format: f).image { c in c.cgContext.interpolationQuality = .high; paint(c.cgContext) }
}

extension CGContext {
    func gradient(_ colors: [UIColor], _ stops: [CGFloat]?, _ use: (CGGradient) -> Void) {
        if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map { $0.cgColor } as CFArray, locations: stops) { use(g) }
    }
    func radial(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ colors: [UIColor], _ stops: [CGFloat]? = nil) {
        saveGState(); addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)); clip()
        gradient(colors, stops) { drawRadialGradient($0, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
        restoreGState()
    }
    func linear(_ path: CGPath, _ a: CGPoint, _ b: CGPoint, _ colors: [UIColor], _ stops: [CGFloat]? = nil) {
        saveGState(); addPath(path); clip()
        gradient(colors, stops) { drawLinearGradient($0, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
        restoreGState()
    }
    func fill(_ path: CGPath, _ color: UIColor) { setFillColor(color.cgColor); addPath(path); fillPath() }
    func stroke(_ path: CGPath, _ color: UIColor, _ width: CGFloat, dash: [CGFloat] = []) {
        setStrokeColor(color.cgColor); setLineWidth(width); setLineJoin(.round); setLineCap(.round); setLineDash(phase: 0, lengths: dash); addPath(path); strokePath(); setLineDash(phase: 0, lengths: [])
    }
    func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor) { fill(CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil), color) }
    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor, _ width: CGFloat) { stroke(CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil), color, width) }
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { let k = max(0, min(radius, r.width / 2, r.height / 2)); return CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil) }
func polygonPath(_ p: [CGPoint]) -> CGPath { let path = CGMutablePath(); path.addLines(between: p); path.closeSubpath(); return path }

func serif(_ size: CGFloat, bold: Bool = true) -> UIFont {
    let f = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
    return f.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? f
}
/// Надпись с обводкой в текущий контекст UIKit; y — базовая линия, align: 0 — слева, 0.5 — по центру, 1 — справа.
func drawText(_ s: String, _ x: CGFloat, _ y: CGFloat, _ font: UIFont, _ color: UIColor, halo: UIColor? = nil, haloWidth: CGFloat = 0, align: CGFloat = 0.5) {
    let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let w = (s as NSString).size(withAttributes: base).width, at = CGPoint(x: x - w * align, y: y - font.ascender)
    if let h = halo {
        UIGraphicsGetCurrentContext()?.setLineJoin(.round)
        (s as NSString).draw(at: at, withAttributes: [.font: font, .strokeColor: h, .foregroundColor: h, .strokeWidth: haloWidth / font.pointSize * 100])
    }
    (s as NSString).draw(at: at, withAttributes: base)
}

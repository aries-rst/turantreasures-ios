import SwiftUI
import UIKit

/// Составные картинки: фишки по размеру клетки, спецфишки, инструменты на поле, силуэт артефакта и осколки.
@MainActor final class Sprites {
    private var cache: [String: UIImage] = [:]
    private func make(_ key: String, _ size: CGFloat, _ paint: (CGContext, CGFloat) -> Void) -> UIImage {
        if let i = cache[key] { return i }
        let i = render(CGSize(width: size, height: size)) { paint($0, size) }
        cache[key] = i
        return i
    }
    private func put(_ i: UIImage, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) { i.draw(in: CGRect(x: x, y: y, width: s, height: s)) }

    /// Готовая картинка, уменьшенная до размера на экране: иначе мелкие фишки «рябят».
    func fitted(_ key: String, _ picture: UIImage, _ size: CGFloat) -> UIImage { make("f\(key):\(size)", size) { _, s in self.put(picture, 0, 0, s) } }

    /// Спецфишка крупнее клетки в 1,2 раза (как картинки *_fx).
    func special(_ tile: Int, _ special: Special, _ cell: CGFloat) -> UIImage {
        make("s\(tile):\(special):\(cell)", cell * 1.2) { g, full in
            if special == .bowl { put(Pics.image("special_bowl"), (full - cell * 0.96) / 2, (full - cell * 0.96) / 2, cell * 0.96); return }
            let picture = Pics.tile(tile)
            g.translateBy(x: full / 2, y: full / 2)
            func disk(_ r: CGFloat) { g.radial(0, 0, cell * r, [.white, .white, rgb(255, 246, 216), rgb(255, 240, 190, 0)], [0, 0.4, 0.88, 1]) }
            if special == .star {
                g.radial(0, 0, cell * 0.6, [rgb(255, 80, 0), rgb(255, 80, 0), rgb(255, 120, 0, 0.85), rgb(255, 150, 0, 0)], [0, 0.5, 0.87, 1])
                put(Pics.image("special_star"), -cell * 0.56, -cell * 0.56, cell * 1.12)
                disk(0.36)
                put(picture, -cell * 0.31, -cell * 0.31, cell * 0.62)
                return
            }
            let box = rounded(CGRect(x: -cell * 0.47, y: -cell * 0.47, width: cell * 0.94, height: cell * 0.94), cell * 0.16)
            g.saveGState(); g.setShadow(offset: .zero, blur: cell * 0.12, color: rgb(255, 157, 0).cgColor); g.fill(box, rgb(29, 15, 82)); g.restoreGState()
            g.linear(box, CGPoint(x: 0, y: -cell / 2), CGPoint(x: 0, y: cell / 2), [rgb(90, 55, 184), rgb(29, 15, 82)])
            g.stroke(box, rgb(255, 211, 77), cell * 0.05)
            disk(0.34)
            put(picture, -cell * 0.3, -cell * 0.3, cell * 0.6)
            if special == .lineV { g.rotate(by: .pi / 2) }
            for side in [1.0, -1.0] as [CGFloat] {
                let arrow = polygonPath([CGPoint(x: side * cell * 0.53, y: 0), CGPoint(x: side * cell * 0.27, y: -cell * 0.27), CGPoint(x: side * cell * 0.27, y: cell * 0.27)])
                g.stroke(arrow, rgb(58, 21, 0), cell * 0.07)
                g.fill(arrow, rgb(255, 225, 77))
            }
        }
    }

    /// Инструмент, лежащий на поле: значок на светящемся медальоне.
    func tool(_ t: Tool, _ cell: CGFloat) -> UIImage {
        make("t\(t):\(cell)", cell) { g, size in
            g.radial(size / 2, size / 2, size / 2, [rgb(160, 255, 220), rgb(160, 255, 220), rgb(60, 220, 170, 0.7), rgb(40, 200, 150, 0)], [0, 0.4, 0.85, 1])
            g.circle(size / 2, size / 2, size * 0.39, rgb(13, 74, 68))
            g.ring(size / 2, size / 2, size * 0.39, rgb(220, 255, 242), size * 0.035)
            put(Pics.tool(t), size * 0.2, size * 0.2, size * 0.6)
        }
    }

    // ---------- артефакт ----------
    private var seedCache: [Int: [CGPoint]] = [:], partCache: [Int: [CGPoint]] = [:]

    /// Центры частей артефакта (0..1): по спирали, снизу вверх.
    func seeds(_ city: Int) -> [CGPoint] {
        if let s = seedCache[city] { return s }
        let n = Levels.cities[city].parts
        let s = (0..<n).map { i -> CGPoint in
            let r = 0.47 * ((Double(i) + 0.5) / Double(n)).squareRoot(), a = Double(i) * 2.39996323
            return CGPoint(x: 0.5 + r * cos(a), y: 0.5 + r * sin(a))
        }.sorted { $0.y > $1.y }
        seedCache[city] = s
        return s
    }
    // Часть артефакта — многоугольник Вороного внутри круга (координаты 0..1).
    private func polygon(_ city: Int, _ part: Int) -> [CGPoint] {
        if let p = partCache[city * 100 + part] { return p }
        let seeds = seeds(city), a = seeds[part]
        var points = (0..<64).map { i -> CGPoint in let t = Double(i) * 2 * .pi / 64; return CGPoint(x: 0.5 + 0.5 * cos(t), y: 0.5 + 0.5 * sin(t)) }
        for (j, b) in seeds.enumerated() where j != part {
            let nx = b.x - a.x, ny = b.y - a.y, limit = (b.x * b.x + b.y * b.y - a.x * a.x - a.y * a.y) / 2
            var out: [CGPoint] = []
            for k in points.indices {
                let p = points[k], q = points[(k + 1) % points.count]
                let dp = p.x * nx + p.y * ny - limit, dq = q.x * nx + q.y * ny - limit
                if dp <= 0 { out.append(p) }
                if dp * dq < 0 { let t = dp / (dp - dq); out.append(CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)) }
            }
            points = out
        }
        partCache[city * 100 + part] = points
        return points
    }
    private func path(_ points: [CGPoint], _ s: CGFloat, _ dx: CGFloat = 0, _ dy: CGFloat = 0) -> CGPath { polygonPath(points.map { CGPoint(x: $0.x * s + dx, y: $0.y * s + dy) }) }

    // Астролябия круглая и заполняет всё поле частей. Остальные артефакты лежат на круглом медальоне.
    private func art(_ look: Int, _ px: CGFloat) -> UIImage {
        make("a\(look):\(px)", px) { g, size in
            if look == 0 { put(Pics.artifact(look), 0, 0, size); return }
            g.saveGState(); g.addEllipse(in: CGRect(x: 0, y: 0, width: size, height: size)); g.clip()
            g.gradient([rgb(61, 120, 184), rgb(15, 36, 80)], nil) { g.drawRadialGradient($0, startCenter: CGPoint(x: size * 0.4, y: size * 0.35), startRadius: 0, endCenter: CGPoint(x: size * 0.4, y: size * 0.35), endRadius: size * 0.65, options: .drawsAfterEndLocation) }
            g.restoreGState()
            g.ring(size / 2, size / 2, size * 0.47, rgb(232, 181, 58), size * 0.018)
            put(Pics.artifact(look), size * 0.1, size * 0.1, size * 0.8)
        }
    }
    /// Силуэт: тёмная тень артефакта, поверх — собранные части.
    func silhouette(_ city: Int, _ size: CGFloat, _ have: Set<Int>) -> UIImage {
        let look = Levels.cities[city].look, full = art(look, size)
        return render(CGSize(width: size, height: size)) { g in
            let shadow = Pics.artifact(look)
            if look == 0 {
                shadow.withTintColor(rgb(5, 10, 28, 0.75)).draw(in: CGRect(x: 0, y: 0, width: size, height: size))
            } else {
                g.circle(size / 2, size / 2, size / 2, rgb(5, 10, 28, 0.8))
                shadow.withTintColor(rgb(49, 69, 110)).draw(in: CGRect(x: size * 0.1, y: size * 0.1, width: size * 0.8, height: size * 0.8))
            }
            for i in seeds(city).indices {
                let part = path(polygon(city, i), size)
                if have.contains(i) { g.saveGState(); g.addPath(part); g.clip(); put(full, 0, 0, size); g.restoreGState() }
                g.stroke(part, rgb(255, 216, 121, 0.45), max(0.5, size / 220))
            }
        }
    }
    /// Картинка осколка: сам фрагмент артефакта в тёмной и светлой кромке.
    func shard(_ city: Int, _ part: Int, _ cell: CGFloat) -> UIImage {
        make("p\(city):\(part):\(cell)", cell) { g, size in
            let points = polygon(city, part), xs = points.map { $0.x }, ys = points.map { $0.y }
            let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
            let s = size * 0.86 / max(x1 - x0, y1 - y0), dx = size / 2 - (x0 + x1) / 2 * s, dy = size / 2 - (y0 + y1) / 2 * s
            let outline = path(points, s, dx, dy)
            g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: size * 0.04), blur: size * 0.09, color: rgb(60, 30, 0, 0.65).cgColor)
            g.stroke(outline, rgb(42, 22, 0), size * 0.09); g.restoreGState()
            g.fill(outline, rgb(22, 48, 94))
            // большую картинку артефакта рисуем сразу на место, без промежуточной
            g.saveGState(); g.addPath(outline); g.clip()
            let look = Levels.cities[city].look
            put(art(look, 320), dx, dy, s)
            g.restoreGState()
            g.stroke(outline, rgb(255, 233, 160), size * 0.035)
        }
    }

    // ---------- лёд ----------
    func iceBack(_ d: CGFloat, _ layers: Int) -> UIImage {
        make("ib\(layers):\(d)", d) { g, d in
            g.linear(rounded(CGRect(x: d * 0.04, y: d * 0.04, width: d * 0.92, height: d * 0.92), d * 0.18), .zero, CGPoint(x: d, y: d), layers > 1 ? [hexc(0xd4f2ff), hexc(0x62bdf2)] : [hexc(0xe6f7ff), hexc(0xacdcf7)])
        }
    }
    /// Ледяная рамка поверх фишки: 2 — целый, 1 — треснувший.
    func iceFront(_ d: CGFloat, _ layers: Int) -> UIImage {
        make("if\(layers):\(d)", d) { g, d in
            func box(_ i: CGFloat) -> CGPath { rounded(CGRect(x: d * i, y: d * i, width: d * (1 - 2 * i), height: d * (1 - 2 * i)), d * 0.18) }
            g.linear(box(0.07).copy(strokingWithWidth: d * (layers > 1 ? 0.11 : 0.06), lineCap: .round, lineJoin: .round, miterLimit: 1), .zero, CGPoint(x: d, y: d), [.white, hexc(0x7fd0ff), hexc(0x1f86d6)], [0, 0.45, 1])
            g.stroke(box(0.025), hexc(0x0b5f9f), d * 0.035)
            func points(_ p: [CGFloat]) -> [CGPoint] { stride(from: 0, to: p.count, by: 2).map { CGPoint(x: d * p[$0] / 100, y: d * p[$0 + 1] / 100) } }
            func line(_ w: CGFloat, _ c: UIColor, _ p: [CGFloat]) { let path = CGMutablePath(); path.addLines(between: points(p)); g.stroke(path, c, d * w / 100) }
            if layers > 1 { // иней по углам и блик
                for corner in [[5, 5, 32, 8, 18, 15, 8, 32], [95, 95, 68, 92, 82, 85, 92, 68]] as [[CGFloat]] {
                    g.fill(polygonPath(points(corner)), .white)
                    g.stroke(polygonPath(points(corner)), hexc(0x2f93dc), d * 0.02)
                }
                line(4.5, rgb(255, 255, 255, 0.95), [66, 14, 82, 16, 85, 31])
            } else { // трещины
                for (w, c) in [(5, hexc(0x0b5f9f)), (2, UIColor.white)] as [(CGFloat, UIColor)] {
                    line(w, c, [6, 30, 22, 38, 19, 52, 30, 60])
                    line(w, c, [94, 62, 76, 66, 72, 80, 60, 94])
                    line(w, c, [62, 6, 66, 20, 80, 24])
                }
            }
        }
    }
    /// Надпись над полем с тёмной обводкой.
    func label(_ text: String, _ size: CGFloat, _ color: UIColor) -> UIImage {
        let key = "l\(text):\(size):\(color.hash)"
        if let i = cache[key] { return i }
        let font = serif(size), w = (text as NSString).size(withAttributes: [.font: font]).width + size * 0.4
        let i = render(CGSize(width: w, height: size * 1.5)) { _ in drawText(text, w / 2, size * 1.1, font, color, halo: rgb(60, 25, 0), haloWidth: size * 0.18) }
        cache[key] = i
        return i
    }
    /// Освободить картинки прошлого уровня.
    func clear() { cache = [:] }
}

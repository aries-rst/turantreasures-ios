import SwiftUI
import UIKit

enum StopState { case done, open, locked }
private func stateColor(_ s: StopState) -> UIColor { switch s { case .done: return rgb(35, 138, 76); case .open: return rgb(242, 165, 22); case .locked: return rgb(125, 119, 108) } }
private let CAMEL = "🐪"

/// Кривая участка пути и точка на ней по доле длины.
struct Road {
    let path: CGPath
    private let points: [CGPoint], lengths: [CGFloat]
    init(_ p: CGPath, _ at: [CGPoint]) {
        path = p; points = at
        var l: [CGFloat] = [0]
        for i in 1..<at.count { l.append(l[i - 1] + hypot(at[i].x - at[i - 1].x, at[i].y - at[i - 1].y)) }
        lengths = l
    }
    func point(_ k: CGFloat) -> CGPoint {
        let want = lengths.last! * min(max(k, 0), 1)
        guard let i = lengths.firstIndex(where: { $0 >= want }), i > 0 else { return k <= 0 ? points[0] : points.last! }
        let t = (want - lengths[i - 1]) / max(lengths[i] - lengths[i - 1], 0.001)
        return CGPoint(x: points[i - 1].x + (points[i].x - points[i - 1].x) * t, y: points[i - 1].y + (points[i].y - points[i - 1].y) * t)
    }
}
/// Точка на отрезке: доля j / n (для кривых — алгоритм де Кастельжо)
private func mix(_ a: CGPoint, _ b: CGPoint, _ j: Int, _ n: Int) -> CGPoint {
    let t = CGFloat(j) / CGFloat(n)
    return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}
private func smooth(_ k: CGFloat) -> CGFloat { k * k * (3 - 2 * k) }
private func pulse(_ ms: Double, _ period: Double) -> CGFloat { 0.5 + 0.5 * sin(ms / period * .pi) }

/// Картинка w×h, вписанная в экран: масштаб и отступы.
struct Fit {
    let scale: CGFloat, x: CGFloat, y: CGFloat
    init(_ size: CGSize, _ w: CGFloat, _ h: CGFloat) { scale = max(0.01, min(size.width / w, size.height / h)); x = (size.width - w * scale) / 2; y = (size.height - h * scale) / 2 }
    func back(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - x) / scale, y: (p.y - y) / scale) }
}

/// Карта из двух готовых слоёв (земля с дорогой и точки с подписями); движутся только кольцо и караван.
@MainActor class LayerMap {
    let w: CGFloat, h: CGFloat
    private(set) var fit: Fit
    private var under: UIImage?, over: UIImage?, key = ""
    init(_ w: CGFloat, _ h: CGFloat) { self.w = w; self.h = h; fit = Fit(CGSize(width: 1, height: 1), w, h) }
    func layers(_ size: CGSize, _ state: String, under a: (CGContext) -> Void, over b: (CGContext) -> Void) {
        fit = Fit(size, w, h)
        let k = "\(size):\(state)"
        if k == key || size.width < 2 || size.height < 2 { return }
        key = k
        let s = CGSize(width: w * fit.scale, height: h * fit.scale)
        under = render(s) { $0.scaleBy(x: fit.scale, y: fit.scale); a($0) }
        over = render(s) { $0.scaleBy(x: fit.scale, y: fit.scale); b($0) }
    }
    func put(_ g: GraphicsContext, _ top: Bool) { if let i = top ? over : under { g.draw(Image(uiImage: i), in: CGRect(x: 0, y: 0, width: w, height: h)) } }
    func mapped(_ g: GraphicsContext) -> GraphicsContext { var c = g; c.translateBy(x: fit.x, y: fit.y); c.scaleBy(x: fit.scale, y: fit.scale); return c }
    /// y — базовая линия верблюда
    func camel(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) { g.draw(Text(verbatim: CAMEL).font(.system(size: size)), at: CGPoint(x: x, y: y + size * 0.21), anchor: .bottom) }
    func ring(_ g: GraphicsContext, _ p: CGPoint, _ r: CGFloat, _ c: UIColor, _ width: CGFloat) { g.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(ink(c)), lineWidth: width) }
}

/// Карта главы: 10 точек уровней и караван.
@MainActor final class ChapterMap: LayerMap {
    private let look: Int, u: CGFloat, stops: [CGPoint], roads: [Road]
    init(_ look: Int) {
        let d = chapterData[look], n = d.path.count / 3
        func at(_ i: Int) -> CGPoint { CGPoint(x: d.path[i * 3], y: d.path[i * 3 + 1]) }
        func isStop(_ i: Int) -> Bool { d.path[i * 3 + 2] == 1 }
        // 9 участков между точками: плавная кривая через все узлы (Катмулл — Ром)
        var out: [Road] = [], path = CGMutablePath(), line: [CGPoint] = []
        for i in 0..<n - 1 {
            let p = at(i), a = at(max(i - 1, 0)), c = at(i + 1), e = at(min(i + 2, n - 1))
            if isStop(i) { path = CGMutablePath(); path.move(to: p); line = [p] }
            let c1 = CGPoint(x: p.x + (c.x - a.x) / 6, y: p.y + (c.y - a.y) / 6)
            let c2 = CGPoint(x: c.x - (e.x - p.x) / 6, y: c.y - (e.y - p.y) / 6)
            path.addCurve(to: c, control1: c1, control2: c2)
            for j in 1...16 { line.append(mix(mix(mix(p, c1, j, 16), mix(c1, c2, j, 16), j, 16), mix(mix(c1, c2, j, 16), mix(c2, c, j, 16), j, 16), j, 16)) }
            if isStop(i + 1) { out.append(Road(path, line)) }
        }
        self.look = look; u = d.w / 100; roads = out; stops = (0..<n).filter(isStop).map(at)
        super.init(d.w, d.h)
    }
    /// states — 10 точек; stars — их звёзды (0–3); at — где караван; from — откуда он идёт (или nil), travel — пройденная доля пути 0..1.
    func draw(_ canvas: GraphicsContext, _ size: CGSize, _ states: [StopState], _ stars: [Int], selected: Int, at: Int, from: Int?, travel: CGFloat, ms: Double) {
        layers(size, "\(states)\(stars)", under: { g in
            Pics.chapterMap(look).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            g.stroke(rounded(CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: u * 0.6, dy: u * 0.6), u * 2), rgb(217, 168, 69), u * 1.2)
            for (i, r) in roads.enumerated() {
                g.stroke(r.path, rgb(255, 244, 205, 0.85), u * 1.7)
                let closed = states[i + 1] == .locked
                g.stroke(r.path, closed ? rgb(122, 100, 64) : rgb(176, 58, 20), u * 0.9, dash: closed ? [u * 1.4, u * 1.6] : [])
            }
        }, over: { g in
            for (n, p) in stops.enumerated() {
                g.circle(p.x, p.y + u * 0.5, u * 4.1, rgb(0, 0, 0, 0.35))
                g.circle(p.x, p.y, u * 3.7, stateColor(states[n]))
                g.ring(p.x, p.y, u * 3.7, states[n] == .locked ? rgb(216, 210, 196) : rgb(255, 246, 208), u * 0.7)
                drawText("\(n + 1)", p.x, p.y + u * 1.4, .systemFont(ofSize: u * 4, weight: .bold), .white)
            }
            for (n, p) in stops.enumerated() where stars[n] > 0 { // звёзды лежат на нижнем краю кружка
                for i in 0..<3 {
                    drawText("★", p.x + CGFloat(i - 1) * u * 3.1, p.y + u * (i == 1 ? 6.1 : 5.5), .systemFont(ofSize: u * 3.8, weight: .bold),
                             i < stars[n] ? rgb(255, 211, 77) : rgb(128, 112, 92), halo: rgb(58, 33, 6), haloWidth: u * 0.9)
                }
            }
        })
        let g = mapped(canvas)
        put(g, false)
        ring(g, stops[selected], u * 5.2 * (0.9 + 0.28 * pulse(ms, 700)), rgb(224, 69, 12), u * 0.9)
        put(g, true)
        var p = stops[at]
        if let f = from, at == f + 1, travel < 1 { p = roads[f].point(smooth(travel)) }
        camel(g, p.x, p.y - u * 5, u * 8)
    }
    /// Номер точки под пальцем (по последней отрисовке).
    func stopAt(_ p: CGPoint) -> Int? {
        let m = fit.back(p)
        func far(_ i: Int) -> CGFloat { hypot(stops[i].x - m.x, stops[i].y - m.y) }
        guard let best = stops.indices.min(by: { far($0) < far($1) }), far(best) <= u * 7.5 else { return nil }
        return best
    }
}

/// x, y — кружок под городом; label — смещение подписи; camel — где стоит караван.
private struct CityPoint { let x, y, labelX, labelY, align, camelX, camelY: CGFloat }
// по облику города
private let cityPoints = [
    CityPoint(x: 718, y: 676, labelX: -12, labelY: -112, align: 0.5, camelX: 70, camelY: 18), CityPoint(x: 475, y: 686, labelX: 0, labelY: 66, align: 0.5, camelX: -68, camelY: 18),
    CityPoint(x: 183, y: 592, labelX: 0, labelY: -128, align: 0.5, camelX: -68, camelY: 18), CityPoint(x: 690, y: 812, labelX: -44, labelY: 16, align: 1, camelX: 70, camelY: 18),
    CityPoint(x: 992, y: 664, labelX: -8, labelY: 66, align: 0.5, camelX: -68, camelY: 14), CityPoint(x: 708, y: 995, labelX: 0, labelY: 66, align: 0.5, camelX: -72, camelY: 18)
]
// участки пути между соседними обликами (изгиб — через опорную точку)
private let bends = [CGPoint(x: 600, y: 740), CGPoint(x: 330, y: 590), CGPoint(x: 400, y: 830), CGPoint(x: 905, y: 810), CGPoint(x: 990, y: 900)]

/// Общая карта шести городов.
@MainActor final class WorldMap: LayerMap {
    private let points = Levels.cities.map { cityPoints[$0.look] }, roads: [Road]
    init() {
        roads = (0..<Levels.cities.count - 1).map { i in
            let la = Levels.cities[i].look, lb = Levels.cities[i + 1].look, p = cityPoints[la], q = cityPoints[lb], b = bends[min(la, lb)]
            let a = CGPoint(x: p.x, y: p.y), c = CGPoint(x: q.x, y: q.y), path = CGMutablePath()
            path.move(to: a); path.addQuadCurve(to: c, control: b)
            return Road(path, (0...32).map { j in mix(mix(a, b, j, 32), mix(b, c, j, 32), j, 32) })
        }
        super.init(1087, 1447)
    }
    /// at — город каравана; from — откуда он едет (или nil), travel — доля пути 0..1.
    func draw(_ canvas: GraphicsContext, _ size: CGSize, _ names: [String], _ states: [StopState], at: Int, from: Int?, travel: CGFloat, ms: Double) {
        layers(size, "\(states)\(names)\(at)", under: { g in
            Pics.image("bg_map").draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            for (i, r) in roads.enumerated() {
                g.stroke(r.path, rgb(255, 244, 205, 0.9), 16)
                let closed = states[i + 1] == .locked
                g.stroke(r.path, closed ? rgb(122, 100, 64) : rgb(176, 58, 20), 7, dash: closed ? [8, 18] : [])
            }
            for (i, p) in points.enumerated() {
                g.circle(p.x, p.y + 4, 36, rgb(0, 0, 0, 0.35))
                g.circle(p.x, p.y, 32, stateColor(states[i]))
                if i != at { g.ring(p.x, p.y, 32, states[i] == .locked ? rgb(216, 210, 196) : rgb(255, 246, 208), 6) }
            }
        }, over: { _ in
            for (i, p) in points.enumerated() {
                let mark = states[i] == .done ? "✓" : states[i] == .locked ? "🔒" : "\(i + 1)"
                drawText(mark, p.x, p.y + 12, .systemFont(ofSize: states[i] == .locked ? 28 : 34, weight: .bold), .white)
                drawText(names[i], p.x + p.labelX, p.y + p.labelY, serif(44), rgb(58, 33, 6), halo: rgb(255, 243, 208), haloWidth: 11, align: p.align)
            }
        })
        let g = mapped(canvas), to = points[at]
        put(g, false)
        ring(g, CGPoint(x: to.x, y: to.y), 32, rgb(194, 65, 12), 10 + 8 * pulse(ms, 1000))
        put(g, true)
        var p = CGPoint(x: to.x, y: to.y), sx = to.camelX, sy = to.camelY
        if let f = from, f != at, travel < 1 {
            let e = smooth(travel), a = points[f]
            p = roads[f].point(e)
            sx = a.camelX + (to.camelX - a.camelX) * e
            sy = a.camelY + (to.camelY - a.camelY) * e
        }
        camel(g, p.x + sx, p.y + sy, 66)
    }
    func cityAt(_ p: CGPoint) -> Int? { let m = fit.back(p); return points.indices.first { hypot(points[$0].x - m.x, points[$0].y - m.y) <= 80 } }
}

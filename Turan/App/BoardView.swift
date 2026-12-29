import SwiftUI

private let GLOW: [UInt32] = [0x2f9bff, 0xf5a623, 0x22c455, 0xc8203c, 0x9b3fe0, 0x2b2b36, 0xb9c6d8, 0x9a5a22, 0x17b8a6, 0xf2cc1c]
private let SPARK = hexc(0xffe07a)

/// Отрисовка поля (из BoardRenderer.kt).
@MainActor final class BoardRenderer {
    private let session: GameSession
    let sprites: Sprites
    private(set) var cell: CGFloat = 0, origin = CGPoint.zero
    private var layer: UIImage?, layerKey = "", run = -1, clip = Path()

    init(_ s: GameSession, _ sprites: Sprites) { session = s; self.sprites = sprites }

    private func layout(_ size: CGSize) {
        let b = session.board
        if run != session.run { run = session.run; sprites.clear(); layerKey = "" }
        cell = max(1, min((size.width - 14) / CGFloat(b.cols), (size.height - 14) / CGFloat(b.rows)).rounded(.down))
        origin = CGPoint(x: ((size.width - cell * CGFloat(b.cols)) / 2).rounded(.down), y: ((size.height - cell * CGFloat(b.rows)) / 2).rounded(.down))
        let key = "\(cell):\(size)"
        if key != layerKey && size.width >= 1 && size.height >= 1 {
            layerKey = key
            layer = buildLayer(size)
            clip = Path(); for p in b.cells { clip.addRect(rect(p)) }
        }
    }
    private func rect(_ p: Pos) -> CGRect { CGRect(x: CGFloat(p.c) * cell, y: CGFloat(p.r) * cell, width: cell, height: cell) }
    private func center(_ p: Pos) -> CGPoint { CGPoint(x: (CGFloat(p.c) + 0.5) * cell, y: (CGFloat(p.r) + 0.5) * cell) }

    func cellAt(_ p: CGPoint) -> Pos? {
        if cell <= 0 { return nil }
        let q = Pos(Int(((p.y - origin.y) / cell).rounded(.down)), Int(((p.x - origin.x) / cell).rounded(.down)))
        return session.board.playable(q) ? q : nil
    }

    // Подложка поля: тень, золотая кромка по форме поля и светлые клетки.
    private func buildLayer(_ size: CGSize) -> UIImage {
        let b = session.board, boxes = b.cells.map(rect)
        return render(size) { g in
            g.translateBy(x: origin.x, y: origin.y)
            func rim(_ e: CGFloat) -> CGPath { let p = CGMutablePath(); for q in boxes { p.addPath(rounded(q.insetBy(dx: -e, dy: -e), e + 4)) }; return p }
            g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: 3), blur: 10, color: rgb(0, 0, 0, 0.6).cgColor); g.fill(rim(6.5), rgb(58, 33, 6)); g.restoreGState()
            g.linear(rim(5), .zero, CGPoint(x: CGFloat(b.cols) * cell, y: CGFloat(b.rows) * cell), [hexc(0xfff0b0), hexc(0xd9a03a), hexc(0xffe08a), hexc(0xa8701a), hexc(0xf6cc62)])
            g.fill(rim(1.8), rgb(90, 56, 8))
            for p in b.cells {
                let q = rect(p), dark = (p.r + p.c) % 2 == 1
                g.linear(CGPath(rect: q, transform: nil), q.origin, CGPoint(x: q.maxX, y: q.maxY), dark ? [hexc(0xe9d8a8), hexc(0xd8c08a)] : [hexc(0xf9eecb), hexc(0xead9a8)])
                g.setFillColor(rgb(255, 255, 255, 0.45).cgColor); g.fill([CGRect(x: q.minX, y: q.minY, width: cell, height: 1)])
                g.setFillColor(rgb(120, 80, 20, 0.18).cgColor); g.fill([CGRect(x: q.minX, y: q.maxY - 1, width: cell, height: 1)])
            }
        }
    }

    private func put(_ g: GraphicsContext, _ i: UIImage, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { g.draw(Image(uiImage: i), in: CGRect(x: x, y: y, width: w, height: h)) }
    private func label(_ g: GraphicsContext, _ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, base: CGFloat, _ color: UIColor, _ alpha: Double) {
        let i = sprites.label(text, base, color), k = size / base
        var c = g; c.opacity = min(max(alpha, 0), 1)
        put(c, i, x - i.size.width * k / 2, y - base * 1.1 * k, i.size.width * k, i.size.height * k)
    }
    private func glint(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        if r <= 0 { return }
        let o = CGPoint(x: x, y: y)
        g.fill(Path { p in
            p.move(to: CGPoint(x: x, y: y - r))
            p.addQuadCurve(to: CGPoint(x: x + r, y: y), control: o); p.addQuadCurve(to: CGPoint(x: x, y: y + r), control: o)
            p.addQuadCurve(to: CGPoint(x: x - r, y: y), control: o); p.addQuadCurve(to: CGPoint(x: x, y: y - r), control: o)
        }, with: .color(color))
    }
    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
    private func flash(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: Double) {
        if r <= 0 { return }
        let colors = Gradient(stops: [.init(color: ink(rgb(255, 255, 255, a)), location: 0), .init(color: ink(rgb(255, 210, 90, a * 0.6)), location: 0.45), .init(color: ink(rgb(255, 180, 60, 0)), location: 1)])
        g.fill(circle(x, y, r), with: .radialGradient(colors, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }
    private func frame(_ g: GraphicsContext, _ p: Pos, _ color: UIColor, _ width: CGFloat) {
        g.stroke(Path(roundedRect: rect(p).insetBy(dx: width / 2, dy: width / 2), cornerRadius: cell * 0.18), with: .color(ink(color)), lineWidth: width)
    }

    func draw(_ canvas: GraphicsContext, _ size: CGSize) {
        layout(size)
        let b = session.board, time = session.clock
        var g = canvas
        if session.shake > 0 { let s = session.shake * 0.5; g.translateBy(x: s * sin(time / 17), y: s * cos(time / 23)) }
        if let l = layer { put(g, l, 0, 0, size.width, size.height) }
        g.translateBy(x: origin.x, y: origin.y)
        let intro = time - session.introStart, tiles = Levels.cities[session.level.city].tiles

        // фишки видны только внутри клеток: новые «выезжают» из-под верхней кромки колонки
        var t = g
        t.clip(to: clip)
        var shine: [TileView] = []
        let hint = session.hint, selected = session.selected
        for v in session.views.sorted(by: { $0.key < $1.key }).map({ $0.value }) {
            var s = v.scale
            if s <= 0.01 { continue }
            func on(_ p: Pos?) -> Bool { p.map { Double($0.r) == v.y && Double($0.c) == v.x } ?? false }
            if on(hint?.0) || on(hint?.1) { s *= 1 + 0.09 * sin(time / 110) }
            let picked = on(selected)
            if picked { s *= 1.08 + 0.04 * sin(time / 130) }
            // свечение: у выбранной фишки и у фишек в момент совпадения
            let glow = v.special == nil && (picked || v.fx) && v.kind >= 0
            if v.shard || v.tool != nil { s *= 1 + 0.04 * sin(time / 260) }
            if v.special != nil { s *= 1 + 0.035 * sin(time / 190 + v.x + v.y) }
            var d = cell * s * (glow || v.special != nil ? 1.2 : 1)
            let img: UIImage
            if v.shard { img = sprites.shard(session.level.city, v.part, cell) }
            else if let tool = v.tool { img = sprites.tool(tool, cell) }
            else if let sp = v.special { img = sprites.special(v.kind >= 0 ? tiles[v.kind] : 0, sp, cell) }
            else if glow { img = sprites.fitted("g\(tiles[v.kind])", Pics.tileGlow(tiles[v.kind]), cell * 1.2) }
            else { img = sprites.fitted("t\(tiles[v.kind])", Pics.tile(tiles[v.kind]), cell) }
            var dy: CGFloat = 0
            if intro < INTRO_MS { // колонки осыпаются сверху одна за другой
                let k = min(max((intro - v.x * 45 - (Double(b.rows) - v.y) * 55) / 420, 0), 1)
                dy = -(1 - k * k) * CGFloat(b.rows + 1) * cell
            }
            let ix = v.x * cell, iy = v.y * cell + dy
            var q = t
            if let top = v.clip { // новая фишка выезжает из-под препятствия
                q.clip(to: Path(CGRect(x: ix - cell, y: CGFloat(top) * cell, width: 3 * cell, height: CGFloat(b.rows) * cell)))
            }
            // приземлившаяся фишка слегка сплющивается
            let since = time - v.landed, squash = since < 190 ? 0.13 * sin(since / 190 * .pi) : 0
            if v.ice > 0 { put(q, sprites.iceBack(cell, v.ice), ix, iy, cell, cell); d *= 0.86 }
            let wide = d * (1 + squash), high = d * (1 - squash)
            put(q, img, ix + (cell - wide) / 2, iy + (cell - d) / 2 + (d - high), wide, high)
            if v.lock {
                let z = cell * min(s, 1.08)
                put(q, sprites.fitted("lock", Pics.image("lock"), cell), ix + (cell - z) / 2, iy + (cell - z) / 2, z, z)
            } else if v.ice > 0 { put(q, sprites.iceFront(cell, v.ice), ix, iy, cell, cell) }
            if v.special != nil || v.shard { shine.append(v) }
        }
        // блики на спецфишках и осколках
        if intro >= INTRO_MS {
            for v in shine {
                let turn = time / 1100 + v.x * 0.37 + v.y * 0.61, phase = turn - turn.rounded(.down)
                if phase > 0.4 { continue }
                let seed = turn.rounded(.down) * 2.4 + v.x
                glint(t, (v.x + 0.5 + 0.3 * cos(seed)) * cell, (v.y + 0.5 + 0.3 * sin(seed)) * cell, cell * 0.2 * sin(phase / 0.4 * .pi), .white)
            }
        }
        goals(g)
        // снятый замок раскрывается и тает
        for x in session.ghosts {
            let z = cell * (1 + 0.35 * (1 - x.life))
            var f = g; f.opacity = min(max(x.life * 1.5, 0), 1)
            put(f, Pics.image("lock_open"), CGFloat(x.c) * cell + (cell - z) / 2, CGFloat(x.r) * cell + (cell - z) / 2, z, z)
        }
        // кольца на месте убранных фишек
        for p in session.pops {
            let color = p.kind >= 0 ? hexc(GLOW[tiles[p.kind]]) : SPARK
            g.stroke(circle(p.x * cell, p.y * cell, cell * (0.25 + 0.45 * (1 - p.life))), with: .color(ink(color).opacity(p.life)), lineWidth: cell * 0.12 * p.life + 0.5)
            if p.life > 0.5 { flash(g, p.x * cell, p.y * cell, cell * 0.55, min(1, (p.life - 0.5) * 1.6)) }
        }
        beams(g)
        if let s = selected { frame(g, s, rgb(194, 65, 12), 3.5) }
        if let h = hint {
            let c = rgb(120, 50, 0, 0.5 + 0.4 * sin(time / 110))
            frame(g, h.0, c, 2.5); frame(g, h.1, c, 2.5)
        }
        if let a = session.actor {
            let turn = a.k < 0.6 ? 50 * (a.k / 0.6) : 50 - 110 * ((a.k - 0.6) / 0.4)
            let picture = Pics.tool(a.tool == .ketmen ? .ketmen : .hammer)
            for p in a.cells {
                var q = g
                q.translateBy(x: (CGFloat(p.c) + 0.8) * cell, y: (CGFloat(p.r) + 0.5) * cell)
                q.rotate(by: .degrees(turn))
                put(q, picture, -cell * 0.7, -cell, cell * 1.2, cell * 1.2)
            }
        }
        for p in session.sparks {
            if p.star { glint(g, p.x * cell, p.y * cell, cell * 0.17 * (0.4 + p.life), ink(rgb(255, 247, 204, p.life))); continue }
            let color = p.kind >= 0 ? hexc(GLOW[tiles[p.kind]]) : p.ice ? rgb(216, 246, 255) : rgb(230, 168, 92)
            g.fill(circle(p.x * cell, p.y * cell, cell * 0.08 * (0.4 + p.life)), with: .color(ink(color).opacity(p.life)))
        }
        for x in session.texts { label(g, x.text, x.x * cell, x.y * cell, cell * x.size, base: cell * x.size, x.white ? .white : SPARK, x.life * 2) }
        if let p = session.banner { // похвала за каскад
            let pop = min(1, (1 - p.life) * 5), base = min(cell * 1.15, CGFloat(b.cols) * cell / 8)
            label(g, S.praise[p.index], CGFloat(b.cols) * cell / 2, CGFloat(b.rows) * cell * 0.42, base * (0.6 + 0.4 * pop + 0.12 * sin(pop * .pi)), base: base, rgb(255, 240, 160), p.life * 3)
        }
    }

    // Золотые стрелки на дне колонок, где ещё есть осколок.
    private func goals(_ g: GraphicsContext) {
        let lift = 2 * sin(session.clock / 200)
        for col in Set(session.board.shardsLeft().map { $0.c }) {
            let x = (CGFloat(col) + 0.5) * cell, y = CGFloat(session.board.spans[col]!.bottom + 1) * cell
            let path = Path(polygonPath([CGPoint(x: x - cell * 0.26, y: y - cell * 0.2 + lift), CGPoint(x: x + cell * 0.26, y: y - cell * 0.2 + lift), CGPoint(x: x, y: y + 3 + lift)]))
            g.fill(path, with: .color(ink(SPARK)))
            g.stroke(path, with: .color(ink(rgb(74, 42, 5))), lineWidth: 1.5)
        }
    }

    private func beams(_ g: GraphicsContext) {
        for b in session.beams {
            let e = b.effect, a = min(max(b.life, 0), 1), at = center(Pos(e.r, e.c))
            switch e.type {
            case .row, .col:
                guard let first = e.cells.first, let last = e.cells.last else { continue }
                let half = cell * (0.12 + 0.3 * a), p = rect(first).union(rect(last))
                let box = e.type == .row ? CGRect(x: p.minX, y: at.y - half, width: p.width, height: 2 * half) : CGRect(x: at.x - half, y: p.minY, width: 2 * half, height: p.height)
                g.fill(Path(roundedRect: box, cornerRadius: half), with: .color(ink(rgb(255, 200, 60, a * 0.75))))
                g.fill(Path(roundedRect: box.insetBy(dx: half * 0.45, dy: half * 0.45), cornerRadius: half * 0.55), with: .color(ink(rgb(255, 255, 240, a))))
            case .blast:
                let r = cell * (CGFloat(e.radius) + 0.7) * (1.1 - 0.6 * a)
                flash(g, at.x, at.y, r, a)
                g.stroke(circle(at.x, at.y, r), with: .color(ink(rgb(255, 160, 30, a))), lineWidth: cell * 0.14 * a + 0.5)
            case .bowl:
                for q in e.cells {
                    let to = center(q)
                    g.stroke(Path { $0.move(to: at); $0.addLine(to: to) }, with: .color(ink(rgb(255, 240, 150, a))), lineWidth: cell * 0.08)
                    flash(g, to.x, to.y, cell * 0.5, a)
                }
            case .all: g.fill(clip, with: .color(ink(rgb(255, 245, 200, a * 0.8))))
            case .hit, .sun: for q in e.cells { let to = center(q); flash(g, to.x, to.y, cell * (1.1 - 0.4 * a), a) }
            }
        }
    }
}

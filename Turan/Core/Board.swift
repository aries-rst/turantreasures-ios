import Foundation

// Логика поля: только данные, без отрисовки. Перенесена из Board.kt Android-версии один в один,
// включая порядок обращений к генератору случайных чисел: Tests сверяет расклады с эталоном Android.

enum Special: Int { case lineH, lineV, star, bowl }
enum Tool: Int, CaseIterable { case hammer, ketmen, hourglass, swap }
enum FxType { case row, col, blast, bowl, all, hit, sun }

struct Pos: Hashable { var r: Int, c: Int; init(_ r: Int, _ c: Int) { self.r = r; self.c = c } }

final class Piece {
    let id: Int, kind: Int
    var special: Special?
    var lock = false
    var ice = 0 // 2 | 1 слоя льда
    var shard = false
    var part = 0
    var tool: Tool?
    init(_ id: Int, _ kind: Int, _ special: Special? = nil) { self.id = id; self.kind = kind; self.special = special }
}

struct Level {
    let city: Int, kinds: Int, shards: Int, finds: Int, time: Int, mask: [[Character]], parts: [Int]
    func has(_ mark: Character) -> Bool { mask.contains { $0.contains(mark) } }
}

struct Span { let top: Int, bottom: Int }
struct Run { let horizontal: Bool, kind: Int, cells: [Pos] }
struct Group {
    let kind: Int
    var cells: [Pos] = [], keys = Set<Pos>(), runs: [Run] = [], maxLen = 0, hasH = false, hasV = false
    var cross: Bool { hasH && hasV }
    mutating func add(_ list: [Pos]) { for p in list where keys.insert(p).inserted { cells.append(p) } }
}
struct Effect { let type: FxType; var r = 0, c = 0, cells: [Pos] = [], radius = 0 }
struct Item { let r: Int, c: Int, piece: Piece }
struct Cracked { let r: Int, c: Int, piece: Piece, ice: Bool, left: Int }
struct Fall { let piece: Piece, c: Int, from: Int, to: Int, spawned: Bool, clip: Int? }

/// Действие игрока для первого шага каскада.
struct Action {
    var prefer: [Pos] = [], hits: [Pos] = [], spent: [Pos] = [], effects: [Effect] = [], converted: [Item] = []
}
struct StepResult {
    let groups: [Group], removed: [Item], cracked: [Cracked], created: [Item], effects: [Effect], shards: [Item], tools: [Item], falls: [Fall]
}

final class Board {
    let rows: Int, cols: Int, kinds: Int, cells: [Pos], spans: [Span?]
    private let rng: () -> Double
    private let marks: [[Character]]
    private var grid: [[Piece?]]
    private let shardTotal: Int
    private var nextId = 1

    init(_ level: Level, _ rng: @escaping () -> Double) {
        self.rng = rng
        rows = level.mask.count; cols = level.mask[0].count; kinds = level.kinds
        marks = level.mask; shardTotal = level.shards
        grid = Array(repeating: Array(repeating: nil, count: level.mask[0].count), count: level.mask.count)
        var list: [Pos] = [], columns: [Span?] = []
        for r in 0..<rows { for c in 0..<cols where level.mask[r][c] != "." { list.append(Pos(r, c)) } }
        for c in 0..<cols {
            let own = list.filter { $0.c == c }
            // в колонке не должно быть внутренних разрывов — иначе падение неоднозначно
            precondition(own.isEmpty || own.last!.r - own.first!.r + 1 == own.count, "Разрыв внутри колонки")
            columns.append(own.isEmpty ? nil : Span(top: own.first!.r, bottom: own.last!.r))
        }
        cells = list; spans = columns
        placeCargo(level.parts, level.finds)
        fill { p in
            switch level.mask[p.r][p.c] { case "L": return (true, 0); case "I": return (false, 2); default: return nil }
        }
    }

    func playable(_ r: Int, _ c: Int) -> Bool { r >= 0 && c >= 0 && r < rows && c < cols && marks[r][c] != "." }
    func playable(_ p: Pos) -> Bool { playable(p.r, p.c) }
    func get(_ r: Int, _ c: Int) -> Piece? { playable(r, c) ? grid[r][c] : nil }
    func get(_ p: Pos) -> Piece? { get(p.r, p.c) }

    /// Осколки и инструменты ставятся на верхние клетки длинных некрайних колонок, по возможности не рядом.
    private func placeCargo(_ parts: [Int], _ finds: Int) {
        let total = shardTotal + finds
        if total == 0 { return }
        var list: [(c: Int, top: Int, key: Double)] = []
        for (c, span) in spans.enumerated() {
            // крайние колонки — самые трудные, туда груз ставится только если больше некуда
            let edge = c == 0 || c == cols - 1 ? 20.0 : 0
            guard let s = span else { continue }
            // в клетку с замком или льдом груз не кладётся
            let mark = marks[s.top][c]
            if mark == "L" || mark == "I" { continue }
            list.append((c, s.top, Double(s.bottom - s.top) + rng() * 2.5 - edge))
        }
        let columns = list.sorted { $0.key > $1.key }
        var chosen: [(c: Int, top: Int, key: Double)] = []
        func take(_ from: [(c: Int, top: Int, key: Double)], _ want: Int) {
            for gap in [2, 1] {
                for col in from {
                    if chosen.count >= want || chosen.contains(where: { $0.c == col.c }) { continue }
                    if chosen.allSatisfy({ abs($0.c - col.c) >= gap }) { chosen.append(col) }
                }
            }
        }
        // сначала осколки — в некрайние колонки, затем всё остальное
        take(columns.filter { $0.c > 0 && $0.c < cols - 1 }, shardTotal)
        take(columns, total)
        precondition(chosen.count >= total, "Некуда положить груз")
        for (i, col) in chosen.enumerated() {
            let p = Piece(newId(), -1)
            if i < shardTotal { p.shard = true; p.part = i < parts.count ? parts[i] : i } else { p.tool = Tool.allCases[int(Tool.allCases.count)] }
            grid[col.top][col.c] = p
        }
    }

    func isShard(_ p: Pos) -> Bool { get(p)?.shard == true }
    func isCargo(_ p: Pos) -> Bool { guard let x = get(p) else { return false }; return x.shard || x.tool != nil }
    func isBlocked(_ r: Int, _ c: Int) -> Bool { guard let x = get(r, c) else { return false }; return x.lock || x.ice > 0 }
    func isBlocked(_ p: Pos) -> Bool { isBlocked(p.r, p.c) }
    func shardsLeft() -> [Pos] { cells.filter(isShard) }

    /// Груз, добравшийся до дна своей колонки.
    private func findDelivered() -> [Pos] { cells.filter { $0.r == spans[$0.c]!.bottom && isCargo($0) } }

    private func int(_ n: Int) -> Int { Int(rng() * Double(n)) }
    private func newId() -> Int { defer { nextId += 1 }; return nextId }
    private func kindAt(_ r: Int, _ c: Int) -> Int { get(r, c)?.kind ?? -1 }

    /// Заполнение: без готовых совпадений и хотя бы с одним ходом.
    /// stateAt — препятствие клетки при старте; при повторном заполнении берётся с лежащих фишек.
    private func fill(_ stateAt: ((Pos) -> (Bool, Int)?)? = nil) {
        let free = cells.filter { !isCargo($0) }
        let states: [(Bool, Int)?] = free.map { p in
            if let f = stateAt { return f(p) }
            return grid[p.r][p.c].map { ($0.lock, $0.ice) }
        }
        for _ in 0..<500 {
            for p in free { grid[p.r][p.c] = nil }
            for (j, p) in free.enumerated() {
                let r = p.r, c = p.c
                var allowed: [Int] = []
                for k in 0..<kinds {
                    let h = kindAt(r, c - 1) == k && kindAt(r, c - 2) == k
                    let v = kindAt(r - 1, c) == k && kindAt(r - 2, c) == k
                    if !h && !v { allowed.append(k) }
                }
                let kind = allowed[int(allowed.count)]
                let x = Piece(newId(), kind)
                if let s = states[j] { x.lock = s.0; x.ice = s.1 }
                grid[r][c] = x
            }
            if findMove() != nil { return }
        }
        fatalError("Не удалось заполнить поле")
    }

    /// Все прямые отрезки из 3 и более одинаковых фишек.
    func findRuns() -> [Run] {
        var runs: [Run] = []
        func scan(_ outer: Int, _ inner: Int, _ horizontal: Bool) {
            for a in 0..<outer {
                var found: [Pos] = [], kind = -1
                for b in 0...inner {
                    let pos = horizontal ? Pos(a, b) : Pos(b, a)
                    let k = b < inner ? kindAt(pos.r, pos.c) : -1
                    if k != kind || k < 0 {
                        if found.count >= 3 { runs.append(Run(horizontal: horizontal, kind: kind, cells: found)) }
                        found = []; kind = k
                    }
                    if k >= 0 { found.append(pos) }
                }
            }
        }
        scan(rows, cols, true)
        scan(cols, rows, false)
        return runs
    }

    /// Пересекающиеся отрезки объединяются в группу (по ней определяется спецфишка: 4, 5, Г и Т).
    func findMatches() -> [Group] {
        var groups: [Group] = []
        for run in findRuns() {
            var group = Group(kind: run.kind), merged: [Group] = []
            for i in groups.indices.reversed() where run.cells.contains(where: { groups[i].keys.contains($0) }) {
                merged.append(groups[i]); groups.remove(at: i)
            }
            group.add(run.cells)
            group.runs.append(run)
            group.maxLen = run.cells.count
            if run.horizontal { group.hasH = true } else { group.hasV = true }
            for g in merged {
                group.add(g.cells)
                group.runs += g.runs
                group.maxLen = max(group.maxLen, g.maxLen)
                group.hasH = group.hasH || g.hasH
                group.hasV = group.hasV || g.hasV
            }
            groups.append(group)
        }
        return groups
    }

    private func hasRunAt(_ p: Pos) -> Bool {
        let kind = kindAt(p.r, p.c)
        if kind < 0 { return false }
        func count(_ dr: Int, _ dc: Int) -> Int {
            var n = 0
            while kindAt(p.r + dr * (n + 1), p.c + dc * (n + 1)) == kind { n += 1 }
            return n
        }
        return count(0, -1) + count(0, 1) >= 2 || count(-1, 0) + count(1, 0) >= 2
    }

    func isAdjacent(_ a: Pos, _ b: Pos) -> Bool { abs(a.r - b.r) + abs(a.c - b.c) == 1 }

    func swap(_ a: Pos, _ b: Pos) {
        let t = grid[a.r][a.c]
        grid[a.r][a.c] = grid[b.r][b.c]
        grid[b.r][b.c] = t
    }

    private func movablePair(_ a: Pos, _ b: Pos) -> Bool { isAdjacent(a, b) && get(a) != nil && get(b) != nil && !isBlocked(a) && !isBlocked(b) }

    private func createsMatch(_ a: Pos, _ b: Pos) -> Bool {
        if !movablePair(a, b) { return false }
        swap(a, b); defer { swap(a, b) }
        return hasRunAt(a) || hasRunAt(b)
    }

    /// Обмен со спецфишкой срабатывает и без комбинации (кроме обмена с грузом).
    func activates(_ a: Pos, _ b: Pos) -> Bool {
        guard let x = get(a), let y = get(b) else { return false }
        if x.shard || x.tool != nil || y.shard || y.tool != nil { return false }
        return x.special != nil || y.special != nil
    }

    func canSwap(_ a: Pos, _ b: Pos) -> Bool { movablePair(a, b) && (activates(a, b) || createsMatch(a, b)) }

    /// Ход игрока: фишка из a тянется в b. Возвращает действие для step() или nil, если ход невозможен.
    func trySwap(_ a: Pos, _ b: Pos) -> Action? {
        if !canSwap(a, b) { return nil }
        let special = activates(a, b)
        swap(a, b)
        var action = Action(prefer: [b, a])
        if special { activate(a, b, &action) }
        return action
    }

    // Фишки уже поменяны местами. Комбинации двух спецфишек действуют из клетки b.
    private func activate(_ a: Pos, _ b: Pos, _ action: inout Action) {
        let x = get(b)!, y = get(a)!
        if let xs = x.special, let ys = y.special {
            if xs == .bowl && ys == .bowl {
                action.spent += [a, b]
                action.hits += plainCells()
                action.effects.append(Effect(type: .all, r: b.r, c: b.c))
            } else if xs == .bowl || ys == .bowl {
                let bowlAt = xs == .bowl ? b : a, other = xs == .bowl ? y : x
                let targets = kindCells(other.kind)
                for p in targets {
                    let piece = get(p)!
                    if piece.special != nil || piece.lock || piece.ice > 0 { continue }
                    piece.special = other.special == .star ? .star : int(2) != 0 ? .lineH : .lineV
                    action.converted.append(Item(r: p.r, c: p.c, piece: piece))
                }
                action.spent.append(bowlAt)
                action.hits += targets
                action.effects.append(Effect(type: .bowl, r: bowlAt.r, c: bowlAt.c, cells: targets))
            } else {
                let stars = (xs == .star ? 1 : 0) + (ys == .star ? 1 : 0)
                action.spent += [a, b]
                if stars == 2 {
                    action.hits += square(b, 2)
                    action.effects.append(Effect(type: .blast, r: b.r, c: b.c, radius: 2))
                } else {
                    for d in -stars...stars {
                        let row = beam(true, b.r + d, b.c), col = beam(false, b.r, b.c + d)
                        action.hits += row
                        action.hits += col
                        if !row.isEmpty { action.effects.append(Effect(type: .row, r: b.r + d, c: b.c, cells: row)) }
                        if !col.isEmpty { action.effects.append(Effect(type: .col, r: b.r, c: b.c + d, cells: col)) }
                    }
                }
            }
            return
        }
        let at = x.special != nil ? b : a, tile = x.special != nil ? y : x
        if get(at)!.special == .bowl {
            let same = kindCells(tile.kind)
            action.spent.append(at)
            action.hits = same
            action.effects.append(Effect(type: .bowl, r: at.r, c: at.c, cells: same))
        } else {
            action.hits.append(at)
        }
    }

    // ---------- клетки под ударом ----------
    private func plainCells() -> [Pos] { cells.filter { get($0) != nil && !isCargo($0) } }
    private func kindCells(_ kind: Int) -> [Pos] { plainCells().filter { get($0)!.kind == kind } }

    /// Луч линии из клетки (r, c) в обе стороны ряда или колонки: доходит до осколка и дальше не идёт.
    private func beam(_ horizontal: Bool, _ r: Int, _ c: Int) -> [Pos] {
        var from = -1, to = Int.max
        let line = cells.filter { horizontal ? $0.r == r : $0.c == c }
        let start = horizontal ? c : r
        func index(_ p: Pos) -> Int { horizontal ? p.c : p.r }
        for p in line where isShard(p) {
            let i = index(p)
            if i <= start { from = max(from, i) }
            if i >= start { to = min(to, i) }
        }
        return line.filter { index($0) > from && index($0) < to }
    }

    private func square(_ at: Pos, _ radius: Int) -> [Pos] { cells.filter { abs($0.r - at.r) <= radius && abs($0.c - at.c) <= radius } }

    /// Срабатывание одной спецфишки. Пиала, задетая взрывом, убирает случайный вид.
    private func blast(_ at: Pos, _ special: Special, _ doomed: Set<Pos>) -> Effect {
        switch special {
        case .lineH: return Effect(type: .row, r: at.r, c: at.c, cells: beam(true, at.r, at.c))
        case .lineV: return Effect(type: .col, r: at.r, c: at.c, cells: beam(false, at.r, at.c))
        case .star: return Effect(type: .blast, r: at.r, c: at.c, cells: square(at, 1), radius: 1)
        case .bowl:
            let alive = plainCells().filter { !doomed.contains($0) && get($0)!.kind >= 0 }
            let hit = alive.isEmpty ? [] : kindCells(get(alive[int(alive.count)])!.kind)
            return Effect(type: .bowl, r: at.r, c: at.c, cells: hit)
        }
    }

    /// Какую спецфишку и куда рождает группа совпадения (nil — никакую).
    private func spawnFor(_ g: Group, _ prefer: [Pos]) -> (at: Pos, kind: Int, special: Special)? {
        let special: Special
        if g.maxLen >= 5 { special = .bowl } else if g.cross { special = .star } else if g.maxLen == 4 { special = g.hasH ? .lineH : .lineV } else { return nil }
        // спецфишка появляется только там, где фишка действительно убирается
        func free(_ p: Pos) -> Bool { !isBlocked(p) }
        var at = prefer.first { g.keys.contains($0) && free($0) }
        if at == nil && g.cross {
            let across = Set(g.runs.filter { $0.horizontal }.flatMap { $0.cells })
            at = g.runs.filter { !$0.horizontal }.flatMap { $0.cells }.first { across.contains($0) && free($0) }
        }
        if at == nil {
            var longest = g.runs[0]
            for run in g.runs where run.cells.count > longest.cells.count { longest = run }
            let middle = longest.cells[(longest.cells.count - 1) / 2]
            at = free(middle) ? middle : g.cells.first(where: free)
        }
        guard let p = at else { return nil }
        return (p, special == .bowl ? -1 : g.kind, special)
    }

    // ---------- инструменты и солнце ----------
    func sunTargets(_ n: Int) -> [Pos] {
        var list = plainCells(), chosen: [Pos] = []
        while chosen.count < n && !list.isEmpty { chosen.append(list.remove(at: int(list.count))) }
        return chosen
    }

    /// Кетмень: по одной фишке под каждым осколком — ближайшая обычная (инструменты на поле он не трогает).
    func cellsUnderShards() -> [Pos] {
        var list: [Pos] = []
        for s in shardsLeft() {
            var r = s.r + 1
            while playable(r, s.c) {
                let p = Pos(r, s.c)
                if get(p) != nil && !isCargo(p) { if !list.contains(p) { list.append(p) }; break }
                r += 1
            }
        }
        return list
    }

    func listMoves() -> [(Pos, Pos)] {
        var moves: [(Pos, Pos)] = []
        for a in cells { for b in [Pos(a.r, a.c + 1), Pos(a.r + 1, a.c)] where playable(b) && canSwap(a, b) { moves.append((a, b)) } }
        return moves
    }
    func findMove() -> (Pos, Pos)? { let m = listMoves(); return m.isEmpty ? nil : m[int(m.count)] }

    /// Один шаг каскада (замок или слой льда за шаг снимается не больше одного раза): убрать совпадения,
    /// клетки под ударом и дошедший груз, уронить фишки, досыпать новые. nil — убирать нечего.
    func step(_ first: Action? = nil) -> StepResult? {
        let action = first ?? Action()
        let groups = findMatches(), delivered = findDelivered()
        if groups.isEmpty && delivered.isEmpty && action.hits.isEmpty && action.spent.isEmpty { return nil }
        var removed: [Item] = [], cracked: [Cracked] = [], doomed = Set<Pos>(), effects = action.effects, queue: [Pos] = []
        let spawns = groups.compactMap { spawnFor($0, action.prefer) }

        func mark(_ p: Pos) -> Piece? {
            guard let x = get(p), !x.shard, x.tool == nil, !doomed.contains(p) else { return nil }
            doomed.insert(p)
            if x.lock || x.ice > 0 { // фишка остаётся, снимается слой препятствия
                let ice = !x.lock
                if x.lock { x.lock = false } else { x.ice -= 1 }
                cracked.append(Cracked(r: p.r, c: p.c, piece: x, ice: ice, left: x.ice))
                return nil
            }
            removed.append(Item(r: p.r, c: p.c, piece: x))
            return x
        }

        for p in action.spent { _ = mark(p) }
        for g in groups { queue += g.cells }
        queue += action.hits
        var i = 0
        while i < queue.count { // цепная реакция спецфишек
            let p = queue[i]; i += 1
            guard let special = mark(p)?.special else { continue }
            let effect = blast(p, special, doomed)
            effects.append(effect)
            queue += effect.cells
        }
        for x in removed { grid[x.r][x.c] = nil }
        let cargo = delivered.map { p -> Item in
            defer { grid[p.r][p.c] = nil }
            return Item(r: p.r, c: p.c, piece: grid[p.r][p.c]!)
        }
        let created = spawns.map { s -> Item in
            let fresh = Piece(newId(), s.kind, s.special)
            grid[s.at.r][s.at.c] = fresh
            return Item(r: s.at.r, c: s.at.c, piece: fresh)
        }
        return StepResult(groups: groups, removed: removed, cracked: cracked, created: created, effects: effects,
                          shards: cargo.filter { $0.piece.shard }, tools: cargo.filter { $0.piece.tool != nil }, falls: collapse())
    }

    // Фишки с препятствием стоят на месте и делят колонку на отрезки. В каждом отрезке фишки падают вниз,
    // а новые появляются у его верхней кромки (под препятствием — «из-под него», clip — эта кромка).
    private func collapse() -> [Fall] {
        var falls: [Fall] = []
        for c in 0..<cols {
            guard let span = spans[c] else { continue }
            var bottom = span.bottom
            for r in stride(from: span.bottom, through: span.top, by: -1) where isBlocked(r, c) {
                collapseSegment(c, r + 1, bottom, true, &falls)
                bottom = r - 1
            }
            collapseSegment(c, span.top, bottom, false, &falls)
        }
        return falls
    }

    private func collapseSegment(_ c: Int, _ top: Int, _ bottom: Int, _ covered: Bool, _ falls: inout [Fall]) {
        var write = bottom
        for r in stride(from: bottom, through: top, by: -1) {
            guard let p = grid[r][c] else { continue }
            if write != r {
                grid[write][c] = p
                grid[r][c] = nil
                falls.append(Fall(piece: p, c: c, from: r, to: write, spawned: false, clip: nil))
            }
            write -= 1
        }
        let missing = write - top + 1
        for s in stride(from: write, through: top, by: -1) {
            let kind = int(kinds)
            let fresh = Piece(newId(), kind)
            grid[s][c] = fresh
            falls.append(Fall(piece: fresh, c: c, from: s - missing, to: s, spawned: true, clip: covered ? top : nil))
        }
    }

    /// Перемешивание (осколки, инструменты и фишки с препятствиями остаются на месте).
    func shuffle() {
        let free = cells.filter { !isCargo($0) && !isBlocked($0) }
        let pieces = free.map { grid[$0.r][$0.c] }
        for _ in 0..<1000 {
            var list = pieces
            for i in stride(from: list.count - 1, through: 1, by: -1) { list.swapAt(i, int(i + 1)) }
            for (i, p) in free.enumerated() { grid[p.r][p.c] = list[i] }
            if findRuns().isEmpty && findMove() != nil { return }
        }
        fill() // из этих фишек расклад не получается — заполняем заново
    }

    /// Подпись расклада — только для проверок.
    func signature() -> String {
        cells.map { p in
            guard let x = get(p) else { return "-" }
            let special = x.special.map { "\($0.rawValue)" } ?? "", tool = x.tool.map { "\($0.rawValue)" } ?? ""
            return "\(x.kind),\(special),\(x.lock ? 1 : 0),\(x.ice),\(x.shard ? "\(x.part)" : ""),\(tool);"
        }.joined()
    }
    #if DEBUG
    /// Для снимков экрана: положить спецфишку.
    func demo(_ p: Pos, _ s: Special) { if let x = get(p), !isCargo(p), !isBlocked(p) { grid[p.r][p.c] = Piece(newId(), s == .bowl ? -1 : x.kind, s) } }
    #endif
}

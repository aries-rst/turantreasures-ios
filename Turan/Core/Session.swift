import Foundation

// Ход уровня: обмен, каскады, спецфишки, солнце, инструменты, осколки, таймер, очки (из GameSession.kt).
// Время подаётся снаружи через tick(), поэтому всё проверяется без экрана.

@MainActor protocol SaveStore: AnyObject {
    var score: Int { get }
    func isDone(_ level: Int) -> Bool
    func toolCount(_ tool: Tool) -> Int
    func useTool(_ tool: Tool) -> Bool
    func addTool(_ tool: Tool)
    func addScore(_ points: Int)
    func complete(_ level: Int)
    func loseLife()
    func keepStars(_ level: Int, _ count: Int)
}

final class TileView {
    let kind: Int, shard: Bool, part: Int, tool: Tool?
    var special: Special?, lock: Bool, ice: Int
    var x: Double, y: Double, scale: Double, fx = false, clip: Int?, landed = -1e9
    var movable: Bool { !shard && tool == nil && !lock && ice == 0 }
    init(_ p: Piece, _ r: Int, _ c: Int, scale: Double = 1) {
        kind = p.kind; shard = p.shard; part = p.part; tool = p.tool; special = p.special; lock = p.lock; ice = p.ice
        x = Double(c); y = Double(r); self.scale = scale
    }
}
struct Spark { var x, y: Double; let vx: Double; var vy: Double; let kind: Int, ice, star: Bool; var life = 1.0 }
struct FloatText { let text: String, x: Double; var y: Double; let size: Double, white: Bool; var life = 1.0 }
struct Ghost { let r, c: Int; var life = 1.0 }
struct Beam { let effect: Effect; var life = 1.0 }
struct Pop { let x, y: Double, kind: Int; var life = 1.0 }
struct Praise { let index: Int; var life = 1.0 }
struct Actor { let tool: Tool, cells: [Pos]; var k = 0.0 }
/// Предмет летит из клетки к силуэту (part) или к кнопке инструмента (tool).
struct Flight { let from: Pos, part: Int, tool: Tool?; var k = 0.0 }

enum NoteKind { case stuck, noMoves, nothingBelow, notThis, sameTiles, shardIn, toolFound, timeAdded }
struct Note: Equatable { let kind: NoteKind, tool: Tool?, id: Int }

/// cityDone — артефакт собран впервые, allDone — впервые собраны все; replay — уровень уже проходили.
struct Won: Equatable { let points, bonus, total: Int, cityDone, allDone, replay: Bool, stars: Int }
enum Overlay: Equatable { case none, paused, timeUp, lost, won(Won) }

let TILE_POINTS = 20, SHARD_POINTS = 500, SECOND_POINTS = 10, BONUS_TIME = 60, HOURGLASS_TIME = 30, SUN_TILES = 8
let THREE_STARS = 0.5, TWO_STARS = 0.25, INTRO_MS = 1300.0
private let HINT_DELAY = 6000.0

/// Звёзды за остаток времени: половина — 3, четверть — 2; с «+60 с» — всегда одна.
func starsFor(_ left: Double, _ time: Int, _ bonusUsed: Bool) -> Int {
    bonusUsed ? 1 : left >= Double(time) * THREE_STARS ? 3 : left >= Double(time) * TWO_STARS ? 2 : 1
}

@MainActor final class GameSession {
    private unowned let save: SaveStore
    private let random: () -> Double
    /// Куда отдавать звуки; число — номер волны каскада.
    var sound: (Sfx, Int) -> Void = { _, _ in }
    /// Без интернета реклама (+60 с) недоступна.
    var online: () -> Bool = { true }

    private(set) var levelIndex = 0, level: Level, board: Board
    private(set) var busy = false, started = false, over = true, paused = true, overlay = Overlay.none
    private(set) var timeLeft = 0.0, sun = 0, aim: Tool?, clock = 0.0, introStart = 0.0, shake = 0.0
    /// Растёт с каждым запуском уровня — по нему экран сбрасывает кэши.
    private(set) var run = 0
    private(set) var note: Note?
    private var noteUntil = 0.0, noteId = 0

    private(set) var views: [Int: TileView] = [:]
    private(set) var selected: Pos?, hint: (Pos, Pos)?
    private(set) var sparks: [Spark] = [], texts: [FloatText] = [], ghosts: [Ghost] = [], beams: [Beam] = [], pops: [Pop] = [], flights: [Flight] = []
    private(set) var banner: Praise?, actor: Actor?
    /// Части артефакта, которые уже видны в силуэте.
    private(set) var shownParts = Set<Int>()

    private var bonusUsed = false, timeUpHeard = false, levelScore = 0
    private var found: [Tool: Int] = [:] // находки уровня: в сохранение попадают только после победы
    private var lastAction = 0.0
    private var job: Task<Void, Never>?

    private final class Tween {
        let duration: Double, update: (Double) -> Void
        var start: Double?, done: CheckedContinuation<Void, Error>?
        init(_ d: Double, _ u: @escaping (Double) -> Void) { duration = d; update = u }
    }
    private var tweens: [Tween] = []

    init(_ save: SaveStore, random: @escaping () -> Double = { Double.random(in: 0..<1) }) {
        self.save = save; self.random = random
        level = Levels.all[0]; board = Board(Levels.all[0], random)
    }

    var score: Int { save.score }
    func toolCount(_ t: Tool) -> Int { save.toolCount(t) + (found[t] ?? 0) }
    func toolEnabled(_ t: Tool) -> Bool { toolCount(t) > 0 && (t != .hourglass || started) }

    private func stopJob() {
        job?.cancel(); job = nil
        let old = tweens; tweens = []
        for t in old { t.done?.resume(throwing: CancellationError()); t.done = nil }
    }

    func start(_ index: Int) {
        stopJob()
        run += 1
        levelIndex = index
        level = Levels.all[index]
        board = Board(level, random)
        busy = false; started = false; over = false; paused = false; bonusUsed = false; timeUpHeard = false
        overlay = .none
        sun = 0; found = [:]; aim = nil
        timeLeft = Double(level.time)
        levelScore = 0
        selected = nil; hint = nil; banner = nil; actor = nil; note = nil; shake = 0
        sparks = []; texts = []; ghosts = []; beams = []; pops = []; flights = []
        // части прошлых уровней города уже собраны
        shownParts = Set(0..<(level.parts.first ?? 0))
        syncViews()
        introStart = clock
        idleReset()
    }
    func leave() { stopJob(); over = true; overlay = .none }
    /// Уход из начатого уровня стоит жизни.
    func forfeit() { if !over && started { save.loseLife() }; leave() }

    private func play(_ s: Sfx, _ arg: Int = 0) { sound(s, arg) }

    // ---------- время ----------
    func tick(_ realMs: Double) {
        if paused { return }
        let d = min(50, realMs)
        clock += d
        if started && !over {
            let second = timeLeft.rounded(.up)
            timeLeft = max(0, timeLeft - min(250, realMs) / 1000)
            if timeLeft.rounded(.up) < second && timeLeft > 0 && timeLeft <= 10 { play(.tick) }
        }
        var finished: [Tween] = []
        for t in tweens {
            let from = t.start ?? clock; t.start = from
            let k = t.duration <= 0 ? 1 : min(1, (clock - from) / t.duration)
            t.update(k)
            if k >= 1 { finished.append(t) }
        }
        if !finished.isEmpty { tweens.removeAll { t in finished.contains { $0 === t } } }
        for i in sparks.indices { sparks[i].life -= d / 450; sparks[i].x += sparks[i].vx * d / 1000; sparks[i].y += sparks[i].vy * d / 1000; sparks[i].vy += 7 * d / 1000 }
        sparks.removeAll { $0.life <= 0 }
        for i in texts.indices { texts[i].life -= d / 800; texts[i].y -= d / 1200 }
        texts.removeAll { $0.life <= 0 }
        for i in ghosts.indices { ghosts[i].life -= d / 600 }
        ghosts.removeAll { $0.life <= 0 }
        for i in beams.indices { beams[i].life -= d / 520 }
        beams.removeAll { $0.life <= 0 }
        for i in pops.indices { pops[i].life -= d / 340 }
        pops.removeAll { $0.life <= 0 }
        for i in flights.indices { flights[i].k += d / 700; if flights[i].k >= 1 && flights[i].tool == nil { shownParts.insert(flights[i].part) } }
        flights.removeAll { $0.k >= 1 }
        if banner != nil { banner!.life -= d / 1100; if banner!.life <= 0 { banner = nil } }
        shake = max(0, shake - d / 40)
        if note != nil && clock > noteUntil { note = nil }
        for t in finished { t.done?.resume(); t.done = nil }
        if started && !over && !busy && timeLeft <= 0 { timeUp() }
        else if !over && !busy && aim == nil && hint == nil && clock - lastAction > HINT_DELAY { hint = board.findMove() }
    }

    private func tween(_ ms: Double, _ update: @escaping (Double) -> Void = { _ in }) async throws {
        try Task.checkCancellation()
        let t = Tween(ms, update)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in t.done = c; tweens.append(t) }
        try Task.checkCancellation()
    }

    private func showNote(_ kind: NoteKind, _ tool: Tool? = nil) {
        noteId += 1
        note = Note(kind: kind, tool: tool, id: noteId)
        noteUntil = clock + 1500
    }
    private func idleReset() { lastAction = clock; hint = nil }
    private func syncViews() {
        views = [:]
        for p in board.cells { if let x = board.get(p) { views[x.id] = TileView(x, p.r, p.c) } }
    }

    // ---------- пауза, конец уровня ----------
    func pause() {
        if over || overlay != .none { return }
        overlay = .paused; paused = true
    }
    func resumeGame() {
        if overlay != .paused { return }
        overlay = .none; paused = false
        idleReset()
    }
    private func timeUp() {
        if !timeUpHeard { play(.timeup) }
        timeUpHeard = true
        if bonusUsed || !online() { lose(); return }
        overlay = .timeUp; paused = true
    }
    /// +60 с, один раз за уровень.
    func acceptBonus() {
        if overlay != .timeUp { return }
        bonusUsed = true
        play(.life)
        timeLeft = Double(BONUS_TIME)
        overlay = .none; paused = false
        idleReset()
    }
    func giveUp() { if overlay == .timeUp { lose() } }
    private func lose() {
        over = true; paused = false
        selected = nil; hint = nil; aim = nil
        levelScore = 0; found = [:]
        save.loseLife()
        play(.lose)
        overlay = .lost
    }
    private func cityDone(_ city: Int) -> Bool { (city * Levels.perCity..<(city + 1) * Levels.perCity).allSatisfy { save.isDone($0) } }
    private func allDone() -> Bool { Levels.cities.indices.allSatisfy { cityDone($0) } }
    private func win() {
        selected = nil; hint = nil; aim = nil
        let bonus = Int(timeLeft) * SECOND_POINTS
        levelScore += bonus
        save.addScore(levelScore) // сразу в сохранение
        for (tool, count) in found { for _ in 0..<count { save.addTool(tool) } }
        found = [:]
        let wasDone = cityDone(level.city), wasAll = allDone(), replay = save.isDone(levelIndex)
        let stars = starsFor(timeLeft, level.time, bonusUsed)
        save.complete(levelIndex)
        save.keepStars(levelIndex, stars)
        shownParts.formUnion(level.parts)
        let finished = !wasDone && cityDone(level.city)
        play(finished ? .artifact : .win)
        overlay = .won(Won(points: levelScore, bonus: bonus, total: save.score, cityDone: finished, allDone: !wasAll && allDone(), replay: replay, stars: stars))
    }

    // ---------- ввод ----------
    private var blocked: Bool { busy || paused || over || (started && timeLeft <= 0) }

    /// Выполняет действие, не принимая новый ввод до его окончания.
    private func act(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        idleReset()
        selected = nil
        job = Task { @MainActor in
            do { try await action(); try Task.checkCancellation() } catch { return }
            self.busy = false
            self.idleReset()
        }
    }

    func swipe(_ a: Pos, _ b: Pos) {
        if blocked || aim != nil { return }
        if board.isBlocked(a) || board.isBlocked(b) { // не двигается
            idleReset(); selected = nil
            showNote(.stuck)
            play(.bad)
            return
        }
        act { [self] in
            play(.swap)
            let good = board.canSwap(a, b)
            if good { started = true } // таймер — с первого хода
            try await animateSwap(a, b)
            if !good {
                play(.bad)
                try await animateSwap(a, b) // обмен без комбинации возвращается
            } else { try await settle(board.trySwap(a, b)) }
        }
    }

    /// Касание клетки. true — свайп от этого касания не нужен.
    func press(_ at: Pos) -> Bool {
        if blocked { return false }
        idleReset()
        if aim != nil { useAim(at); return true }
        let sel = selected
        if let s = sel, board.isAdjacent(s, at) { swipe(s, at); return true }
        if board.isBlocked(at) {
            selected = nil
            showNote(.stuck)
            return false
        }
        selected = sel == at ? nil : at
        if selected != nil { play(.select) }
        return false
    }

    // ---------- каскады ----------
    private func animateSwap(_ a: Pos, _ b: Pos) async throws {
        guard let pa = board.get(a), let pb = board.get(b), let va = views[pa.id], let vb = views[pb.id] else { return }
        // едем из текущего положения вида в чужое
        let ax = va.x, ay = va.y, bx = vb.x, by = vb.y
        try await tween(170) { k in
            let e = k * k * (3 - 2 * k)
            va.x = ax + (bx - ax) * e; va.y = ay + (by - ay) * e
            vb.x = bx + (ax - bx) * e; vb.y = by + (ay - by) * e
        }
    }
    private func settle(_ action: Action?) async throws {
        if let a = action, !a.converted.isEmpty {
            // пиала превращает фишки в спецфишки — показать это до взрыва
            for item in a.converted { views[item.piece.id]?.special = item.piece.special }
            try await tween(450)
        }
        try await cascade(action)
        if board.shardsLeft().isEmpty {
            over = true // таймер останавливается
            try await tween(700)
            win()
            return
        }
        try await ensureMoves()
    }
    private func ensureMoves() async throws {
        if board.findMove() != nil { return }
        showNote(.noMoves)
        try await tween(900)
        play(.shuffle)
        try await tween(260) { [self] k in for v in views.values where v.movable { v.scale = 1 - k } }
        board.shuffle()
        syncViews()
        for v in views.values where v.movable { v.scale = 0 }
        try await tween(320) { [self] k in for v in views.values where v.movable { v.scale = k } }
    }
    private func cascade(_ action: Action?) async throws {
        var depth = 0, first = action
        while let result = board.step(first) {
            first = nil
            if !result.removed.isEmpty || !result.cracked.isEmpty {
                depth += 1
                levelScore += result.removed.count * TILE_POINTS * depth
                if !result.groups.isEmpty && timeLeft > 0 { timeLeft = max(timeLeft, min(Double(level.time), timeLeft + Double(result.groups.count))) }
            }
            let charged = sun >= 100
            for item in result.created { sun = min(100, sun + (item.piece.special == .lineH || item.piece.special == .lineV ? 25 : 40)) }
            if !charged && sun >= 100 { play(.sunready) }
            celebrate(result, depth)
            for e in result.effects { beams.append(Beam(effect: e)) }
            for item in result.shards {
                levelScore += SHARD_POINTS
                views[item.piece.id] = nil
                flights.append(Flight(from: Pos(item.r, item.c), part: item.piece.part, tool: nil))
                showNote(.shardIn)
            }
            for item in result.tools {
                let tool = item.piece.tool!
                found[tool, default: 0] += 1
                views[item.piece.id] = nil
                flights.append(Flight(from: Pos(item.r, item.c), part: 0, tool: tool))
                showNote(.toolFound, tool)
            }
            burst(result.removed)
            crack(result.cracked)
            let gone = result.removed.compactMap { views[$0.piece.id] }
            for v in gone { v.fx = true }
            try await tween(result.effects.isEmpty ? 300 : 420) { k in
                for v in gone { v.scale = k < 0.5 ? 1 + k * 0.3 : 1.15 * (1 - (k - 0.5) / 0.5) }
            }
            for x in result.removed { views[x.piece.id] = nil }
            if !result.created.isEmpty {
                let born = result.created.map { item -> TileView in
                    let v = TileView(item.piece, item.r, item.c, scale: 0); views[item.piece.id] = v; return v
                }
                try await tween(220) { k in for v in born { v.scale = k < 0.7 ? 1.25 * k / 0.7 : 1.25 - 0.25 * (k - 0.7) / 0.3 } }
            }
            try await fall(result.falls)
            try await tween(60)
        }
    }
    private func fall(_ falls: [Fall]) async throws {
        if falls.isEmpty { return }
        let moving = falls.map { f -> (TileView, Fall, Double) in
            let v = views[f.piece.id] ?? TileView(f.piece, f.from, f.c); views[f.piece.id] = v
            v.clip = f.clip
            v.y = Double(f.from)
            return (v, f, 110 + 80 * Double(f.to - f.from).squareRoot())
        }
        let longest = moving.map { $0.2 }.max()!
        var landed = Set<Int>()
        try await tween(longest) { [self] t in
            for (v, f, time) in moving where !landed.contains(f.piece.id) {
                let k = min(1, t * longest / time)
                let bounce = k < 0.82 ? (k / 0.82) * (k / 0.82) : 1 - 0.07 * sin((k - 0.82) / 0.18 * .pi)
                v.y = Double(f.from) + Double(f.to - f.from) * bounce
                if k >= 1 {
                    v.y = Double(f.to); v.clip = nil; v.landed = clock
                    landed.insert(f.piece.id)
                }
            }
        }
    }
    private func celebrate(_ result: StepResult, _ depth: Int) {
        var power = 0.0
        for e in result.effects {
            switch e.type {
            case .all: power = max(power, 10); play(.blast)
            case .blast: power = max(power, 8); play(.blast)
            case .row, .col: power = max(power, 5); play(.line)
            case .bowl: play(.bowl)
            default: break
            }
        }
        if power > 0 { shake = power }
        if !result.groups.isEmpty { play(.match, depth) }
        if result.cracked.contains(where: { $0.ice }) { play(.ice) }
        if result.cracked.contains(where: { !$0.ice }) { play(.lock) }
        if !result.created.isEmpty { play(.born) }
        if !result.shards.isEmpty { play(.shard) }
        if !result.tools.isEmpty { play(.tool) }
        for g in result.groups {
            let p = g.cells[g.cells.count / 2]
            texts.append(FloatText(text: "+\(g.cells.count * TILE_POINTS * depth)", x: Double(p.c) + 0.5, y: Double(p.r) + 0.65, size: 0.42, white: true))
        }
        if depth > 1 && !result.removed.isEmpty {
            let p = result.removed[result.removed.count / 2]
            texts.append(FloatText(text: "×\(depth)", x: Double(p.c) + 0.5, y: Double(p.r) + 0.2, size: 0.8, white: false))
        }
        if let praise = [3: 0, 5: 1, 7: 2][depth], !result.removed.isEmpty {
            banner = Praise(index: praise)
            play(.praise)
        }
    }
    private func spark(_ r: Int, _ c: Int, _ kind: Int, _ low: Double, _ wide: Double, _ up: Double, ice: Bool = false, star: Bool = false) {
        let a = Double.random(in: 0..<2 * .pi), s = low + Double.random(in: 0..<1) * wide
        sparks.append(Spark(x: Double(c) + 0.5, y: Double(r) + 0.5, vx: cos(a) * s, vy: sin(a) * s - up, kind: kind, ice: ice, star: star))
    }
    private func burst(_ removed: [Item]) {
        let count = removed.count > 20 ? 4 : 9
        for item in removed {
            pops.append(Pop(x: Double(item.c) + 0.5, y: Double(item.r) + 0.5, kind: item.piece.kind))
            for i in 0..<count { spark(item.r, item.c, item.piece.kind, 1.2, 3, 1.4, star: i % 3 == 0) }
        }
    }
    // Слой замка или льда снят: вид фишки обновляется, поверх — осколки и угасающий замок.
    private func crack(_ items: [Cracked]) {
        for item in items {
            guard let v = views[item.piece.id] else { continue }
            v.lock = false
            v.ice = item.left
            if !item.ice { ghosts.append(Ghost(r: item.r, c: item.c)) }
            for _ in 0..<8 { spark(item.r, item.c, -1, 1, 2, 1, ice: item.ice) }
        }
    }

    // ---------- инструменты и солнце ----------
    /// Тратит инструмент; с этого момента уровень считается начатым.
    private func spend(_ tool: Tool) -> Bool {
        aim = nil
        selected = nil
        // сначала тратятся находки этого уровня: при проигрыше они всё равно пропадут
        let here = found[tool] ?? 0
        if here > 0 { found[tool] = here - 1 } else if !save.useTool(tool) { return false }
        started = true
        return true
    }
    func pickTool(_ tool: Tool) {
        // часы можно перевернуть и во время каскада — доску они не трогают
        if tool == .hourglass {
            if !paused && !over && started && timeLeft > 0 && toolCount(tool) > 0 {
                let keep = (aim, selected)
                if spend(tool) {
                    timeLeft += Double(HOURGLASS_TIME)
                    play(.hourglass)
                    showNote(.timeAdded)
                }
                if busy { aim = keep.0; selected = keep.1 } else { aim = nil; selected = nil }
            }
            return
        }
        if blocked || toolCount(tool) == 0 { return }
        idleReset()
        if tool == .ketmen { // действует сразу: по фишке под каждым осколком
            aim = nil
            selected = nil
            let cells = board.cellsUnderShards()
            if cells.isEmpty { showNote(.nothingBelow); return }
            if spend(tool) { strike(cells, tool) }
            return
        }
        selected = nil
        aim = aim == tool ? nil : tool
        play(.select)
    }
    // замах молотка или кетменя перед ударом
    private func strike(_ cells: [Pos], _ tool: Tool) {
        act { [self] in
            actor = Actor(tool: tool, cells: cells)
            try await tween(420) { [self] in actor?.k = $0 }
            actor = nil
            play(tool == .ketmen ? .ketmen : .hammer)
            shake = 6
            try await settle(Action(hits: cells, effects: [Effect(type: .hit, cells: cells)]))
        }
    }
    private func useAim(_ at: Pos) {
        guard let tool = aim, let piece = board.get(at) else { return }
        if board.isCargo(at) { showNote(.notThis); return }
        if tool == .hammer {
            if spend(tool) { strike([at], tool) }
        } else if tool == .swap {
            if board.isBlocked(at) { showNote(.stuck); return }
            guard let first = selected else { selected = at; play(.select); return }
            if first == at { selected = nil; return }
            guard let other = board.get(first) else { return }
            if other.kind == piece.kind && other.special == piece.special { showNote(.sameTiles); return }
            if !spend(tool) { return }
            act { [self] in
                play(.born)
                try await tween(180)
                play(.swap)
                try await animateSwap(first, at)
                board.swap(first, at)
                try await settle(Action(prefer: [at, first]))
            }
        }
    }
    func useSun() {
        if blocked || sun < 100 { return }
        aim = nil
        sun = 0
        started = true
        let cells = board.sunTargets(SUN_TILES)
        act { [self] in
            play(.sun)
            try await tween(460 + Double(cells.count) * 35)
            shake = 6
            play(.blast)
            try await settle(Action(hits: cells, effects: [Effect(type: .sun, cells: cells)]))
        }
    }
    #if DEBUG
    // ---------- для снимков экрана ----------
    func demo(time: Double, sun: Int, parts: Int, specials: [(Pos, Special)]) {
        started = true; timeLeft = time; self.sun = sun; shownParts = Set(0..<parts)
        for (p, s) in specials { board.demo(p, s) }
        syncViews()
    }
    func demoWin() { over = true; win() }
    func demoTimeUp() { started = true; timeLeft = 0 }
    #endif
}

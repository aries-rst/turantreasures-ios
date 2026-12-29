import Foundation
// Проверка логики без Mac: swiftc -D DEBUG Turan/Core/*.swift Tests/main.swift && ./main Tests/ref.txt
final class Rng { var s: Int; init(_ s: Int) { self.s = s }; func next() -> Double { s = s * 16807 % 2147483647; return Double(s) / 2147483647 } }
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { bad += 1; print("ОШИБКА:", what) } }

// 1. Партии совпадают с Android шаг в шаг
let want = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n").map(String.init)
for (i, l) in Levels.all.enumerated() {
    var h = 7
    func mix(_ t: String) { for c in t.utf8 { h = (h * 131 + Int(c)) % 1000000007 } }
    let rng = Rng(1000 + i * 77), b = Board(l) { rng.next() }
    mix(b.signature()); var steps = 0, fx = 0, shards = 0, shuffles = 0, moves = 0
    while moves < 150 && !b.shardsLeft().isEmpty {
        guard let m = b.findMove() else { b.shuffle(); shuffles += 1; mix(b.signature()); continue }
        let special = moves % 3 == 0 ? b.listMoves().first { b.activates($0.0, $0.1) } : nil
        var a: Action?
        switch moves % 17 { case 9: a = Action(hits: b.sunTargets(8)); case 13: a = Action(hits: b.cellsUnderShards()); default: let s = special ?? m; a = b.trySwap(s.0, s.1) }
        moves += 1
        while let r = b.step(a) {
            a = nil; steps += 1; fx += r.effects.count; shards += r.shards.count
            mix("\(r.removed.count),\(r.cracked.count),\(r.created.count),\(r.falls.count),\(r.groups.count);"); mix(b.signature())
        }
    }
    let line = "\(i) \(moves) \(steps) \(fx) \(shards) \(shuffles) \(h)"
    check(line == want[i], "уровень \(i + 1): \(line) вместо \(want[i])")
}
print("Сверено с Android уровней:", Levels.all.count)

// 2. Игровая сессия: бот проходит уровни, победа, проигрыш, отмена на середине каскада
@MainActor final class Mem: SaveStore {
    var score = 0, done = Set<Int>(), tools: [Tool: Int] = [:], lives = 3, stars: [Int: Int] = [:]
    func isDone(_ l: Int) -> Bool { done.contains(l) }
    func toolCount(_ t: Tool) -> Int { tools[t] ?? 1 }
    func useTool(_ t: Tool) -> Bool { if toolCount(t) < 1 { return false }; tools[t] = toolCount(t) - 1; return true }
    func addTool(_ t: Tool) { tools[t] = toolCount(t) + 1 }
    func addScore(_ n: Int) { score += n }
    func complete(_ l: Int) { done.insert(l) }
    func loseLife() { lives -= 1 }
    func keepStars(_ l: Int, _ n: Int) { stars[l] = max(n, stars[l] ?? 0) }
}
@MainActor func session() async {
    let save = Mem(), s = GameSession(save), rng = Rng(5)
    var wins = 0
    for i in 0..<60 {
        s.start(i)
        var frames = 0
        while s.overlay == .none && frames < 60000 {
            s.tick(16); frames += 1
            await Task.yield()
            if s.busy || s.over { continue }
            if s.sun >= 100 { s.useSun() } else if frames % 400 == 0 { s.pickTool(Tool.allCases[Int(rng.next() * 4)]); if let c = s.board.cells.randomElement(), s.aim != nil { _ = s.press(c); if let d = s.board.cells.randomElement() { _ = s.press(d) } } }
            else if s.aim != nil { s.pickTool(s.aim!) }
            else if let m = s.board.findMove(), s.clock - s.introStart > INTRO_MS { s.swipe(m.0, m.1) }
            if s.overlay == .timeUp { s.acceptBonus() }
        }
        if s.overlay == .timeUp { s.acceptBonus(); s.giveUp() }
        if case .won(let w) = s.overlay { wins += 1; check(save.isDone(i) && w.points > 0 && (1...3).contains(w.stars), "итог уровня \(i + 1)"); check(s.shownParts.count == s.level.parts.last! + 1, "части артефакта, уровень \(i + 1)") }
        check(frames < 60000, "уровень \(i + 1) завис")
        // виды на экране соответствуют полю
        if case .won = s.overlay { check(s.views.count == s.board.cells.count, "виды фишек: \(s.views.count) из \(s.board.cells.count)") }
    }
    print("Бот выиграл уровней:", wins, "из 60, очки:", save.score)
    check(wins > 20, "слишком мало побед")
    s.start(3); for _ in 0..<100 { s.tick(16) }
    let m = s.board.findMove()!; s.swipe(m.0, m.1); for _ in 0..<5 { s.tick(16); await Task.yield() }
    let before = save.lives; s.forfeit(); check(save.lives == before - 1, "жизнь за выход из начатого уровня")
    s.start(4); for _ in 0..<200 { s.tick(16); await Task.yield() }
    check(!s.busy && !s.over && s.overlay == .none, "новый уровень после отмены")
    let l = Lives(count: 1, nextAt: 1000).refreshed(1000 + LIFE_PERIOD); check(l == Lives(count: 3, nextAt: 0), "жизни восстановились")
    for g in Lang.allCases { S.lang = g; for t in Tip.allCases { check(!S.tipText(t).isEmpty, "текст") }; check(S.info.count == 6 && S.story.count == 6 && S.doneText.count == 6, "тексты городов") }
}
await session()
print(bad == 0 ? "ВСЁ В ПОРЯДКЕ" : "ошибок: \(bad)")
exit(bad == 0 ? 0 : 1)

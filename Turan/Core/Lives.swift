import Foundation

// Жизни: 3 штуки, +1 каждые 30 минут, в том числе пока игра закрыта. Время — в миллисекундах.
let MAX_LIVES = 3
let LIFE_PERIOD: Double = 30 * 60 * 1000
let LIFE_PRICE = 5000

/// count — жизни сейчас; nextAt — когда добавится следующая, 0 — восстанавливать нечего.
struct Lives: Equatable {
    let count: Int, nextAt: Double
    func refreshed(_ now: Double) -> Lives {
        var n = min(max(count, 0), MAX_LIVES)
        if n >= MAX_LIVES { return Lives(count: MAX_LIVES, nextAt: 0) }
        // часы перевели назад — ждать не дольше одного периода
        var next = nextAt <= 0 || nextAt > now + LIFE_PERIOD ? now + LIFE_PERIOD : nextAt
        while n < MAX_LIVES && now >= next { n += 1; next += LIFE_PERIOD }
        return Lives(count: n, nextAt: n >= MAX_LIVES ? 0 : next)
    }
    func changed(_ delta: Int, _ now: Double) -> Lives {
        let current = refreshed(now)
        return Lives(count: min(max(current.count + delta, 0), MAX_LIVES), nextAt: current.nextAt).refreshed(now)
    }
}

/// Звуки игры: файлы sfx_<имя>.wav
enum Sfx: String, CaseIterable {
    case click, select, swap, bad, match, born, line, blast, bowl, ice, lock, shard, tool, hammer, ketmen, hourglass
    case sunready, sun, shuffle, praise, tick, timeup, life, win, lose, artifact
}

/// Подсказки новичку: каждая показывается один раз, когда игрок впервые встречает то, о чём она.
enum Tip: String, CaseIterable {
    case start, tools, special, sun, lock, ice

    @MainActor static func next(_ s: GameSession, seen: (Tip) -> Bool) -> Tip? {
        if s.busy || s.over || s.paused || s.aim != nil { return nil }
        if s.clock - s.introStart < INTRO_MS { return nil } // фишки ещё выезжают
        return allCases.first { !seen($0) && fits($0, s) }
    }
    @MainActor private static func fits(_ tip: Tip, _ s: GameSession) -> Bool {
        switch tip {
        case .start: return s.levelIndex == 0 && !s.started
        case .tools: return s.levelIndex == 1 && !s.started
        case .special: return s.board.cells.contains { s.board.get($0)?.special != nil }
        case .sun: return s.sun >= 100
        case .lock: return s.level.has("L")
        case .ice: return s.level.has("I")
        }
    }
}

import SwiftUI

/// Открывает нужный экран для снимков в сборке на GitHub: запуск с "-shot game_ru". Только отладочные сборки.
@MainActor enum Shots {
    #if DEBUG
    private static let name = UserDefaults.standard.string(forKey: "shot")
    #else
    private static let name: String? = nil
    #endif
    static var active: Bool { name != nil }
    /// "game6_ru_b": вместо баннера серая полоса — проверить раскладку с рекламой
    static var bar: Bool { name?.hasSuffix("_b") ?? false }
    static func run(_ app: App) {
        #if DEBUG
        guard let x = name?.split(separator: "_").map(String.init), x.count >= 2 else { return }
        let save = app.save, kind = x[0]
        save.wipe()
        app.audio.soundOn = false; app.audio.musicOn = false
        let lang = Lang(rawValue: x[1]) ?? .en
        func done(_ n: Int) { for i in 0..<n { save.complete(i); save.keepStars(i, [3, 3, 2, 3, 1, 3, 2, 3, 3, 2][i % 10]) }; for c in 0...min(n / 10, 5) { _ = save.firstVisit(c) } }
        if kind == "lang" { return }
        app.pick(lang)
        /// Уровень n с наполовину собранным артефактом и спецфишками; sec — сколько идёт партия
        func game(_ n: Int, sun: Int = 75, _ then: @escaping () -> Void = {}) {
            done(n); save.demoScore(48260 + n * 5130)
            app.play(n)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                let s = app.session, l = s.level
                var free = s.board.cells.filter { $0.r > 1 && !s.board.isCargo($0) && !s.board.isBlocked($0) }
                var put: [(Pos, Special)] = []
                for k in [Special.star, .lineH, .bowl, .lineV] where !free.isEmpty { put.append((free.remove(at: free.count * (put.count * 2 + 1) / 9), k)) }
                s.demo(time: Double(l.time) * 0.72, sun: sun, parts: l.parts[0], specials: put)
                then()
            }
        }
        switch kind {
        case "splash": break
        case "world": done(27); app.world()
        case "road": done(20); app.world(from: 1)
        case "map1": done(6); save.demoScore(31250); app.chapter(0)
        case "map2": done(14); save.demoScore(86240); app.chapter(1)
        case "map3": done(27); save.demoScore(164300); app.chapter(2)
        case "map4": done(35); save.demoScore(214300); app.chapter(3)
        case "map5": done(44); save.demoScore(314300); app.chapter(4)
        case "map6": done(57); save.demoScore(414300); app.chapter(5)
        case "intro": app.chapter(0)
        case "first": for c in 0..<6 { _ = save.firstVisit(c) }; app.play(0)
        case "tip": for c in 0..<6 { _ = save.firstVisit(c) }; app.play(0); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { app.game.demoTip(.start) }
        case "tip2": done(1); app.play(1); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { app.game.demoTip(.tools) }
        case "game1": game(7)
        case "game2": game(15)
        case "game3": game(24, sun: 100)
        case "game4": game(33)
        case "game5": game(46)
        case "game6": game(58, sun: 100)
        case "blast": game(58, sun: 100) { app.session.useSun() }
        case "win": game(12) { app.session.demoWin() }
        case "city": game(19) { app.session.demoWin() }
        case "timeup": game(8) { app.session.demoTimeUp() }
        case "pause": game(8) { app.session.pause() }
        case "lives": done(12); save.loseLife(); save.loseLife(); save.demoScore(7200); app.chapter(1); app.asking = Asking(level: 12)
        case "settings": done(12); app.world(); app.settings = true
        case "premium": done(12); app.world(); app.premiumOpen = true
        case "reward": done(60); app.reward()
        default: break
        }
        #endif
    }
}

import QuartzCore
import SwiftUI

/// Всё, что показывают панели: экран перестраивается, только когда это меняется.
struct Hud: Equatable {
    var run = 0, level = 0, score = 0, seconds = 0, fraction = 0, started = false, aim: Tool?, sun = 0
    var counts = [0, 0, 0, 0], enabled = [false, false, false, false], parts = Set<Int>()
    var note: Note?, overlay = Overlay.none, over = true, lives = 3, nextLife = 0
    @MainActor static func of(_ s: GameSession, _ save: Save) -> Hud {
        Hud(run: s.run, level: s.levelIndex, score: s.score, seconds: Int(s.timeLeft.rounded(.up)), fraction: min(max(Int(1000 * s.timeLeft / Double(s.level.time)), 0), 1000),
            started: s.started, aim: s.aim, sun: s.sun, counts: Tool.allCases.map(s.toolCount), enabled: Tool.allCases.map(s.toolEnabled), parts: s.shownParts,
            note: s.note, overlay: s.overlay, over: s.over, lives: save.lives, nextLife: save.nextLifeIn())
    }
}
/// Меняется каждый кадр: по нему перерисовываются поле и летящие осколки, но не панели.
@MainActor final class Frame: ObservableObject { @Published var n = 0 }

/// Часы игрового экрана.
@MainActor final class GameCtl: ObservableObject {
    private unowned let app: App
    let renderer: BoardRenderer, frame = Frame()
    @Published private(set) var hud = Hud()
    /// Окно «Громкость»: время стоит, а мелодия продолжает играть, чтобы было что настраивать
    @Published var volume = false { didSet { tune() } }
    /// Подсказка новичку: пока она открыта, время стоит
    @Published private(set) var tip: Tip?
    /// Места на экране — для полёта осколков и находок
    var boardAt = CGPoint.zero, silhouetteAt = CGRect.zero, toolsAt: [Tool: CGRect] = [:]
    private var link: CADisplayLink?, last = 0.0

    init(_ app: App) { self.app = app; renderer = BoardRenderer(app.session, app.sprites) }

    func start() {
        volume = false; tip = nil
        hud = Hud.of(app.session, app.save); tune()
        if link != nil { return }
        last = 0
        let l = CADisplayLink(target: Ticker { [weak self] t in MainActor.assumeIsolated { self?.step(t) } }, selector: #selector(Ticker.go(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }
    func stop() {
        link?.invalidate(); link = nil
        volume = false; tip = nil
        app.audio.music(nil)
    }
    private func step(_ t: Double) {
        let s = app.session
        if last != 0 && !volume && tip == nil { s.tick((t - last) * 1000) }
        if !volume && tip == nil && !Shots.active, let next = Tip.next(s, seen: app.save.tipSeen) { tip = next }
        last = t
        let now = Hud.of(s, app.save)
        if now != hud { hud = now; tune() }
        frame.n &+= 1
    }
    /// Мелодия звучит только во время уровня, в окнах — тишина.
    private func tune() {
        if link == nil && !volume && hud.over { return }
        let playing = hud.overlay == .none && !hud.over
        app.audio.music(playing || volume ? Levels.cities[app.session.level.city].look : nil)
    }
    func closeTip() { if let t = tip { app.save.markTip(t); tip = nil } }
    #if DEBUG
    func demoTip(_ t: Tip) { tip = t }
    #endif
}
private final class Ticker: NSObject {
    let f: (Double) -> Void
    init(_ f: @escaping (Double) -> Void) { self.f = f }
    @objc func go(_ l: CADisplayLink) { f(l.timestamp) }
}

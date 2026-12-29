import Foundation

/// Сохранение: очки, пройденные уровни, запас инструментов, жизни, вступления городов, звук, язык.
@MainActor final class Save: SaveStore {
    private let u: UserDefaults
    init(_ defaults: UserDefaults = .standard) { u = defaults }

    private func int(_ k: String, _ d: Int) -> Int { u.object(forKey: k) == nil ? d : u.integer(forKey: k) }
    private func bool(_ k: String, _ d: Bool) -> Bool { u.object(forKey: k) == nil ? d : u.bool(forKey: k) }
    private func levels(_ city: Int) -> Range<Int> { city * Levels.perCity..<(city + 1) * Levels.perCity }

    var score: Int { int("score", 0) }
    func isDone(_ level: Int) -> Bool { u.bool(forKey: "done_\(level)") }
    func toolCount(_ tool: Tool) -> Int { int("tool_\(tool.rawValue)", 1) }
    func useTool(_ tool: Tool) -> Bool {
        let n = toolCount(tool)
        if n <= 0 { return false }
        u.set(n - 1, forKey: "tool_\(tool.rawValue)"); return true
    }
    func addTool(_ tool: Tool) { u.set(toolCount(tool) + 1, forKey: "tool_\(tool.rawValue)") }
    func addScore(_ points: Int) { u.set(score + points, forKey: "score") }
    func complete(_ level: Int) { u.set(true, forKey: "done_\(level)") }

    /// Лучший результат уровня, 0–3.
    func stars(_ level: Int) -> Int { int("stars_\(level)", isDone(level) ? 1 : 0) }
    func keepStars(_ level: Int, _ count: Int) { if count > stars(level) { u.set(count, forKey: "stars_\(level)") } }
    func cityStars(_ city: Int) -> Int { levels(city).reduce(0) { $0 + stars($1) } }

    func tipSeen(_ t: Tip) -> Bool { u.bool(forKey: "tip_\(t.rawValue)") }
    func markTip(_ t: Tip) { u.set(true, forKey: "tip_\(t.rawValue)") }
    var reviewAsked: Bool { get { u.bool(forKey: "review_asked") } set { u.set(newValue, forKey: "review_asked") } }

    /// Первый непройденный уровень по порядку пути (или последний).
    func nextLevel() -> Int { Levels.all.indices.first { !isDone($0) } ?? Levels.all.count - 1 }
    func isOpen(_ level: Int) -> Bool { isDone(level) || level <= nextLevel() }
    func isCityOpen(_ city: Int) -> Bool { city <= nextLevel() / Levels.perCity }
    func cityDone(_ city: Int) -> Bool { levels(city).allSatisfy { isDone($0) } }
    func allDone() -> Bool { Levels.cities.indices.allSatisfy { cityDone($0) } }
    /// Сколько частей артефакта города уже собрано.
    func partsDone(_ city: Int) -> Int { levels(city).filter { isDone($0) }.reduce(0) { $0 + Levels.all[$1].parts.count } }

    // ---------- жизни ----------
    private var now: Double { Date().timeIntervalSince1970 * 1000 }
    private func stored() -> Lives { Lives(count: int("lives", MAX_LIVES), nextAt: u.double(forKey: "next_life")) }
    @discardableResult private func keep(_ v: Lives) -> Lives {
        if v != stored() { u.set(v.count, forKey: "lives"); u.set(v.nextAt, forKey: "next_life") }
        return v
    }
    var lives: Int { keep(stored().refreshed(now)).count }
    /// Секунды до следующей жизни; 0 — все на месте.
    func nextLifeIn() -> Int {
        let v = keep(stored().refreshed(now))
        return v.nextAt == 0 ? 0 : Int((max(0, v.nextAt - now) / 1000).rounded(.up))
    }
    func loseLife() { keep(stored().changed(-1, now)) }
    func addLife() { keep(stored().changed(1, now)) }
    func buyLife() -> Bool {
        if lives >= MAX_LIVES || score < LIFE_PRICE { return false }
        addScore(-LIFE_PRICE); addLife(); return true
    }

    // ---------- прочее ----------
    /// true — вступление города ещё не показывали (и теперь оно отмечено).
    func firstVisit(_ city: Int) -> Bool {
        if u.bool(forKey: "seen_\(city)") { return false }
        u.set(true, forKey: "seen_\(city)"); return true
    }
    var soundOn: Bool { get { bool("sound", true) } set { u.set(newValue, forKey: "sound") } }
    var musicOn: Bool { get { bool("music", true) } set { u.set(newValue, forKey: "music") } }
    var vibration: Bool { get { bool("vibration", true) } set { u.set(newValue, forKey: "vibration") } }
    var soundVolume: Double { get { u.object(forKey: "sound_volume") == nil ? 1 : u.double(forKey: "sound_volume") } set { u.set(newValue, forKey: "sound_volume") } }
    var musicVolume: Double { get { u.object(forKey: "music_volume") == nil ? 1 : u.double(forKey: "music_volume") } set { u.set(newValue, forKey: "music_volume") } }
    var language: Lang? { get { u.string(forKey: "lang").flatMap(Lang.init) } set { u.set(newValue?.rawValue, forKey: "lang") } }
    #if DEBUG
    func wipe() { for k in u.dictionaryRepresentation().keys where k != "shot" { u.removeObject(forKey: k) } }
    func demoScore(_ n: Int) { u.set(n, forKey: "score") }
    #endif
}

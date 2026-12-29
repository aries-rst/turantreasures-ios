import StoreKit
import SwiftUI

enum Page: Equatable {
    case splash, language
    /// from — караван переезжает из этого города в следующий.
    case world(from: Int?)
    /// movedFrom — только что пройденный уровень главы (0–9).
    case chapter(Int, movedFrom: Int?)
    case intro(Int), reward, game
}
/// Окно жизней; level — какой уровень хотели начать (nil — открыто с карты).
struct Asking: Equatable { let level: Int? }

@MainActor final class App: ObservableObject {
    static let SITE = "https://arestilabs.com"
    let save = Save(), audio = GameAudio(), haptics = Haptics(), sprites = Sprites(), session: GameSession
    private(set) var premium: Premium!
    private(set) var game: GameCtl!
    @Published private(set) var page = Page.splash
    @Published var settings = false { didSet { tune() } }
    @Published var asking: Asking?
    @Published var premiumOpen = false
    @Published private(set) var toastText: String?
    private(set) var firstLanguage: Bool

    init() {
        session = GameSession(save)
        firstLanguage = save.language == nil
        S.lang = save.language ?? Lang.forDevice(String((Locale.preferredLanguages.first ?? "en").prefix(2)))
        haptics.on = save.vibration
        audio.soundOn = save.soundOn; audio.musicOn = save.musicOn
        audio.soundVolume = save.soundVolume; audio.musicVolume = save.musicVolume
        premium = Premium(self)
        game = GameCtl(self)
        session.sound = { [unowned self] s, n in audio.play(s, n); haptics.play(s) }
        // с Premium +60 с положены и без интернета
        session.online = { [unowned self] in premium.owned || Net.online }
    }
    func changed() { objectWillChange.send() }
    func toast(_ s: String) {
        toastText = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if self.toastText == s { self.toastText = nil } }
    }
    func click() { audio.play(.click) }

    // ---------- переходы ----------
    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if self.page != .splash { return }
            if self.firstLanguage { self.page = .language } else { self.begin() }
        }
    }
    /// После заставки игра открывается на карте главы; в первый раз — со вступления.
    private func begin() { chapter(save.nextLevel() / Levels.perCity) }
    func pick(_ l: Lang) { S.lang = l; save.language = l; changed(); if page == .language { begin() } }

    func chapter(_ city: Int, movedFrom: Int? = nil) {
        session.leave(); game.stop()
        Pics.freeBig(keep: Levels.cities[city].look)
        page = save.firstVisit(city) ? .intro(city) : .chapter(city, movedFrom: movedFrom)
    }
    func intro(_ city: Int) { page = .intro(city) }
    func leaveIntro(_ city: Int) { page = .chapter(city, movedFrom: nil) }
    func world(from: Int? = nil) { session.leave(); game.stop(); page = .world(from: from) }
    func reward() { session.leave(); game.stop(); page = .reward; audio.play(.artifact) }
    func play(_ level: Int) {
        if save.lives < 1 {
            chapter(level / Levels.perCity)
            asking = Asking(level: level)
            return
        }
        asking = nil
        session.start(level)
        page = .game
        game.start()
    }
    /// На карте тихо, но пока открыты настройки, играет мелодия — чтобы подобрать громкость.
    private func tune() { audio.music(settings ? Levels.cities[save.nextLevel() / Levels.perCity].look : nil) }

    // ---------- звук ----------
    func toggleSound() { audio.soundOn.toggle(); save.soundOn = audio.soundOn; changed() }
    func toggleMusic() { audio.musicOn.toggle(); save.musicOn = audio.musicOn; changed() }
    func toggleVibration() { haptics.on.toggle(); save.vibration = haptics.on; if haptics.on { haptics.test() }; changed() }
    func setVolume(sound: Double? = nil, music: Double? = nil) {
        if let v = sound { audio.soundVolume = v; save.soundVolume = v }
        if let v = music { audio.musicVolume = v; save.musicVolume = v }
        changed()
    }

    func front(_ v: Bool) { audio.front(v); if !v { session.pause() } }
    func open(_ page: String = "") { if let u = URL(string: App.SITE + page) { UIApplication.shared.open(u) } }

    /// Просьба об оценке — один раз, после первого собранного артефакта; показывать ли окно, решает Apple.
    func askReview() {
        if save.reviewAsked || Shots.active { return }
        guard case .won = session.overlay, page == .game,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) else { return }
        save.reviewAsked = true
        AppStore.requestReview(in: scene)
    }
    var bannerHere: Bool {
        if !AdManager.showsBanner { return false }
        switch page { case .world, .chapter, .game: return true; default: return false }
    }
}

@main
struct TuranApp: SwiftUI.App {
    @StateObject private var app = App()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Root(app: app).preferredColorScheme(.dark).statusBarHidden(true).dynamicTypeSize(.large)
                .onAppear { Net.start(); app.premium.start(); app.front(true); app.start(); AdManager.start(app); Shots.run(app) }
        }.onChange(of: phase) { p in if p == .active { app.front(true); AdManager.start(app) } else { app.front(false) } }
    }
}

struct Root: View {
    @ObservedObject var app: App
    var body: some View {
        ZStack {
            Pal.night.ignoresSafeArea()
            // баннер — на картах и на поле, внизу; окна ложатся поверх экрана над ним
            VStack(spacing: 0) {
                ZStack {
                    screen
                    if app.settings { SettingsDialog(app: app) }
                    if let a = app.asking { LivesDialog(app: app, level: a.level) }
                    if app.premiumOpen { PremiumDialog(app: app) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if app.bannerHere { AdBanner() } else if Shots.bar { Color.gray.frame(height: 50).padding(.top, 6) }
            }
            if let t = app.toastText {
                Txt(t, 16, .white, .bold).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 11)
                    .background(Capsule().fill(Color.black.opacity(0.88))).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 80).allowsHitTesting(false)
            }
        }
    }
    @ViewBuilder private var screen: some View {
        switch app.page {
        case .splash: SplashScreen()
        case .language: LanguageScreen(app: app)
        case .world(let from): WorldScreen(app: app, from: from).id(from ?? -1)
        case .chapter(let city, let moved): ChapterScreen(app: app, city: city, movedFrom: moved).id("\(city):\(moved ?? -1)")
        case .intro(let city): IntroScreen(app: app, city: city)
        case .reward: RewardScreen(app: app)
        case .game: GameScreen(app: app, ctl: app.game)
        }
    }
}

import SwiftUI

// Экраны вне уровня: заставка, язык, общая карта, карта главы, вступление города, финал, окна жизней, настроек и Premium.

struct SplashScreen: View {
    var body: some View {
        ZStack {
            Backdrop(look: 0)
            // затемнение сверху и снизу, чтобы надписи читались
            LinearGradient(stops: [.init(color: Pal.night.opacity(0.9), location: 0), .init(color: Pal.night.opacity(0.2), location: 0.38), .init(color: Pal.night.opacity(0), location: 0.75), .init(color: Pal.night.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 10) {
                Title(S.TITLE, 34).multilineTextAlignment(.center)
                Txt(S.SUBTITLE, 16).multilineTextAlignment(.center)
                Spacer()
                Txt("ARESTI Labs", 18, Pal.gold, .bold).kerning(2)
            }.padding(.horizontal, 20).padding(.top, 56).padding(.bottom, 24)
        }
    }
}
private struct LanguageButtons: View {
    @ObservedObject var app: App
    var row = false
    var body: some View { if row { HStack(spacing: 6) { list } } else { list } }
    private var list: some View { ForEach(Lang.allCases, id: \.self) { l in GoldButton(l.title, icon: l == S.lang ? "checkmark" : nil, lines: row ? 1 : nil) { app.pick(l) } } }
}
struct LanguageScreen: View {
    @ObservedObject var app: App
    var body: some View { ZStack { Backdrop(look: 0); GameDialog(app, "Язык · Til · Language") { LanguageButtons(app: app) } } }
}

private struct Page2<V: View>: View {
    let app: App, content: V
    init(_ app: App, @ViewBuilder _ c: () -> V) { self.app = app; content = c() }
    var body: some View { VStack(spacing: 6) { content }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity).environmentObject(Clicks { app.click() }) }
}

/// Общая карта. from — караван переезжает из этого города в следующий.
struct WorldScreen: View {
    @ObservedObject var app: App
    let from: Int?
    @State private var map = WorldMap()
    @State private var start = Date()
    var body: some View {
        let save = app.save, current = save.nextLevel() / Levels.perCity, at = from.map { $0 + 1 } ?? current
        let states = Levels.cities.indices.map { save.cityDone($0) ? StopState.done : save.isCityOpen($0) ? .open : .locked }
        Page2(app) {
            Title(from.map { S.roadTo($0, at) } ?? S.TITLE).lineLimit(1).minimumScaleFactor(0.6)
            if from == nil {
                HStack(spacing: 8) { AudioButtons(app: app); RoundButton(icon: "gearshape.fill", label: S.SETTINGS) { app.click(); app.settings = true } }
                Txt(S.MENU_TEXT, 13).multilineTextAlignment(.center)
            }
            TimelineView(.animation(minimumInterval: 1 / 30)) { line in
                let ms = line.date.timeIntervalSince(start) * 1000
                Canvas { g, size in MainActor.assumeIsolated { map.draw(g, size, S.cities, states, at: at, from: from, travel: min(max(ms / 2200, 0), 1), ms: ms) } }
            }.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { p in if from == nil, let c = map.cityAt(p), save.isCityOpen(c) { app.click(); app.chapter(c) } }
            if from != nil { GoldButton(S.ENTER_CITY) { app.chapter(at) } } else {
                GoldButton(S.continueGame(current)) { app.chapter(current) }
                HStack(spacing: 8) {
                    if save.allDone() { GoldButton(S.REWARD) { app.reward() } }
                    GoldButton("Premium", icon: "star.fill") { app.premiumOpen = true }
                    GoldButton(S.OUR_SITE) { app.open() }
                }
            }
        }
    }
}

/// Карта главы — отсюда начинаются все уровни. movedFrom — только что пройденный уровень: караван идёт дальше.
struct ChapterScreen: View {
    @ObservedObject var app: App
    let city: Int, movedFrom: Int?
    @State private var map: ChapterMap
    @State private var start = Date()
    @State private var chosen: Int
    @State private var lives: Int
    private let at: Int
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    init(app: App, city: Int, movedFrom: Int?) {
        self.app = app; self.city = city; self.movedFrom = movedFrom
        let save = app.save, first = city * Levels.perCity, all = 0..<Levels.perCity
        // после прохождения всех уровней караван стоит у последнего
        let here = all.first { save.isOpen(first + $0) && !save.isDone(first + $0) } ?? all.last { save.isOpen(first + $0) } ?? 0
        at = movedFrom.map { $0 + 1 < Levels.perCity ? $0 + 1 : here } ?? here
        _chosen = State(initialValue: at)
        _lives = State(initialValue: save.lives)
        _map = State(initialValue: ChapterMap(Levels.cities[city].look))
    }
    var body: some View {
        let save = app.save, first = city * Levels.perCity, all = Array(0..<Levels.perCity)
        let states = all.map { save.isDone(first + $0) ? StopState.done : save.isOpen(first + $0) ? .open : .locked }
        let stars = all.map { save.stars(first + $0) }
        Page2(app) {
            HStack(spacing: 6) {
                Button { app.click(); app.asking = Asking(level: nil) } label: { Hearts(n: lives).padding(8).contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel(Text(verbatim: S.livesTitle(lives)))
                Title(S.chapterTitle(city), 19).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                HStack(spacing: 6) { AudioButtons(app: app); RoundButton(icon: "gearshape.fill", label: S.SETTINGS) { app.click(); app.settings = true } }
            }
            TimelineView(.animation(minimumInterval: 1 / 30)) { line in
                let ms = line.date.timeIntervalSince(start) * 1000
                Canvas { g, size in MainActor.assumeIsolated { map.draw(g, size, states, stars, selected: chosen, at: at, from: movedFrom, travel: min(max((ms - 350) / 1400, 0), 1), ms: ms) } }
            }.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { p in if let n = map.stopAt(p), save.isOpen(first + n) { app.click(); chosen = n } }
            Txt(S.chapterText(lives, save.score, city, save.partsDone(city), Levels.cities[city].parts, save.cityStars(city)).replacingOccurrences(of: "♥", with: "♥\u{FE0E}"), 13).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            GoldButton(S.playLevel(chosen + 1), icon: "play.fill") { app.play(first + chosen) }
            HStack(spacing: 8) {
                GoldButton(S.ABOUT) { app.intro(city) }
                GoldButton(S.ALL_CHAPTERS) { app.world() }
                if !app.premium.owned { GoldButton("Premium", icon: "star.fill", lines: 1) { app.premiumOpen = true } }
            }
        }.onReceive(timer) { _ in if lives != save.lives { lives = save.lives } }
    }
}

/// Справка и сюжет города (перед Термезом — ещё и пролог).
struct IntroScreen: View {
    let app: App, city: Int
    var body: some View {
        ZStack {
            Backdrop(look: Levels.cities[city].look)
            GameDialog(app, S.cities[city], (city == 0 ? S.PROLOGUE + "\n\n" : "") + S.info[city] + "\n\n" + S.story[city]) { GoldButton(S.ROAD) { app.leaveIntro(city) } }
        }
    }
}
/// Финал: золотой небесный конь.
struct RewardScreen: View {
    let app: App
    var body: some View {
        ZStack {
            Backdrop(look: 0)
            GameDialog(app, S.REWARD_TITLE) {
                Image(uiImage: Pics.image("reward_horse")).resizable().scaledToFit().frame(height: 210)
                Txt(S.REWARD_TEXT).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                GoldButton(S.ALL_CHAPTERS) { app.world() }
                GoldButton(S.SHARE, icon: "square.and.arrow.up") { ShareCard.share(Pics.background(0), S.REWARD_TITLE, S.SHARE_ALL, Pics.image("reward_horse")) }
            }
            Confetti(220)
        }
    }
}

/// Жизни: восстановление, реклама или покупка за очки. level == nil — окно открыто с карты.
struct LivesDialog: View {
    @ObservedObject var app: App
    let level: Int?
    @State private var tick = 0
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    var body: some View {
        let _ = tick
        let save = app.save, lives = save.lives, premium = app.premium.owned, reward = AdManager.rewardState, poor = save.score < LIFE_PRICE, net = Net.online
        let lines = [lives < MAX_LIVES ? S.nextLife(mmss(save.nextLifeIn())) : S.LIVES_FULL] + (lives < MAX_LIVES && !net && !premium ? [S.NO_NET] + (poor ? [S.NOT_ENOUGH] : []) : [])
        GameDialog(app, S.livesTitle(lives), lines.joined(separator: "\n")) {
            if lives > 0, let l = level { GoldButton(S.PLAY, icon: "play.fill") { app.play(l) } }
            if lives < MAX_LIVES {
                // Premium — сразу и без интернета; остальным нужен интернет и загруженный ролик
                if premium || (net && reward != .loading) {
                    GoldButton(reward == .free ? S.FREE_LIFE : S.AD_LIFE) { AdManager.reward { save.addLife(); app.audio.play(.life); app.changed() } }
                } else {
                    if net { GoldButton(S.AD_LOADING, enabled: false) {} }
                    GoldButton(S.BUY_LIFE, enabled: !poor) { if save.buyLife() { app.audio.play(.life) }; app.changed() }
                }
            }
            if !premium { GoldButton("Premium", icon: "star.fill") { app.premiumOpen = true } }
            GoldButton(S.CLOSE) { app.asking = nil }
        }.onReceive(timer) { _ in if tick % 20 == 0 { AdManager.wantReward() }; tick += 1 }
    }
}

struct SettingsDialog: View {
    @ObservedObject var app: App
    var body: some View {
        GameDialog(app, S.SETTINGS) {
            LanguageButtons(app: app, row: true)
            VolumeSliders(app: app)
            GoldButton(S.vibration(app.haptics.on)) { app.toggleVibration() }
            GoldButton("Premium", icon: "star.fill") { app.premiumOpen = true }
            GoldButton(S.PRIVACY_POLICY) { app.open("/privacy") }
            GoldButton(S.TERMS) { app.open("/terms") }
            if AdManager.privacyRequired { GoldButton(S.PRIVACY_OPTIONS) { AdManager.showPrivacy() } }
            GoldButton(S.OUR_SITE) { app.open() }
            GoldButton(S.CLOSE) { app.settings = false }
        }
    }
}

struct PremiumDialog: View {
    @ObservedObject var app: App
    var body: some View {
        let p = app.premium!
        GameDialog(app, "Premium") {
            Prose(p.owned ? S.PREMIUM_ACTIVE : S.PREMIUM_TEXT)
            if !p.owned {
                GoldButton(p.price.map { S.buy($0) } ?? S.STORE_WAIT, enabled: p.price != nil && !p.busy) { p.buy() }
                GoldButton(S.RESTORE, enabled: !p.busy) { p.restore() }
            }
            GoldButton(S.CLOSE) { app.premiumOpen = false }
        }.onAppear { p.refresh() }
    }
}

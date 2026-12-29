import SwiftUI

private extension View {
    /// Сообщает место вида на игровом экране.
    func place(_ f: @escaping (CGRect) -> Void) -> some View {
        background(GeometryReader { g in
            let r = g.frame(in: .named("game"))
            Color.clear.onAppear { f(r) }.onChange(of: r) { f($0) }
        })
    }
}

struct GameScreen: View {
    @ObservedObject var app: App
    @ObservedObject var ctl: GameCtl
    private var s: GameSession { app.session }
    private var hud: Hud { ctl.hud }
    private var city: Int { Levels.all[hud.level].city }

    var body: some View {
        GeometryReader { z in
            let small = z.size.height < 640 // iPhone SE с баннером: силуэт и кнопки меньше, поле больше
            ZStack {
                Backdrop(look: Levels.cities[city].look)
                VStack(spacing: small ? 4 : 6) {
                    header
                    middle(small ? 72 : 92)
                    BoardCanvas(ctl: ctl, frame: ctl.frame, session: s).place { ctl.boardAt = $0.origin }
                    TimerBar(hud: hud)
                    tools(small ? 54 : 60)
                }.padding(.horizontal, 8).padding(.vertical, small ? 4 : 8)
                Flights(ctl: ctl, frame: ctl.frame, app: app)
                if let n = hud.note {
                    Txt(S.note(n), 15, Pal.gold).multilineTextAlignment(.center).padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Pal.night.opacity(0.9))).padding(24).allowsHitTesting(false)
                }
                GameDialogs(app: app, ctl: ctl, city: city)
                if let t = ctl.tip { TipDialog(app: app, ctl: ctl, tip: t) }
                if ctl.volume { GameDialog(app, S.VOLUME) { VolumeSliders(app: app); GoldButton(S.CLOSE) { ctl.volume = false } } }
            }.coordinateSpace(name: "game")
        }.environmentObject(Clicks { app.click() })
    }

    private var header: some View {
        HStack(spacing: 6) {
            GoldButton { s.pause() } label: { Image(systemName: "pause.fill").font(.system(size: 18, weight: .bold)) }.fixedSize().accessibilityLabel(Text(verbatim: S.PAUSE))
            Title(S.level(city, hud.level % Levels.perCity + 1), 19).lineLimit(1).minimumScaleFactor(0.6).shadow(color: .black, radius: 2).frame(maxWidth: .infinity)
            Txt(S.score(hud.score), 14, Pal.gold).lineLimit(1).padding(6).background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.6)))
        }
    }
    private func middle(_ size: CGFloat) -> some View {
        ZStack {
            HStack {
                VStack(spacing: 2) {
                    Hearts(n: hud.lives)
                    if hud.lives < MAX_LIVES { Txt(mmss(hud.nextLife), 12).monospacedDigit() }
                    Txt(S.collected(hud.parts.count, Levels.cities[city].parts), 12, Pal.gold)
                }.padding(.horizontal, 8).padding(.vertical, 5).background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.6)))
                Spacer()
                VStack(alignment: .trailing, spacing: size < 90 ? 2 : 6) {
                    AudioButtons(app: app)
                    RoundButton(icon: "slider.horizontal.3", label: S.VOLUME) { app.click(); ctl.volume = true }
                }.scaleEffect(size < 90 ? 0.86 : 1, anchor: .trailing).frame(height: size < 90 ? 72 : 86)
            }
            Silhouette(app: app, city: city, size: size, have: hud.parts).place { ctl.silhouetteAt = $0 }
        }
    }
    private func tools(_ size: CGFloat) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            SunButton(sun: hud.sun, size: size) { s.useSun() }
            ForEach(Tool.allCases, id: \.self) { t in
                Spacer(minLength: 0)
                ToolButton(tool: t, count: hud.counts[t.rawValue], enabled: hud.enabled[t.rawValue], active: hud.aim == t, size: size) { s.pickTool(t) }.place { ctl.toolsAt[t] = $0 }
            }
            Spacer(minLength: 0)
        }
    }
}

struct Silhouette: View, Equatable {
    let app: App, city: Int, size: CGFloat, have: Set<Int>
    nonisolated static func == (a: Silhouette, b: Silhouette) -> Bool { a.city == b.city && a.size == b.size && a.have == b.have }
    var body: some View { Image(uiImage: app.sprites.silhouette(city, size, have)).frame(width: size, height: size) }
}

/// Поле: рисуется каждый кадр, касание и свайп
private struct BoardCanvas: View {
    let ctl: GameCtl
    @ObservedObject var frame: Frame
    let session: GameSession
    @State private var from: Pos?
    @State private var begun = false
    @GestureState private var touching = false
    var body: some View {
        let n = frame.n
        Canvas { g, size in _ = n; MainActor.assumeIsolated { ctl.renderer.draw(g, size) } }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($touching) { _, t, _ in t = true }.onChanged(moved))
            .onChange(of: touching) { if !$0 { begun = false; from = nil } }
    }
    private func moved(_ v: DragGesture.Value) {
        if !begun {
            begun = true
            from = ctl.renderer.cellAt(v.startLocation)
            if let p = from, session.press(p) { from = nil }
        }
        guard let p = from else { return }
        let dx = v.translation.width / ctl.renderer.cell, dy = v.translation.height / ctl.renderer.cell
        if max(abs(dx), abs(dy)) < 0.45 { return }
        from = nil
        let to = abs(dx) > abs(dy) ? Pos(p.r, p.c + (dx > 0 ? 1 : -1)) : Pos(p.r + (dy > 0 ? 1 : -1), p.c)
        if session.board.playable(to) { session.swipe(p, to) }
    }
}

/// Осколки летят к силуэту, находки — к своей кнопке
private struct Flights: View {
    let ctl: GameCtl
    @ObservedObject var frame: Frame
    let app: App
    var body: some View {
        let n = frame.n
        Canvas { g, _ in
            _ = n
            MainActor.assumeIsolated {
                let s = app.session, r = ctl.renderer, cell = r.cell
                for f in s.flights {
                    let a = CGPoint(x: ctl.boardAt.x + r.origin.x + (CGFloat(f.from.c) + 0.5) * cell, y: ctl.boardAt.y + r.origin.y + (CGFloat(f.from.r) + 0.5) * cell)
                    var b = CGPoint.zero, end: CGFloat = 0
                    if let t = f.tool { guard let p = ctl.toolsAt[t] else { continue }; b = CGPoint(x: p.midX, y: p.midY); end = p.width * 0.7 }
                    else { let seed = app.sprites.seeds(s.level.city)[f.part], p = ctl.silhouetteAt; b = CGPoint(x: p.minX + seed.x * p.width, y: p.minY + seed.y * p.height); end = p.width * 0.3 }
                    let k = min(max(f.k, 0), 1), e = k * k * (3 - 2 * k), size = cell + (end - cell) * e
                    let x = a.x + (b.x - a.x) * e, y = a.y + (b.y - a.y) * e - sin(k * .pi) * cell * 1.5
                    let picture = f.tool.map { app.sprites.tool($0, cell) } ?? app.sprites.shard(s.level.city, f.part, cell)
                    g.draw(Image(uiImage: picture), in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
                }
            }
        }.allowsHitTesting(false)
    }
}

private struct TimerBar: View {
    let hud: Hud
    private var tail: String { hud.aim.map { " · " + S.aim($0) } ?? (hud.started ? "" : " · " + S.TIME_HINT) }
    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
            GeometryReader { z in
                Rectangle().fill(hud.started && hud.seconds <= 20 ? ink(hexc(0xd33a2c)) : ink(hexc(0x1f9e7a))).frame(width: z.size.width * CGFloat(hud.fraction) / 1000)
                // отметки: до какого остатка времени положены три и две звезды
                ForEach([THREE_STARS, TWO_STARS], id: \.self) { m in Rectangle().fill(Pal.gold.opacity(0.8)).frame(width: 1.5).offset(x: z.size.width * m) }
            }
            Txt(mmss(hud.seconds) + tail, 13).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
        }.frame(height: 26).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Pal.gold, lineWidth: 1))
    }
}

private struct SunButton: View {
    let sun: Int, size: CGFloat, action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Pal.night.opacity(0.8)
                Rectangle().fill(ink(hexc(0xff9d00, 0.67))).frame(height: size * CGFloat(sun) / 100).frame(maxHeight: .infinity, alignment: .bottom)
                Image(uiImage: Pics.image("sun_power")).resizable().scaledToFit().frame(width: size * 0.77).opacity(sun >= 100 ? 1 : 0.6)
                if sun < 100 { Txt("\(sun)%", 12, .white, .bold).shadow(color: .black, radius: 1) }
            }.frame(width: size, height: size).clipShape(Circle()).overlay(Circle().strokeBorder(Pal.gold, lineWidth: sun >= 100 ? 3 : 1)).contentShape(Circle())
        }.buttonStyle(Press()).disabled(sun < 100)
    }
}
private struct ToolButton: View {
    let tool: Tool, count: Int, enabled: Bool, active: Bool, size: CGFloat, action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                active ? ink(hexc(0xffe7a3)) : Pal.night.opacity(0.8)
                Image(uiImage: Pics.tool(tool)).resizable().scaledToFit().frame(width: size * 0.77).opacity(enabled ? 1 : 0.35)
                Txt("\(count)", 13, Pal.gold, .bold).padding(.horizontal, 5).background(Color.black.opacity(0.9)).cornerRadius(5).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Pal.gold, lineWidth: active ? 3 : 1))
                .contentShape(Rectangle())
        }.buttonStyle(Press()).disabled(!enabled).accessibilityLabel(Text(verbatim: S.tool(tool)))
    }
}

/// Подсказка: картинка того, о чём речь, и пара фраз.
private struct TipDialog: View {
    let app: App, ctl: GameCtl, tip: Tip
    private var picture: UIImage? {
        switch tip {
        case .start: return app.sprites.shard(app.session.level.city, app.session.level.parts[0], 88)
        case .tools: return Pics.tool(.hammer)
        case .special: return Pics.image("special_star")
        case .sun: return Pics.image("sun_power")
        case .lock, .ice: return nil
        }
    }
    var body: some View {
        GameDialog(app, S.tipTitle(tip)) {
            if let p = picture { Image(uiImage: p).resizable().scaledToFit().frame(width: 88, height: 88) }
            Prose(S.tipText(tip))
            GoldButton(S.GOT_IT) { ctl.closeTip() }
        }
    }
}

private struct GameDialogs: View {
    @ObservedObject var app: App
    @ObservedObject var ctl: GameCtl
    let city: Int
    private var s: GameSession { app.session }
    var body: some View {
        let hud = ctl.hud
        switch hud.overlay {
        case .none: EmptyView()
        case .paused:
            GameDialog(app, S.PAUSE) {
                GoldButton(S.CONTINUE) { s.resumeGame() }
                GoldButton(S.SETTINGS, icon: "gearshape.fill") { app.settings = true }
                GoldButton(hud.started ? S.minusLife(S.RESTART) : S.RESTART) { s.forfeit(); app.play(hud.level) }
                GoldButton(hud.started ? S.minusLife(S.TO_MAP) : S.TO_MAP) { s.forfeit(); app.chapter(city) }
            }
        case .timeUp:
            let r = AdManager.rewardState
            GameDialog(app, S.TIME_UP, S.TIME_UP_TEXT) {
                GoldButton(r == .free ? S.ADD_TIME : r == .ready ? S.ADD_TIME_AD : S.AD_LOADING, enabled: r != .loading) { AdManager.reward { s.acceptBonus() } }
                GoldButton(S.GIVE_UP) { s.giveUp() }
            }.task { while !Task.isCancelled { AdManager.wantReward(); try? await Task.sleep(nanoseconds: 10_000_000_000) } }
        case .lost:
            GameDialog(app, S.LOST, S.LOST_TEXT) {
                GoldButton(S.RETRY) { app.play(hud.level) }
                GoldButton(S.TO_MAP) { app.chapter(city) }
            }
        case .won(let w): won(w, hud)
        }
    }
    @ViewBuilder private func won(_ w: Won, _ hud: Hud) -> some View {
        let number = hud.level % Levels.perCity, last = number == Levels.perCity - 1
        let text = (w.cityDone ? S.doneText[city] + "\n\n" : "") + S.wonText(w.points, w.bonus, w.total) + (w.stars < 3 ? "\n\n" + S.STARS_HINT : "")
        GameDialog(app, w.cityDone ? S.cityDone(city) : S.WON) {
            HStack(spacing: 6) { ForEach(0..<3, id: \.self) { Image(systemName: "star.fill").font(.system(size: 32)).foregroundColor($0 < w.stars ? Pal.gold : Pal.dim) } }
            Silhouette(app: app, city: city, size: 170, have: hud.parts).equatable()
            Txt(text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if w.allDone { GoldButton(S.REWARD) { app.reward() } }
            else if last && city + 1 < Levels.cities.count { GoldButton(S.continueRoad(city + 1)) { AdManager.between { app.world(from: city) } } }
            GoldButton(S.TO_MAP) {
                // караван идёт дальше только после нового уровня
                let go = { app.chapter(city, movedFrom: w.replay || last ? nil : number) }
                if w.cityDone && !w.allDone { AdManager.between(go) } else { go() }
            }
            GoldButton(S.SHARE, icon: "square.and.arrow.up") {
                ShareCard.share(Pics.background(Levels.cities[city].look), w.cityDone ? S.cityDone(city) : S.shareLevel(city, number + 1), S.totalScore(w.total), app.sprites.silhouette(city, 640, hud.parts))
            }
        }
        // собран артефакт — самое время попросить об оценке, когда улягутся конфетти
        .task { if w.cityDone { try? await Task.sleep(nanoseconds: 2_500_000_000); if !Task.isCancelled { app.askReview() } } }
        Confetti(w.cityDone ? 160 : 60)
    }
}

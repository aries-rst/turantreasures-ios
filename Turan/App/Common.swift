import SwiftUI

enum Pal {
    static let gold = ink(hexc(0xffd879)), night = ink(hexc(0x0b1730)), dark = ink(hexc(0x2c1a02)), panel = ink(hexc(0x14284f)), heart = ink(hexc(0xff5a5f)), dim = ink(hexc(0x4a5f8c))
    static let brush = LinearGradient(colors: [ink(hexc(0xffe7a3)), ink(hexc(0xd9a03a))], startPoint: .top, endPoint: .bottom)
}
func Txt(_ s: String, _ size: CGFloat = 15, _ color: Color = .white, _ w: Font.Weight = .regular) -> Text { Text(verbatim: s).font(.system(size: size, weight: w)).foregroundColor(color) }
func Title(_ s: String, _ size: CGFloat = 20, _ color: Color = Pal.gold) -> Text { Text(verbatim: s).font(.system(size: size, weight: .bold, design: .serif)).foregroundColor(color) }
/// Текст окна: по центру, а список с точками — по левому краю
func Prose(_ s: String) -> some View { let list = s.contains("•"); return Txt(s).multilineTextAlignment(list ? .leading : .center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: list ? .leading : .center) }
func mmss(_ s: Int) -> String { "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)" }

struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.96 : 1).brightness(c.isPressed ? 0.06 : 0) } }

struct GoldButton<L: View>: View {
    @EnvironmentObject private var sounds: Clicks
    var enabled = true
    let action: () -> Void, label: L
    init(enabled: Bool = true, _ action: @escaping () -> Void, @ViewBuilder label: () -> L) { self.enabled = enabled; self.action = action; self.label = label() }
    var body: some View {
        Button { sounds.click(); action() } label: {
            label.foregroundColor(Pal.dark).padding(.horizontal, 10).padding(.vertical, 7).frame(minWidth: 48, maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(Pal.brush)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ink(hexc(0x7a5210)), lineWidth: 1))
                .contentShape(Rectangle())
        }.buttonStyle(Press()).disabled(!enabled).opacity(enabled ? 1 : 0.4)
    }
}
extension GoldButton where L == AnyView {
    init(_ s: String, icon: String? = nil, lines: Int? = nil, enabled: Bool = true, _ action: @escaping () -> Void) {
        self.init(enabled: enabled, action) {
            AnyView(HStack(spacing: lines == 1 ? 3 : 6) {
                if let i = icon { Image(systemName: i).font(.system(size: lines == 1 ? 11 : 15, weight: .bold)) }
                Text(verbatim: s).font(.system(size: 16, weight: .bold)).multilineTextAlignment(.center).lineLimit(lines).minimumScaleFactor(lines == 1 ? 0.5 : 0.7)
            })
        }
    }
}
/// Щелчок кнопок
@MainActor final class Clicks: ObservableObject { let click: () -> Void; init(_ f: @escaping () -> Void) { click = f } }

struct RoundButton: View {
    let icon: String, label: String
    var on = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Pal.night.opacity(0.8)); Circle().strokeBorder(Pal.gold, lineWidth: 1)
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundColor(Pal.gold).opacity(on ? 1 : 0.35)
                if !on { Path { $0.move(to: CGPoint(x: 9, y: 31)); $0.addLine(to: CGPoint(x: 31, y: 9)) }.stroke(ink(hexc(0xff6b5a)), lineWidth: 3) }
            }.frame(width: 40, height: 40).contentShape(Circle())
        }.buttonStyle(Press()).accessibilityLabel(Text(verbatim: label))
    }
}
struct AudioButtons: View {
    @ObservedObject var app: App
    var body: some View {
        HStack(spacing: 8) {
            RoundButton(icon: "music.note", label: S.music(app.audio.musicOn), on: app.audio.musicOn) { app.toggleMusic() }
            RoundButton(icon: "speaker.wave.2.fill", label: S.sound(app.audio.soundOn), on: app.audio.soundOn) { app.toggleSound() }
        }
    }
}
struct Hearts: View {
    let n: Int; var size: CGFloat = 17
    var body: some View { HStack(spacing: 3) { ForEach(0..<MAX_LIVES, id: \.self) { Image(systemName: $0 < n ? "heart.fill" : "heart").font(.system(size: size, weight: .semibold)).foregroundColor(Pal.heart) } } }
}

/// Два бегунка: музыка и звуки. Изменения слышны и сохраняются сразу.
struct VolumeSliders: View {
    @ObservedObject var app: App
    var body: some View {
        VStack(spacing: 2) {
            Txt(S.musicLevel(Int((app.audio.musicVolume * 100).rounded())))
            Slider(value: Binding(get: { app.audio.musicVolume }, set: { app.setVolume(music: $0) })).tint(Pal.gold)
            Txt(S.soundLevel(Int((app.audio.soundVolume * 100).rounded())))
            // после отпускания — щелчок, чтобы услышать новую громкость
            Slider(value: Binding(get: { app.audio.soundVolume }, set: { app.setVolume(sound: $0) })) { editing in if !editing { app.click() } }.tint(Pal.gold)
        }
    }
}

/// Окно поверх экрана: заголовок с кнопками звука, содержимое, кнопки. Касания сквозь него не проходят.
struct GameDialog<V: View>: View {
    @ObservedObject var app: App
    let title: String, text: String?, content: V
    init(_ app: App, _ title: String, _ text: String? = nil, @ViewBuilder _ content: () -> V) { self.app = app; self.title = title; self.text = text; self.content = content() }
    private var inside: some View {
        VStack(spacing: 10) {
            AudioButtons(app: app)
            Title(title, 21).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let t = text { Txt(t).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            content
        }.padding(18).frame(maxWidth: .infinity)
    }
    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea().contentShape(Rectangle()).onTapGesture {}
            ViewThatFits(in: .vertical) { inside; ScrollView(showsIndicators: true) { inside } }
                .background(RoundedRectangle(cornerRadius: 16).fill(Pal.panel)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Pal.gold, lineWidth: 2))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .frame(maxWidth: 360).padding(.horizontal, 20).padding(.vertical, 12)
        }.environmentObject(Clicks { app.click() })
    }
}

/// Фон города на весь экран, прижат к низу
struct Backdrop: View {
    let look: Int
    var body: some View { Color.clear.overlay(alignment: .bottom) { Image(uiImage: Pics.background(look)).resizable().scaledToFill() }.clipped().ignoresSafeArea().allowsHitTesting(false) }
}

/// Конфетти при победе: около шести секунд, касаниям не мешает.
struct Confetti: View {
    private struct Paper { let x, vx, delay, fall, spin: Double, color: Color }
    @State private var papers: [Paper]
    @State private var start = Date()
    init(_ count: Int) {
        let colors = [0xffd34d, 0xff5a5f, 0x2fd27f, 0x35d0d6, 0xa77bf0].map { ink(hexc($0)) }
        func r() -> Double { Double.random(in: 0..<1) }
        _papers = State(initialValue: (0..<count).map { Paper(x: r(), vx: r() - 0.5, delay: r() * 0.9, fall: 0.16 + r() * 0.18, spin: r() * 6.3, color: colors[$0 % colors.count]) })
    }
    var body: some View {
        TimelineView(.animation) { line in
            let seconds = line.date.timeIntervalSince(start)
            Canvas { g, size in
                if seconds > 6.5 { return }
                g.opacity = min(max((6.5 - seconds) / 0.8, 0), 1)
                for p in papers {
                    let t = seconds - p.delay
                    if t < 0 { continue }
                    let x = size.width * p.x + p.vx * size.width * 0.25 * min(t, 1.5) + sin(t * 5 + p.spin) * 12
                    let y = -18 + size.height * p.fall * t, flat = abs(cos(t * 7 + p.spin)) * 0.85 + 0.15
                    g.fill(Path(CGRect(x: x, y: y, width: 6, height: 8.4 * flat)), with: .color(p.color))
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}

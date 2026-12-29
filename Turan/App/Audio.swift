import AVFoundation
import UIKit

/// Звуки и мелодии городов (по кругу). Мелодия города продолжается с того места, где остановилась.
@MainActor final class GameAudio {
    var soundOn = true
    var musicOn = true { didSet { apply() } }
    /// Громкость 0..1 — бегунки в окне «Громкость».
    var soundVolume = 1.0
    var musicVolume = 1.0 { didSet { player?.volume = Float(musicVolume) } }

    private let queue = DispatchQueue(label: "sfx", qos: .userInteractive)
    private final class Pool: @unchecked Sendable { var all: [String: [AVAudioPlayer]] = [:] } // только из queue
    private let pool = Pool()
    private var last: [String: Double] = [:]
    private var player: AVAudioPlayer?, playing = -1, wanted: Int?, foreground = false
    private var places: [Int: TimeInterval] = [:]

    init() {
        let pool = pool
        queue.async {
            // чужая музыка игрока не прерывается, выключатель звука телефона действует
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            for s in Sfx.allCases {
                for name in s == .match ? (1...8).map({ "match\($0)" }) : [s.rawValue] {
                    guard let url = Bundle.main.url(forResource: "sfx_" + name, withExtension: "wav"), let data = try? Data(contentsOf: url) else { continue }
                    let list = (0..<2).compactMap { _ in try? AVAudioPlayer(data: data) }
                    for p in list { p.prepareToPlay() }
                    pool.all[name] = list
                }
            }
        }
    }

    /// arg — номер волны каскада для match.
    func play(_ s: Sfx, _ arg: Int = 0) {
        if !soundOn || !foreground || soundVolume <= 0 { return }
        let name = s == .match ? "match\(min(max(arg, 1), 8))" : s.rawValue
        // одинаковые звуки не накладываются
        let now = Date().timeIntervalSinceReferenceDate
        if now - (last[s.rawValue] ?? 0) < 0.05 { return }
        last[s.rawValue] = now
        let volume = Float(soundVolume), pool = pool
        queue.async {
            guard let list = pool.all[name], let p = list.first(where: { !$0.isPlaying }) ?? list.first else { return }
            p.volume = volume; p.currentTime = 0; p.play()
        }
    }
    /// look — облик города (0–5), чья мелодия нужна; nil — тишина.
    func music(_ look: Int?) { if wanted != look { wanted = look; apply() } }
    func front(_ v: Bool) { foreground = v; apply() }

    private func apply() {
        guard let look = musicOn && foreground ? wanted : nil else { player?.pause(); return }
        if playing != look {
            if let old = player { places[playing] = old.currentTime; old.stop() }
            player = Bundle.main.url(forResource: "music_\(look)", withExtension: "m4a").flatMap { try? AVAudioPlayer(contentsOf: $0) }
            player?.numberOfLoops = -1
            player?.currentTime = places[look] ?? 0
            playing = look
        }
        player?.volume = Float(musicVolume)
        if player?.isPlaying == false { player?.play() }
    }
}

/// Короткая вибрация на взрывы, удары и собранные осколки; выключается в настройках.
@MainActor final class Haptics {
    var on = true
    private let light = UIImpactFeedbackGenerator(style: .light), medium = UIImpactFeedbackGenerator(style: .medium), heavy = UIImpactFeedbackGenerator(style: .heavy)
    func play(_ s: Sfx) {
        if !on { return }
        switch s {
        case .line: light.impactOccurred()
        case .hammer, .ketmen, .bowl: medium.impactOccurred()
        case .blast, .shard: heavy.impactOccurred()
        case .artifact: UINotificationFeedbackGenerator().notificationOccurred(.success)
        default: break
        }
    }
    func test() { medium.impactOccurred() }
}

import AVFoundation
import WatschelCore

@MainActor
final class Sounds {
    private var players: [String: AVAudioPlayer] = [:]

    func play(_ event: Event, volume: Float) {
        let name: String
        var pitch = 1.0
        switch event {
        case .quack(let kind, let wanted):
            name = voice(kind)
            pitch = wanted
        case .chatter(let kind): name = voice(kind)
        case .munch: name = "munch"
        case .puff, .flake, .confetti, .heart, .bigHeart, .dust, .snore, .startled: return
        }
        // Enough for a family, and nobody needs more at once.
        guard players.values.count(where: \.isPlaying) < 5, let player = player(name, pitch) else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }

    private func voice(_ kind: Kind) -> String { (kind == .mama ? "quack" : "peep") + "\(Int.random(in: 1...2))" }

    /// One player for each tone, in steps that can just be heard.
    private func player(_ name: String, _ pitch: Double) -> AVAudioPlayer? {
        let tenths = Int((pitch * 10).rounded())
        let key = "\(name) \(tenths)"
        if let known = players[key] { return known }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds"),
            var wave = try? Data(contentsOf: url)
        else { return nil }
        if tenths != 10 { wave.changePitch(tenths) }
        players[key] = try? AVAudioPlayer(data: wave)
        return players[key]
    }
}

extension Data {
    /// Plays a WAV file faster or slower by changing what its header says about the speed: samples and bytes per second.
    fileprivate mutating func changePitch(_ tenths: Int) {
        guard count > 44 else { return }
        for offset in [24, 28] {
            let value = (0..<4).reduce(0) { $0 | Int(self[offset + $1]) << (8 * $1) }
            // Whole samples, each has two bytes.
            let changed = value * tenths / 10 / 2 * 2
            for i in 0..<4 { self[offset + i] = UInt8(changed >> (8 * i) & 0xFF) }
        }
    }
}

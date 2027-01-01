import AVFoundation
import WatschelCore

@MainActor
final class Sounds {
    private var players: [String: AVAudioPlayer] = [:]

    func play(_ event: Event, volume: Float) {
        let name: String
        switch event {
        case .quack(.mama), .chatter(.mama): name = "quack\(Int.random(in: 1...2))"
        case .quack(.chick), .chatter(.chick): name = "peep\(Int.random(in: 1...2))"
        case .munch: name = "munch"
        case .puff, .confetti: return
        }
        guard let player = player(name) else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        if let known = players[name] { return known }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds") else { return nil }
        players[name] = try? AVAudioPlayer(contentsOf: url)
        return players[name]
    }
}

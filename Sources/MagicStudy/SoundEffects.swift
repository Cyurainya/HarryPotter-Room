import AVFoundation

@MainActor final class SoundEffects {
    static let shared = SoundEffects()

    private var parchmentPlayer: AVAudioPlayer?

    func playParchmentOpening() {
        guard let url = RoomAssets.bundle.url(forResource: "parchment-unroll", withExtension: "wav") else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = 0.34
            player.prepareToPlay()
            parchmentPlayer = player
            player.play()
        } catch {
            parchmentPlayer = nil
        }
    }
}

import AVFoundation

@MainActor final class SoundEffects {
    static let shared = SoundEffects()

    private var parchmentPlayer: AVAudioPlayer?

    private var thunderPlayer: AVAudioPlayer?
    func playThunder() {
        guard let url = RoomAssets.bundle.url(forResource:"thunder", withExtension:"wav", subdirectory:"Resources") else { return }
        thunderPlayer = try? AVAudioPlayer(contentsOf:url)
        thunderPlayer?.volume = 0.58
        thunderPlayer?.play()
    }

    func playParchmentOpening() {
        guard let url = RoomAssets.bundle.url(forResource: "parchment-unroll", withExtension: "wav", subdirectory: "Resources") else { return }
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

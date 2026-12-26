import AVFoundation
import SwiftUI

@MainActor final class WizardMusic: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    func toggle() {
        if let player, player.isPlaying {
            player.pause()
            isPlaying = false
            return
        }
        start()
    }

    func start() {
        do {
            if player == nil {
                guard let url = RoomAssets.bundle.url(forResource: "hedwigs-theme", withExtension: "mp3") else { return }
                let newPlayer = try AVAudioPlayer(contentsOf: url)
                newPlayer.delegate = self
                newPlayer.numberOfLoops = -1
                newPlayer.volume = 0.62
                newPlayer.prepareToPlay()
                player = newPlayer
            }
            player?.play()
            isPlaying = true
        } catch {
            isPlaying = false
        }
    }

    func stop() {
        player?.stop()
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.isPlaying = false }
    }
}

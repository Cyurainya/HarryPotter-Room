import AVFoundation
import SwiftUI

@MainActor final class WizardMusic: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    func toggle() -> Bool {
        if let player, player.isPlaying {
            player.pause()
            isPlaying = false
            return true
        }
        return start()
    }

    func start() -> Bool {
        do {
            if player == nil {
                guard let url = RoomAssets.bundle.url(forResource: "hedwigs-theme", withExtension: "mp3", subdirectory: "Resources") else { return false }
                let newPlayer = try AVAudioPlayer(contentsOf: url)
                newPlayer.delegate = self
                newPlayer.numberOfLoops = -1
                newPlayer.volume = 0.62
                newPlayer.prepareToPlay()
                player = newPlayer
            }
            isPlaying = player?.play() == true
            return isPlaying
        } catch {
            isPlaying = false
            return false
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

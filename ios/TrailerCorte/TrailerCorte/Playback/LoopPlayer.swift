import AVFoundation
import Observation

@MainActor
@Observable
final class LoopPlayer {
  let player = AVPlayer()
  private(set) var time: Double = 0
  private(set) var loadedURL: URL?
  private var periodic: Any?
  private var loopStart = 0.0
  private var loopEnd = 0.0
  private var looping = false
  private var onLoopEnd: (() -> Void)?

  func load(url: URL) {
    guard loadedURL != url else { return }
    loadedURL = url
    player.replaceCurrentItem(with: AVPlayerItem(url: url))
  }

  func seek(to seconds: Double) {
    time = seconds
    let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
  }

  func playLoop(start: Double, duration: Double) {
    onLoopEnd = nil
    looping = true
    loopStart = start
    loopEnd = start + duration
    seek(to: start)
    installObserver()
    player.play()
  }

  func playOnce(start: Double, end: Double, onEnd: @escaping () -> Void) {
    onLoopEnd = onEnd
    looping = false
    loopStart = start
    loopEnd = end
    seek(to: start)
    installObserver()
    player.play()
  }

  func pause() {
    player.pause()
  }

  func stop() {
    looping = false
    onLoopEnd = nil
    loadedURL = nil
    player.pause()
    player.replaceCurrentItem(with: nil)
  }

  private func installObserver() {
    if let periodic {
      player.removeTimeObserver(periodic)
      self.periodic = nil
    }
    let interval = CMTime(seconds: 0.03, preferredTimescale: 600)
    periodic = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] current in
      MainActor.assumeIsolated {
        guard let self else { return }
        let seconds = current.seconds
        if seconds.isFinite { self.time = seconds }
        guard self.loopEnd > self.loopStart, seconds >= self.loopEnd - 0.03 else { return }
        if self.looping {
          self.seek(to: self.loopStart)
          self.player.play()
        } else {
          self.player.pause()
          let end = self.onLoopEnd
          self.onLoopEnd = nil
          end?()
        }
      }
    }
  }
}

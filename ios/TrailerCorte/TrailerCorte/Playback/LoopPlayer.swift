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
  private var isSeekInProgress = false
  private var chaseTime: CMTime = .invalid
  private var chaseExact = true

  func load(url: URL) {
    guard loadedURL != url else { return }
    loadedURL = url
    isSeekInProgress = false
    chaseTime = .invalid
    player.replaceCurrentItem(with: AVPlayerItem(url: url))
  }

  func seek(to seconds: Double, exact: Bool = true) {
    let clamped = max(0, seconds.isFinite ? seconds : 0)
    time = clamped
    chaseTime = CMTime(seconds: clamped, preferredTimescale: 600)
    chaseExact = exact
    if !isSeekInProgress {
      trySeekToChaseTime()
    }
  }

  func playLoop(start: Double, duration: Double) {
    onLoopEnd = nil
    looping = true
    loopStart = start
    loopEnd = start + duration
    seek(to: start, exact: true)
    installObserver()
    player.play()
  }

  func playOnce(start: Double, end: Double, onEnd: @escaping () -> Void) {
    onLoopEnd = onEnd
    looping = false
    loopStart = start
    loopEnd = end
    seek(to: start, exact: true)
    installObserver()
    player.play()
  }

  func pause() {
    player.pause()
  }

  func stop() {
    looping = false
    onLoopEnd = nil
    releasePlaybackBuffers()
  }

  /// Libera los buffers de decodificación del `AVPlayer` (útil antes de exportar).
  /// Al volver a reproducir, `load(url:)` recarga el maestro automáticamente.
  func releasePlaybackBuffers() {
    loadedURL = nil
    isSeekInProgress = false
    chaseTime = .invalid
    removeObserver()
    player.pause()
    player.replaceCurrentItem(with: nil)
  }

  private func trySeekToChaseTime() {
    guard chaseTime.isValid, player.currentItem != nil else {
      isSeekInProgress = false
      return
    }
    isSeekInProgress = true
    let target = chaseTime
    let tolerance: CMTime = chaseExact ? .zero : CMTime(seconds: 0.1, preferredTimescale: 600)
    player.seek(to: target, toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] _ in
      Task { @MainActor [weak self] in
        guard let self else { return }
        self.isSeekInProgress = false
        let targetChanged = self.chaseTime.isValid && CMTimeCompare(self.chaseTime, target) != 0
        let needsExactSnap = self.chaseTime.isValid && self.chaseExact && CMTimeCompare(tolerance, .zero) != 0
        if targetChanged || needsExactSnap {
          self.trySeekToChaseTime()
        }
      }
    }
  }

  private func removeObserver() {
    if let periodic {
      player.removeTimeObserver(periodic)
      self.periodic = nil
    }
  }

  private func installObserver() {
    removeObserver()
    let interval = CMTime(seconds: 0.05, preferredTimescale: 600)
    periodic = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] current in
      MainActor.assumeIsolated {
        guard let self else { return }
        let seconds = current.seconds
        if seconds.isFinite { self.time = seconds }
        guard self.loopEnd > self.loopStart, seconds >= self.loopEnd - 0.05 else { return }
        if self.looping {
          self.seek(to: self.loopStart, exact: true)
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

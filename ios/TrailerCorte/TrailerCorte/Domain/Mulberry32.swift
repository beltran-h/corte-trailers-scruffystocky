import Foundation

/// Generador mulberry32. La secuencia coincide con `src/lib/corte/engine.ts`.
struct Mulberry32: Sendable {
  private var state: Int32

  init(seed: UInt32) {
    state = Int32(bitPattern: seed)
  }

  mutating func nextUnit() -> Double {
    state = state &+ Int32(bitPattern: 0x6D2B79F5)
    let a = state
    var t = a ^ Int32(bitPattern: UInt32(bitPattern: a) >> 15)
    t = t &* (1 | a)
    var mixed = t ^ Int32(bitPattern: UInt32(bitPattern: t) >> 7)
    mixed = mixed &* (61 | t)
    t = (t &+ mixed) ^ t
    let unsigned = UInt32(bitPattern: t ^ Int32(bitPattern: UInt32(bitPattern: t) >> 14))
    return Double(unsigned) / 4_294_967_296.0
  }
}

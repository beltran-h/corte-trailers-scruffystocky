import SwiftUI

struct DualRangeSlider: View {
  var bounds: ClosedRange<Double>
  @Binding var lower: Double
  @Binding var upper: Double
  var minimumSpan: Double
  var onScrub: (Double) -> Void
  var onScrubEnd: ((Double) -> Void)? = nil

  @State private var width: CGFloat = 1
  @State private var lowerOrigin: Double?
  @State private var upperOrigin: Double?

  var body: some View {
    GeometryReader { geo in
      let track = max(geo.size.width, 1)
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Theme.raised)
          .frame(height: 6)
          .frame(maxHeight: .infinity)
        Capsule()
          .fill(Theme.accent)
          .frame(width: max(8, position(upper, track) - position(lower, track)), height: 6)
          .offset(x: position(lower, track))
          .frame(maxHeight: .infinity, alignment: .leading)
        thumb
          .position(x: position(lower, track), y: geo.size.height / 2)
          .gesture(drag(track: track, isLower: true))
        thumb
          .position(x: position(upper, track), y: geo.size.height / 2)
          .gesture(drag(track: track, isLower: false))
      }
      .onAppear { width = track }
      .onChange(of: track) { _, value in width = value }
    }
    .frame(height: 44)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Rango")
    .accessibilityValue("\(Timecode.format(lower)) a \(Timecode.format(upper))")
  }

  private var thumb: some View {
    Circle()
      .fill(Theme.accent)
      .frame(width: 22, height: 22)
      .overlay(Circle().stroke(Theme.canvas, lineWidth: 3))
      .frame(width: 44, height: 44)
      .contentShape(Rectangle())
  }

  private func position(_ value: Double, _ track: CGFloat) -> CGFloat {
    let span = bounds.upperBound - bounds.lowerBound
    guard span > 0 else { return 0 }
    let ratio = (value - bounds.lowerBound) / span
    return CGFloat(min(1, max(0, ratio))) * track
  }

  private func drag(track: CGFloat, isLower: Bool) -> some Gesture {
    DragGesture(minimumDistance: 0)
      .onChanged { value in
        let span = bounds.upperBound - bounds.lowerBound
        guard span > 0, track > 0 else { return }
        if isLower {
          if lowerOrigin == nil { lowerOrigin = lower }
          let next = (lowerOrigin ?? lower) + Double(value.translation.width / track) * span
          lower = min(max(bounds.lowerBound, next), upper - minimumSpan)
          onScrub(lower)
        } else {
          if upperOrigin == nil { upperOrigin = upper }
          let next = (upperOrigin ?? upper) + Double(value.translation.width / track) * span
          upper = max(min(bounds.upperBound, next), lower + minimumSpan)
          onScrub(upper)
        }
      }
      .onEnded { _ in
        let finalValue = isLower ? lower : upper
        lowerOrigin = nil
        upperOrigin = nil
        onScrubEnd?(finalValue)
      }
  }
}

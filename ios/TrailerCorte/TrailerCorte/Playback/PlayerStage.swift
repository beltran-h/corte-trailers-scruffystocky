import SwiftUI
import AVFoundation
import UIKit

struct PlayerStage: View {
  var watermark: UIImage?
  @Environment(AppModel.self) private var model

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottomLeading) {
        PlayerLayerView(player: model.player.player)
          .background(Theme.canvas)
        if let watermark {
          Image(uiImage: watermark)
            .resizable()
            .scaledToFit()
            .frame(width: geo.size.width * WatermarkSpec.widthFraction)
            .opacity(WatermarkSpec.opacity)
            .padding(.leading, geo.size.width * WatermarkSpec.marginLeft)
            .padding(.bottom, geo.size.height * WatermarkSpec.marginBottom)
            .allowsHitTesting(false)
        }
        TimecodeBadge()
      }
    }
    .aspectRatio(16 / 9, contentMode: .fit)
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(Theme.line, lineWidth: 1)
    )
  }
}

private struct TimecodeBadge: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Text(Timecode.format(model.player.time))
      .font(.system(.caption, design: .monospaced))
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(Theme.canvas.opacity(0.72))
      .foregroundStyle(Theme.ink)
      .padding(8)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct PlayerLayerView: UIViewRepresentable {
  let player: AVPlayer

  func makeUIView(context: Context) -> PlayerHost {
    let view = PlayerHost()
    view.backgroundColor = .clear
    view.playerLayer.player = player
    view.playerLayer.videoGravity = .resizeAspect
    view.playerLayer.backgroundColor = UIColor.clear.cgColor
    return view
  }

  func updateUIView(_ uiView: PlayerHost, context: Context) {
    uiView.playerLayer.player = player
  }
}

final class PlayerHost: UIView {
  override class var layerClass: AnyClass { AVPlayerLayer.self }
  var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

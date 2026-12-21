import SwiftUI

struct SwipeCurationView: View {
  @Environment(AppModel.self) private var model
  @State private var dragX: CGFloat = 0
  @State private var dragY: CGFloat = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text(model.currentClip.map { "\($0.letter) · \(String(format: "%02d", $0.slot))" } ?? "Listo")
          .font(.system(size: 40, weight: .medium, design: .serif))
        Spacer()
        Text("\(min(model.cursor + 1, max(model.candidates.count, 1)))/\(model.candidates.count)")
          .font(.system(.title3, design: .monospaced))
          .foregroundStyle(Theme.muted)
      }
      Text("Sirve \(model.sirveCount) · Estrella \(model.starCount) · No \(model.noCount)")
        .font(.subheadline)
        .foregroundStyle(Theme.muted)

      PlayerStage(watermark: model.watermark)
        .offset(x: dragX, y: dragY)
        .rotationEffect(.degrees(Double(dragX / 18)))
        .gesture(
          DragGesture()
            .onChanged { value in
              dragX = value.translation.width
              dragY = value.translation.height
            }
            .onEnded { value in
              let width = value.translation.width
              let height = value.translation.height
              if height < -90, abs(height) > abs(width) {
                commit(keep: true, star: true)
              } else if width > 90 {
                commit(keep: true, star: false)
              } else if width < -90 {
                commit(keep: false, star: false)
              } else {
                withAnimation(.spring(duration: 0.2)) {
                  dragX = 0
                  dragY = 0
                }
              }
            }
        )

      HStack(spacing: 10) {
        GhostButton(title: "No") { commit(keep: false, star: false) }
        GhostButton(title: "Estrella") { commit(keep: true, star: true) }
        AccentButton(title: "Sirve") { commit(keep: true, star: false) }
      }
      HStack(spacing: 10) {
        GhostButton(title: "Deshacer") {
          model.undo()
          dragX = 0
          dragY = 0
        }
        GhostButton(title: "Aprobar resto") { model.finish(approveRest: true) }
      }
      GhostButton(title: "Terminar y armar") { model.finish(approveRest: false) }
      Text("Estrella entra sí o sí en los trailers 01 a 06 y reemplaza a otro del mismo número.")
        .font(.footnote)
        .foregroundStyle(Theme.muted)
      Button("Volver a las zonas") { model.player.pause(); model.step = .zones }
        .frame(minHeight: 44)
        .foregroundStyle(Theme.muted)
    }
  }

  private func commit(keep: Bool, star: Bool) {
    dragX = star ? 0 : (keep ? 280 : -280)
    dragY = star ? -280 : 0
    model.decide(keep: keep, star: star)
    dragX = 0
    dragY = 0
  }
}

import SwiftUI

struct SwipeCurationView: View {
  @Environment(AppModel.self) private var model
  @State private var drag: CGFloat = 0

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
      Text("Sirve \(model.sirveCount) · No \(model.noCount)")
        .font(.subheadline)
        .foregroundStyle(Theme.muted)

      PlayerStage(watermark: model.watermark)
        .offset(x: drag)
        .rotationEffect(.degrees(Double(drag / 18)))
        .gesture(
          DragGesture()
            .onChanged { drag = $0.translation.width }
            .onEnded { value in
              let width = value.translation.width
              if width > 90 {
                commit(true)
              } else if width < -90 {
                commit(false)
              } else {
                withAnimation(.spring(duration: 0.2)) { drag = 0 }
              }
            }
        )

      HStack(spacing: 10) {
        GhostButton(title: "No") { commit(false) }
        AccentButton(title: "Sirve") { commit(true) }
      }
      HStack(spacing: 10) {
        GhostButton(title: "Deshacer") { model.undo(); drag = 0 }
        GhostButton(title: "Aprobar resto") { model.finish(approveRest: true) }
      }
      GhostButton(title: "Terminar y armar") { model.finish(approveRest: false) }
      Button("Volver a las zonas") { model.player.pause(); model.step = .zones }
        .frame(minHeight: 44)
        .foregroundStyle(Theme.muted)
    }
  }

  private func commit(_ keep: Bool) {
    drag = keep ? 280 : -280
    model.decide(keep)
    drag = 0
  }
}

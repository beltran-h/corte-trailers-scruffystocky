import SwiftUI

struct AssemblyView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var model = model
    let stock = CorteInventory.make(model.candidates)
    VStack(alignment: .leading, spacing: 16) {
      Text("\(stock.approved) sirven · \(stock.discarded) no")
        .font(.system(.title3, design: .serif))
      LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
        ForEach(1...7, id: \.self) { slot in
          VStack(alignment: .leading, spacing: 2) {
            Text(String(format: "%02d", slot))
              .font(.system(.caption, design: .monospaced))
              .foregroundStyle(Theme.muted)
            Text("\(stock.bySlot[slot] ?? 0)")
              .font(.headline)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(10)
          .background(Theme.surface)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
      }

      if model.letterCount > 0 {
        Stepper(value: $model.finalCount, in: 1...model.letterCount) {
          Text("Trailers finales: \(model.finalCount)")
        }
      }

      Text("Primero entran los fragmentos que todavía no se usaron. Una estrella reemplaza, en los trailers 01 a 06, a otro fragmento del mismo número.")
        .font(.subheadline)
        .foregroundStyle(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)

      AccentButton(title: "Armar \(model.finalCount)", enabled: model.letterCount > 0) {
        model.build()
      }

      if let plans = model.plans {
        ForEach(plans.trailers, id: \.index) { trailer in
          VStack(alignment: .leading, spacing: 6) {
            Text("Trailer \(trailer.index) · base \(trailer.baseLetter) · \(trailer.clips.count) clips")
              .font(.headline)
            ForEach(Array(trailer.clips.enumerated()), id: \.offset) { offset, clip in
              Text("\(offset + 1). \(clip.id)  \(Timecode.format(clip.start))  \(clip.role.rawValue)\(clip.star ? "  ESTRELLA" : "")")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(clip.role == .propio ? Theme.ink : Theme.accent)
            }
          }
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Theme.surface)
          .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        GhostButton(title: "Exportar manifiesto") {
          do {
            let url = try model.writeManifest()
            FilePickBridge.shared.share(items: [url])
          } catch {
            model.banner = error.localizedDescription
          }
        }
        AccentButton(
          title: model.exporting ? model.exportStatus : "Renderizar con marca",
          enabled: !model.exporting
        ) {
          model.startExport()
        }
        if model.exporting {
          GhostButton(title: "Cancelar exportación") {
            model.cancelExport()
          }
        }
        Text("Una pasada por trailer: corte, unión y PNG juntos. H.264, AAC 192 kbps, faststart. HDR pasa a SDR bt.709.")
          .font(.footnote)
          .foregroundStyle(Theme.muted)
      }

      GhostButton(title: "Seguir el swipe") {
        if model.cursor >= model.candidates.count, model.cursor > 0 { model.cursor -= 1 }
        model.step = .swipe
        model.playCurrent()
      }
    }
  }
}

import SwiftUI

struct ExportView: View {
  @Environment(AppModel.self) private var model
  @State private var confirmClose = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(model.exportStatus.isEmpty ? "Exportado" : model.exportStatus)
        .font(.system(.title2, design: .serif))
      Text("\(model.exportURLs.filter { $0.pathExtension == "mp4" }.count) videos y composicion.txt")
        .foregroundStyle(Theme.muted)
      ForEach(model.exportURLs, id: \.path) { url in
        Text(url.lastPathComponent)
          .font(.system(.subheadline, design: .monospaced))
          .lineLimit(1)
      }
      AccentButton(title: "Compartir", enabled: !model.exportURLs.isEmpty) {
        FilePickBridge.shared.share(items: model.exportURLs)
      }
      GhostButton(title: "Volver al armado") { model.step = .assembly }
      GhostButton(title: "Cerrar proyecto") { confirmClose = true }
      Text("Cerrar borra el video, la marca, las zonas, el swipe y las cantidades. Compartí los mp4 antes.")
        .font(.footnote)
        .foregroundStyle(Theme.muted)
    }
    .alert("¿Cerrar este proyecto?", isPresented: $confirmClose) {
      Button("Cerrar y borrar", role: .destructive) { model.resetProject() }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text("Se olvida el video, la marca de agua, los rangos, los sets y los trailers. Lo que no hayas compartido deja de estar en la app.")
    }
  }
}

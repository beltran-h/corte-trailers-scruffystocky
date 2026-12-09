import SwiftUI
import UIKit

struct ExportView: View {
  @Environment(AppModel.self) private var model
  @State private var share = false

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
      AccentButton(title: "Compartir", enabled: !model.exportURLs.isEmpty) { share = true }
      GhostButton(title: "Volver al armado") { model.step = .assembly }
    }
    .sheet(isPresented: $share) {
      ActivitySheet(items: model.exportURLs)
    }
  }
}

struct ActivitySheet: UIViewControllerRepresentable {
  var items: [URL]

  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: items, applicationActivities: nil)
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

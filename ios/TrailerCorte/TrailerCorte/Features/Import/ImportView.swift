import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct MovieFile: Transferable {
  let url: URL

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(contentType: .movie) { movie in
      SentTransferredFile(movie.url)
    } importing: { received in
      let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
      let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
      if FileManager.default.fileExists(atPath: copy.path) {
        try FileManager.default.removeItem(at: copy)
      }
      try FileManager.default.copyItem(at: received.file, to: copy)
      return MovieFile(url: copy)
    }
  }
}

struct ImportView: View {
  @Environment(AppModel.self) private var model
  @State private var pickerItem: PhotosPickerItem?
  @State private var showFile = false
  @State private var showMark = false

  var body: some View {
    @Bindable var model = model
    VStack(alignment: .leading, spacing: 16) {
      Text("Elegí el maestro. Los candidatos quedan como tiempos hasta que armes los trailers finales.")
        .font(.body)
        .foregroundStyle(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)

      PhotosPicker(selection: $pickerItem, matching: .videos) {
        Text("Elegir de Fotos")
          .font(.headline)
          .frame(maxWidth: .infinity)
          .frame(minHeight: 52)
          .background(Theme.accent)
          .foregroundStyle(Theme.accentInk)
          .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      }
      .buttonStyle(.plain)
      .onChange(of: pickerItem) { _, item in
        guard let item else { return }
        Task {
          if let movie = try? await item.loadTransferable(type: MovieFile.self) {
            await model.importVideo(url: movie.url, name: "Fotos.mov", scoped: false)
          } else {
            model.banner = "No se pudo copiar el video de Fotos."
          }
        }
      }

      GhostButton(title: "Elegir de Archivos") { showFile = true }
      GhostButton(title: model.watermark == nil ? "Marca de agua PNG" : "Cambiar marca PNG") { showMark = true }

      Stepper(value: $model.setCount, in: CorteLimits.minSets...CorteLimits.maxSets) {
        Text("Sets candidatos: \(model.setCount)")
      }
      Stepper(value: $model.clipDuration, in: CorteLimits.minClipDuration...CorteLimits.maxClipDuration, step: 0.5) {
        Text("Fragmento: \(model.clipDuration, format: .number.precision(.fractionLength(1))) s")
      }
      .onChange(of: model.clipDuration) { _, _ in
        if model.duration > 0 { model.reflow() }
      }

      if model.watermark != nil {
        Text("Marca lista: 50% de ancho, 55% de opacidad, margen 5% abajo a la izquierda.")
          .font(.footnote)
          .foregroundStyle(Theme.muted)
      }
      if model.duration > 0 {
        AccentButton(title: "Seguir a las zonas") { model.step = .zones }
      }
    }
    .fileImporter(isPresented: $showFile, allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie]) { result in
      guard case .success(let url) = result else { return }
      let scoped = url.startAccessingSecurityScopedResource()
      Task { await model.importVideo(url: url, name: url.lastPathComponent, scoped: scoped) }
    }
    .fileImporter(isPresented: $showMark, allowedContentTypes: [.png, .image]) { result in
      guard case .success(let url) = result else { return }
      model.importWatermark(url: url)
    }
  }
}

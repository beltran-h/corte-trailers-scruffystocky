import CoreTransferable
import PhotosUI
import SwiftUI
import UIKit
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

/// El `.fileImporter` de SwiftUI no presenta nada si está dentro de un `ScrollView`.
/// Este puente abre el selector de UIKit desde la ventana real y deja rastro en la consola.
@MainActor
final class FilePickBridge: NSObject, UIDocumentPickerDelegate {
  static let shared = FilePickBridge()

  private var onPick: ((URL) -> Void)?
  private var picker: UIDocumentPickerViewController?

  func share(items: [URL]) {
    let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
    guard let top = Self.topController() else {
      print("[Corte] no hay ventana para compartir")
      return
    }
    if let pop = controller.popoverPresentationController {
      pop.sourceView = top.view
      pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
      pop.permittedArrowDirections = []
    }
    print("[Corte] abriendo compartir \(items.count)")
    top.present(controller, animated: true)
  }

  func present(types: [UTType], onPick: @escaping (URL) -> Void) {
    self.onPick = onPick
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.allowsMultipleSelection = false
    picker.delegate = self
    self.picker = picker
    guard let top = Self.topController() else {
      print("[Corte] no hay ventana para abrir Archivos")
      return
    }
    print("[Corte] abriendo Archivos")
    top.present(picker, animated: true)
  }

  nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    Task { @MainActor in
      self.picker = nil
      guard let url = urls.first else {
        print("[Corte] Archivos no devolvió ninguna URL")
        return
      }
      let copy = Self.copyToTemp(url)
      print("[Corte] elegido \(copy.lastPathComponent)")
      self.onPick?(copy)
      self.onPick = nil
    }
  }

  nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    Task { @MainActor in
      print("[Corte] selector cancelado")
      self.picker = nil
      self.onPick = nil
    }
  }

  private static func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
    guard var top = window?.rootViewController else { return nil }
    while let presented = top.presentedViewController { top = presented }
    return top
  }

  private static func copyToTemp(_ url: URL) -> URL {
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    let ext = url.pathExtension.isEmpty ? "bin" : url.pathExtension
    let dest = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
    do {
      if FileManager.default.fileExists(atPath: dest.path) {
        try FileManager.default.removeItem(at: dest)
      }
      try FileManager.default.copyItem(at: url, to: dest)
      return dest
    } catch {
      print("[Corte] no se pudo copiar el archivo: \(error.localizedDescription)")
      return url
    }
  }
}

struct ImportView: View {
  @Environment(AppModel.self) private var model
  @State private var pickerItem: PhotosPickerItem?
  @State private var showMissingMark = false
  @State private var confirmClose = false

  var body: some View {
    @Bindable var model = model
    VStack(alignment: .leading, spacing: 16) {
      Text("Elegí el maestro. Los candidatos quedan como tiempos hasta que armes los trailers finales.")
        .font(.body)
        .foregroundStyle(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)

      GhostButton(title: model.watermark == nil ? "Marca de agua PNG" : "Cambiar marca PNG") {
        pickWatermark()
      }
      if model.watermark != nil {
        Text("Marca lista: 50% de ancho, 55% de opacidad, margen 5% abajo a la izquierda.")
          .font(.footnote)
          .foregroundStyle(Theme.muted)
      }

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
            print("[Corte] video de Fotos copiado")
            await model.importVideo(url: movie.url, name: "Fotos.mov", scoped: false)
            askForMarkIfNeeded()
          } else {
            print("[Corte] Fotos no entregó el video")
            model.banner = "No se pudo copiar el video de Fotos."
          }
        }
      }

      GhostButton(title: "Elegir de Archivos") {
        print("[Corte] tap Elegir de Archivos")
        FilePickBridge.shared.present(types: [.movie, .video, .mpeg4Movie, .quickTimeMovie]) { url in
          Task {
            await model.importVideo(url: url, name: url.lastPathComponent, scoped: false)
            askForMarkIfNeeded()
          }
        }
      }

      Stepper(value: $model.setCount, in: CorteLimits.minSets...CorteLimits.maxSets) {
        Text("Sets candidatos: \(model.setCount)")
      }
      Stepper(value: $model.clipDuration, in: CorteLimits.minClipDuration...CorteLimits.maxClipDuration, step: 0.5) {
        Text("Fragmento: \(model.clipDuration, format: .number.precision(.fractionLength(1))) s")
      }
      .onChange(of: model.clipDuration) { _, _ in
        if model.duration > 0 { model.reflow() }
      }

      if model.duration > 0 {
        AccentButton(title: "Seguir a las zonas") { proceed() }
      }
      if model.duration > 0 || model.watermark != nil || !model.candidates.isEmpty {
        GhostButton(title: "Cerrar proyecto") { confirmClose = true }
      }
    }
    .alert("No hay marca de agua", isPresented: $showMissingMark) {
      Button("Agregar") { pickWatermark() }
      Button("Continuar") {
        if model.duration > 0 { model.step = .zones }
      }
    } message: {
      Text("Podés agregar el PNG ahora o seguir sin marca. El trailer se exporta igual.")
    }
    .alert("¿Cerrar este proyecto?", isPresented: $confirmClose) {
      Button("Cerrar y borrar", role: .destructive) { model.resetProject() }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text("Se borra el video cargado, la marca, los rangos, la cantidad de sets y la de trailers.")
    }
  }

  private func pickWatermark() {
    print("[Corte] tap marca de agua")
    FilePickBridge.shared.present(types: [.png, .image]) { url in
      model.importWatermark(url: url)
    }
  }

  private func proceed() {
    if model.watermark == nil {
      showMissingMark = true
    } else {
      model.step = .zones
    }
  }

  private func askForMarkIfNeeded() {
    guard model.duration > 0, model.watermark == nil else { return }
    model.step = .source
    showMissingMark = true
  }
}

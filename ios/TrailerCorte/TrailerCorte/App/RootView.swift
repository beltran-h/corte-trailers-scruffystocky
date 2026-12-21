import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          if let banner = model.banner {
            Text(banner)
              .font(.subheadline)
              .foregroundStyle(Theme.ink)
              .padding(12)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Theme.surface)
              .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
          }
          switch model.step {
          case .source:
            ImportView()
          case .zones:
            SegmentSetupView()
          case .swipe:
            SwipeCurationView()
          case .assembly:
            AssemblyView()
          case .export:
            ExportView()
          }
        }
        .padding(20)
      }
    }
    .background(Theme.canvas)
    .foregroundStyle(Theme.ink)
  }

  private var header: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Corte")
          .font(.system(size: 34, weight: .medium, design: .serif))
        Text(stepTitle)
          .font(.subheadline)
          .foregroundStyle(Theme.muted)
      }
      Spacer()
      if model.step != .source {
        Button("Inicio") {
          model.player.pause()
          model.step = .source
        }
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Theme.accentInk)
          .padding(.horizontal, 12)
          .frame(minHeight: 44)
          .background(Theme.accent)
          .clipShape(Capsule())
          .disabled(model.exporting)
          .opacity(model.exporting ? 0.45 : 1)
      }
    }
    .padding(.horizontal, 20)
    .padding(.top, 12)
    .padding(.bottom, 8)
  }

  private var stepTitle: String {
    switch model.step {
    case .source: return "Video maestro"
    case .zones: return "Zonas útiles"
    case .swipe: return "Curaduría"
    case .assembly: return "Armado"
    case .export: return "Pasada final"
    }
  }
}

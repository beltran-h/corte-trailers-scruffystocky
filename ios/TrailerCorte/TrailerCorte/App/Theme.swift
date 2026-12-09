import SwiftUI

enum Theme {
  static let canvas = Color(red: 0.063, green: 0.067, blue: 0.055)
  static let surface = Color(red: 0.110, green: 0.122, blue: 0.094)
  static let raised = Color(red: 0.149, green: 0.165, blue: 0.125)
  static let ink = Color(red: 0.957, green: 0.945, blue: 0.902)
  static let muted = Color(red: 0.639, green: 0.620, blue: 0.557)
  static let line = Color(red: 0.204, green: 0.220, blue: 0.173)
  static let accent = Color(red: 0.875, green: 0.949, blue: 0.353)
  static let accentInk = Color(red: 0.090, green: 0.094, blue: 0.039)
}

struct AccentButton: View {
  var title: String
  var enabled: Bool = true
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.headline)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 52)
        .background(enabled ? Theme.accent : Theme.raised)
        .foregroundStyle(enabled ? Theme.accentInk : Theme.muted)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
  }
}

struct GhostButton: View {
  var title: String
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.headline)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 52)
        .background(Theme.surface)
        .foregroundStyle(Theme.ink)
        .overlay(
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(Theme.line, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(.plain)
  }
}

import SwiftUI

struct SegmentSetupView: View {
  @Environment(AppModel.self) private var model
  @State private var in1 = ""
  @State private var out1 = ""
  @State private var in2 = ""
  @State private var out2 = ""

  var body: some View {
    @Bindable var model = model
    let issues = model.issues()
    VStack(alignment: .leading, spacing: 18) {
      PlayerStage(watermark: model.watermark)
      ZoneStrip(duration: model.duration, seg1: model.seg1, seg2: model.seg2)

      VStack(alignment: .leading, spacing: 8) {
        Text("Segmento 1 · Previa · slot 01")
          .font(.headline)
        Text("\(Timecode.format(model.seg1.start))  →  \(Timecode.format(model.seg1.end))")
          .font(.system(.subheadline, design: .monospaced))
          .foregroundStyle(Theme.muted)
        DualRangeSlider(
          bounds: 0...max(model.seg2.start, model.clipDuration),
          lower: $model.seg1.start,
          upper: $model.seg1.end,
          minimumSpan: model.clipDuration,
          onScrub: { model.player.seek(to: $0, exact: false) },
          onScrubEnd: { model.player.seek(to: $0, exact: true) }
        )
      }

      VStack(alignment: .leading, spacing: 8) {
        Text("Segmento 2 · Acción · slots 02 a 07")
          .font(.headline)
        Text("\(Timecode.format(model.seg2.start))  →  \(Timecode.format(model.seg2.end))")
          .font(.system(.subheadline, design: .monospaced))
          .foregroundStyle(Theme.muted)
        DualRangeSlider(
          bounds: model.seg1.end...max(model.duration, model.seg1.end + 6 * model.clipDuration),
          lower: $model.seg2.start,
          upper: $model.seg2.end,
          minimumSpan: 6 * model.clipDuration,
          onScrub: { model.player.seek(to: $0, exact: false) },
          onScrubEnd: { model.player.seek(to: $0, exact: true) }
        )
      }

      timeFields
      HStack(spacing: 10) {
        GhostButton(title: "Ver previa") {
          model.player.playOnce(start: model.seg1.start, end: model.seg1.end) {}
        }
        GhostButton(title: "Ver acción") {
          model.player.playOnce(start: model.seg2.start, end: model.seg2.end) {}
        }
      }
      GhostButton(title: "Reacomodar zonas") { model.reflow(); syncFields() }

      ForEach(issues, id: \.code) { issue in
        Text(issue.message)
          .font(.subheadline)
          .foregroundStyle(Theme.ink)
      }

      AccentButton(title: "Generar \(model.setCount) sets", enabled: issues.isEmpty) {
        model.generate()
      }
      Text("No se crean \(model.setCount * 7) archivos. Solo la tabla de tiempos.")
        .font(.footnote)
        .foregroundStyle(Theme.muted)
    }
    .onAppear { syncFields() }
  }

  private var timeFields: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Tiempos exactos")
        .font(.headline)
      field("Previa in", text: $in1)
      field("Previa out", text: $out1)
      field("Acción in", text: $in2)
      field("Acción out", text: $out2)
      GhostButton(title: "Aplicar tiempos") { applyFields() }
    }
  }

  private func field(_ title: String, text: Binding<String>) -> some View {
    HStack {
      Text(title)
        .frame(width: 92, alignment: .leading)
        .foregroundStyle(Theme.muted)
      TextField("0:00.00", text: text)
        .font(.system(.body, design: .monospaced))
        .textFieldStyle(.plain)
        .padding(10)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
  }

  private func syncFields() {
    in1 = Timecode.format(model.seg1.start)
    out1 = Timecode.format(model.seg1.end)
    in2 = Timecode.format(model.seg2.start)
    out2 = Timecode.format(model.seg2.end)
  }

  private func applyFields() {
    guard let a = Timecode.parse(in1), let b = Timecode.parse(out1), let c = Timecode.parse(in2), let d = Timecode.parse(out2) else {
      model.banner = "Usá segundos o HH:MM:SS.ss."
      return
    }
    model.seg1 = TimeRange(start: a, end: b)
    model.seg2 = TimeRange(start: c, end: d)
    model.player.seek(to: a)
    model.banner = nil
  }
}

private struct ZoneStrip: View {
  var duration: Double
  var seg1: TimeRange
  var seg2: TimeRange

  var body: some View {
    GeometryReader { geo in
      let width = max(geo.size.width, 1)
      ZStack(alignment: .leading) {
        Theme.raised
        block(seg1, width, Theme.accent.opacity(0.9))
        ForEach(0..<6, id: \.self) { index in
          let length = seg2.duration / 6
          let start = seg2.start + length * Double(index)
          block(TimeRange(start: start, end: start + length), width, index.isMultiple(of: 2) ? Theme.accent.opacity(0.55) : Theme.accent.opacity(0.28))
        }
      }
    }
    .frame(height: 28)
    .clipShape(Capsule())
    .accessibilityLabel("Mapa de zonas")
  }

  private func block(_ range: TimeRange, _ width: CGFloat, _ color: Color) -> some View {
    let safe = max(duration, 0.001)
    return color
      .frame(width: max(0, CGFloat(range.duration / safe) * width))
      .offset(x: CGFloat(range.start / safe) * width)
  }
}

import SwiftUI

@main
struct TrailerCorteApp: App {
  @State private var model = AppModel()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(model)
        .preferredColorScheme(.dark)
        .task { await model.restore() }
    }
  }
}

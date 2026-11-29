import SwiftUI

/// The whole app after the splash: main menu ⇄ game ⇄ dialogs (main.ts).
struct KernelRootView: View {
  @State private var model = KernelModel()
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    ZStack {
      UITone.bgDeep.ignoresSafeArea()
      if model.game != nil && model.mode != .title {
        GameScreenView(model: model)
          .transition(.opacity)
      } else {
        MainMenuView(model: model)
          .transition(.opacity)
      }
      if model.panel != .none {
        DialogHost(model: model)
          .transition(.opacity)
          .zIndex(10)
      }
    }
    .animation(.easeOut(duration: 0.18), value: model.panel)
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { model.appWentInactive() }
    }
    .persistentSystemOverlays(model.game != nil ? .hidden : .automatic)
  }
}

/// Routes `model.panel` to its screen (main.ts dialog()).
struct DialogHost: View {
  @Bindable var model: KernelModel

  var body: some View {
    ZStack {
      // Dim, blurred backdrop: the game or menu stays visible behind the centred sheet.
      Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
      UITone.bgDeep.opacity(0.72).ignoresSafeArea()
      switch model.panel {
      case .none: EmptyView()
      case .settings, .controls: PauseMenuView(model: model)
      case .runStart: RunStartView(model: model)
      case .terminal: TerminalView(model: model)
      case .vestidor: VestidorView(model: model)
      case .dead, .clear: RunEndView(model: model, won: model.panel == .clear)
      case .victory: VictoryView(model: model)
      case .endlessPick: EndlessPickView(model: model)
      case .mapa: FullMapView(model: model)
      case .arsenal: ArsenalView(model: model)
      case .shop: RipperdocView(model: model)
      case .lore:
        if let log = model.currentLore { LoreLogView(log: log) { model.close() } }
      case .codice: CodiceView(model: model)
      }
    }
  }
}

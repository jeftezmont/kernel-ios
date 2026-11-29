import SwiftUI

// The dialogs built by main.ts dialog(): pause family (Partida / Ajustes / Controles), run-start,
// terminal, dead / clear, victory, endless-pick, full map. Touch layout: full-screen menu shell.

/// Readable column inside a menu shell (`.card-body > * { max-width: 720px }`).
struct DialogBody<Content: View>: View {
  var maxWidth: CGFloat = 560
  @ViewBuilder var content: () -> Content
  var body: some View {
    ScrollView {
      VStack(alignment: .center, spacing: 12) { content() }
        .multilineTextAlignment(.center)
        .frame(maxWidth: maxWidth, alignment: .center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
    .scrollBounceBehavior(.basedOnSize)
  }
}

struct BodyText: View {
  let text: String
  var color: Color = UITone.body
  init(_ text: String, color: Color = UITone.body) { self.text = text; self.color = color }
  var body: some View {
    Text(text).font(.mono(13)).foregroundStyle(color).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
  }
}

/// Two-column grid of secondary buttons (`.menu-grid`).
struct MenuGrid<Content: View>: View {
  @ViewBuilder var content: () -> Content
  var body: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) { content() }
  }
}

private func runEventView(_ g: Game) -> some View {
  VStack(alignment: .leading, spacing: 6) {
    if let e = UIBridge.runEvent(g) {
      Text("\(Text(e.title).bold().foregroundColor(Neon.amber)) \(Text(e.line).foregroundColor(UITone.body))")
        .font(.mono(12))
    }
    if let active = UIBridge.activeEndless(g) {
      Text("Sin fin · \(active) · puntos ×\(String(format: "%.2f", UIBridge.endlessMultiplier(g)))")
        .font(.mono(12)).foregroundStyle(Neon.pink)
    }
  }
}

// MARK: - Pause family (Prompt 33)

struct PauseMenuView: View {
  @Bindable var model: KernelModel

  private var tabs: [ShellTab] {
    (model.game != nil ? [ShellTab(id: SettingsTab.partida.rawValue, label: "Partida")] : []) +
      [ShellTab(id: SettingsTab.ajustes.rawValue, label: "Ajustes"), ShellTab(id: SettingsTab.controles.rawValue, label: "Controles")]
  }

  var body: some View {
    let tab = model.game == nil && model.settingsTab == .partida ? .ajustes : model.settingsTab
    MenuShell(title: "AJUSTES", tabs: tabs, current: tab.rawValue,
              onTab: { model.settingsTab = SettingsTab(rawValue: $0) ?? .ajustes },
              onClose: { model.back() }) {
      DialogBody {
        switch tab {
        case .partida: if let g = model.game { partida(g) }
        case .ajustes: ajustes
        case .controles: controles
        }
      }
    }
  }

  @ViewBuilder private func partida(_ g: Game) -> some View {
    let _ = model.revision
    Text("PARTIDA EN PAUSA").font(.mono(22, .bold, italic: true)).foregroundStyle(UITone.ink)
    BodyText("Piso \(g.level) · Dificultad \(UIBridge.label(g.difficulty)) · Puntos \(g.score)")
    runEventView(g)
    let mods = g.mods.sorted().map { implants[$0] }
    BodyText("Implantes · " + (mods.isEmpty ? "Ninguno instalado" : mods.joined(separator: ", ")))
    Button("Reanudar partida") { model.back() }
      .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
    MenuGrid {
      Button("Repetir tutorial") { model.repeatTutorial() }.buttonStyle(NeonButtonStyle(fullWidth: true))
      Button("Salir al menú principal") { model.home() }.buttonStyle(NeonButtonStyle(fullWidth: true))
    }
  }

  @ViewBuilder private var ajustes: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 6) {
      NeonToggleRow(label: "Apuntado asistido", isOn: $model.aimAssist)
      NeonToggleRow(label: "Disparo automático", isOn: $model.autoAim)
      NeonToggleRow(label: "Consejos de juego", isOn: $model.tipsOn)
    }
    MenuGrid {
      Button { model.mute() } label: {
        Label(model.muted ? "Activar sonido" : "Silenciar sonido", systemImage: model.muted ? "speaker.slash" : "speaker.wave.2")
      }
      .buttonStyle(NeonButtonStyle(fullWidth: true))
      Button(model.crt ? "Desactivar efecto CRT" : "Activar efecto CRT") { model.crt.toggle() }
        .buttonStyle(NeonButtonStyle(fullWidth: true))
    }
    if model.game == nil {
      Text(model.muted ? "SIN SONIDO" : "CON SONIDO").font(.mono(10)).tracking(1.7).foregroundStyle(UITone.label)
    }
  }

  @ViewBuilder private var controles: some View {
    let rows: [(String, String)] = [
      ("Mando izquierdo", "Arrastra para moverte"),
      ("Mando derecho", "Apunta y dispara solo; arrastra para apuntar a mano"),
      ("Salto", "Esquivar o ir al disco"),
      ("PEM", "Limpiar proyectiles"),
      ("Inv.", "Inventario"),
      ("Usar", "Abrir, comprar o subir"),
      ("Minimapa", "Toca para abrir el mapa del piso"),
    ]
    Text("CONTROLES").font(.mono(22, .bold, italic: true)).foregroundStyle(UITone.ink)
    VStack(spacing: 0) {
      ForEach(rows, id: \.0) { row in
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          Text(row.0).font(.mono(12)).foregroundStyle(Color(hex: "#a6b7c3"))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(hex: "#41505e"), lineWidth: 1))
          Spacer(minLength: 8)
          Text(row.1).font(.mono(13)).foregroundStyle(Color(hex: "#c8d4dd")).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(UITone.rule).frame(height: 1) }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

// MARK: - Run start (INICIAR INCURSIÓN)

struct RunStartView: View {
  @Bindable var model: KernelModel

  var body: some View {
    let p = model.progression
    let floors = p.checkpoints.sorted().map { id in
      (id: id, title: id == 1 ? "Piso 1" : "Piso \(id) · \((id - 1) * PROGRESSION.checkpointCredits) CR · puntos ×0.5")
    }
    let arms = p.unlocks.weapons.sorted().map { (id: $0, title: weapons[$0]) }
    let diffs = UIBridge.difficulties.map { (id: $0, title: UIBridge.label($0)) }
    MenuShell(title: "INICIAR INCURSIÓN", onClose: { model.back() }) {
      // Landscape: choices on the left, a summary with the always-visible JUGAR on the right.
      HStack(spacing: 0) {
        ScrollView {
          VStack(spacing: 16) {
            NeonChoiceRow(label: "Elevador", options: floors, selection: $model.startingFloor)
            NeonChoiceRow(label: "Arma", options: arms, selection: $model.startingWeapon)
            NeonChoiceRow(label: "Dificultad", options: diffs, selection: $model.startingDifficulty)
          }
          .padding(20)
          .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        Rectangle().fill(UITone.rule).frame(width: 1)
        VStack(spacing: 12) {
          Spacer(minLength: 0)
          ItemIconView(id: weapons[model.startingWeapon], color: UITone.c, size: 44)
            .frame(width: 76, height: 76)
            .background(Circle().fill(UITone.panel2))
            .overlay(Circle().strokeBorder(UITone.rule, lineWidth: 1))
          Text(weapons[model.startingWeapon]).font(.mono(15, .bold)).foregroundStyle(UITone.ink)
            .multilineTextAlignment(.center)
          Text("Piso \(model.startingFloor) · \(UIBridge.label(model.startingDifficulty))")
            .font(.mono(12, .semibold)).foregroundStyle(UITone.c)
          Text(UIBridge.note(model.startingDifficulty))
            .font(.mono(11)).foregroundStyle(UITone.mut).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
          Button { model.start() } label: {
            HStack(spacing: 10) { Triangle().fill(Color(hex: "#071b1c")).frame(width: 9, height: 11); Text("JUGAR") }
          }
          .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 54, fullWidth: true))
          .accessibilityHint("Empieza la incursión con esta configuración")
        }
        .padding(20)
        .frame(width: 250)
      }
    }
    .onAppear {
      if !p.checkpoints.contains(model.startingFloor) { model.startingFloor = 1 }
      if !p.unlocks.weapons.contains(model.startingWeapon) { model.startingWeapon = 0 }
    }
  }
}

// MARK: - Terminal (unlocks with fragments)

struct TerminalView: View {
  @Bindable var model: KernelModel

  var body: some View {
    let _ = model.revision
    let p = model.progression
    let u = p.unlocks
    MenuShell(title: "TERMINAL", onClose: { model.back() }) {
      DialogBody(maxWidth: 900) {
        Text("\(p.fragments) ◆ FRAGMENTOS").font(.mono(15, .semibold)).foregroundStyle(Neon.lime)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 8)], spacing: 8) {
          ForEach(weapons.indices, id: \.self) { i in
            item("weapon-\(i)", weapons[i], PROGRESSION.weaponUnlock, u.weapons.contains(i))
          }
          ForEach(IMPLANT.siphon..<implants.count, id: \.self) { id in
            if id != IMPLANT.nullwall {
              item("implant-\(id)", implants[id], PROGRESSION.implantUnlock, u.implants.contains(id))
            }
          }
          item("credits", "+10 CR iniciales", PROGRESSION.startingCreditsCost, u.credits)
          item("reroll", "1 reroll gratis por piso", PROGRESSION.rerollCost, u.reroll)
          item("heart", "+1 corazón máximo", PROGRESSION.heartCost, u.heart)
        }
        Button("Vestidor") { model.dialog(.vestidor) }
          .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
          .padding(.top, 6)
      }
    }
  }

  private func item(_ id: String, _ label: String, _ cost: Int, _ bought: Bool) -> some View {
    Button { model.unlock(id) } label: {
      HStack {
        ItemIconView(id: label, color: bought ? Neon.lime : UITone.c, size: 22)
        Text(label).font(.mono(13)).foregroundStyle(UITone.ink).lineLimit(2).multilineTextAlignment(.leading)
        Spacer(minLength: 6)
        Text(bought ? "DESBLOQUEADO" : "\(cost) ◆").font(.mono(11, .bold)).foregroundStyle(bought ? Neon.lime : UITone.c)
      }
      .padding(.horizontal, 12)
      .frame(minHeight: 52)
      .background(UITone.panel2)
      .roundedEdge(bought ? Neon.lime.opacity(0.4) : UITone.line, lineWidth: 1)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(bought || model.progression.fragments < cost)
    .opacity(!bought && model.progression.fragments < cost ? 0.45 : 1)
    .accessibilityLabel("\(label), \(bought ? "desbloqueado" : "\(cost) fragmentos")")
  }
}

// MARK: - Dead / clear

struct RunEndView: View {
  @Bindable var model: KernelModel
  let won: Bool

  var body: some View {
    MenuShell(title: won ? "PISO SUPERADO" : "SEÑAL PERDIDA", onClose: nil) {
      DialogBody(maxWidth: 520) {
        if let g = model.game {
          BodyText("Piso \(g.level)  /  Puntos \(g.score)")
          if !won && g.canRevive {
            Button("Revivir · \(PROGRESSION.reviveCost) fragmentos") { model.revive() }
              .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
          }
          if won {
            Button("Avanzar al siguiente piso") { model.next() }
              .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
          }
          Button("Reiniciar") { model.start() }
            .buttonStyle(NeonButtonStyle(kind: !won && !g.canRevive ? .primary : .normal, minHeight: 48, fullWidth: true))
          Button("Menú principal") { model.home() }
            .buttonStyle(NeonButtonStyle(minHeight: 48, fullWidth: true))
        }
      }
    }
  }
}

// MARK: - Victory

struct VictoryView: View {
  @Bindable var model: KernelModel

  var body: some View {
    MenuShell(title: "ROOT // KERNEL CAÍDO", onClose: nil) {
      DialogBody(maxWidth: 560) {
        if let g = model.game {
          let elapsed = Int(g.runTime)
          Text("VICTORIA · PISO \(g.level)").font(.mono(12, .semibold)).tracking(1.7).foregroundStyle(Neon.lime)
          HStack(spacing: 8) {
            stat("\(elapsed / 60):\(uiPad(elapsed % 60, 2))", "TIEMPO")
            stat("\(g.kills)", "BAJAS")
            stat("+\(g.runFragments)", "FRAGMENTOS")
          }
          if g.cosmeticToastTime > 0 {
            Text(g.cosmeticToast).font(.mono(12, .semibold)).tracking(1.7).foregroundStyle(Neon.amber)
          }
          Button("Modo sin fin") { model.next() }
            .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
          Button("Terminal") { model.victoryTerminal() }
            .buttonStyle(NeonButtonStyle(minHeight: 48, fullWidth: true))
        }
      }
    }
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(spacing: 4) {
      Text(value).font(.mono(22, .bold)).foregroundStyle(UITone.ink)
      Text(label).font(.mono(10)).tracking(1.7).foregroundStyle(UITone.label)
    }
    .frame(maxWidth: .infinity, minHeight: 70)
    .background(UITone.panel2)
    .roundedEdge(UITone.line, lineWidth: 1)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Endless pick (Prompt 36)

struct EndlessPickView: View {
  @Bindable var model: KernelModel
  @State private var offer: [EndlessModifier] = []

  var body: some View {
    MenuShell(title: "MODO SIN FIN · ELIGE UN MODIFICADOR", onClose: { model.back() }) {
      DialogBody(maxWidth: 960) {
        if let g = model.game {
          BodyText("Piso \(g.level + 1) · cada uno sube la dificultad y tus puntos. Se acumulan.")
          HStack(alignment: .top, spacing: 10) {
            ForEach(Array(offer.enumerated()), id: \.element.id) { i, m in
              let d = describeModifier(m, g.endlessState)
              Button { model.chooseEndless(m.id) } label: {
                VStack(alignment: .leading, spacing: 8) {
                  HStack {
                    Text("\(i + 1)").font(.mono(11, .bold)).frame(width: 20, height: 20)
                      .overlay(Rectangle().strokeBorder(lineWidth: 1)).foregroundStyle(UITone.c)
                    Spacer()
                    Text(d.stackLabel).font(.mono(10, .semibold)).foregroundStyle(UITone.mut)
                  }
                  Text(d.title).font(.mono(15, .bold)).foregroundStyle(UITone.ink).fixedSize(horizontal: false, vertical: true)
                  Text(d.line).font(.mono(12)).foregroundStyle(UITone.body).fixedSize(horizontal: false, vertical: true)
                  Spacer(minLength: 0)
                  Text(d.scoreLabel).font(.mono(12, .semibold)).italic().foregroundStyle(Neon.lime)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
                .background(UITone.panel2)
                .roundedEdge(UITone.line, lineWidth: 1)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .accessibilityLabel("\(d.title). \(d.line). \(d.scoreLabel)")
            }
          }
          if let active = UIBridge.activeEndless(g) {
            Text("Activos · \(active)").font(.mono(12)).foregroundStyle(Neon.pink)
          }
        }
      }
    }
    .onAppear { if offer.isEmpty, let g = model.game { offer = g.prepareEndlessOffer() } }
  }
}

// MARK: - Full map (Prompt 37)

struct FullMapView: View {
  @Bindable var model: KernelModel

  var body: some View {
    if let g = model.game {
      MenuShell(title: "MAPA · PISO \(uiPad(g.level, 2))", onClose: { model.close() }) {
        HStack(alignment: .top, spacing: 14) {
          VStack(alignment: .leading, spacing: 8) {
            Text("\(Text(floorLabel(g)).bold()) · Dificultad \(UIBridge.label(g.difficulty))")
              .font(.mono(12)).foregroundStyle(UITone.body)
            runEventView(g)
            Canvas { c, size in drawFullMap(c, size: size, game: g) }
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .accessibilityLabel("Mapa del piso \(g.level)")
          }
          ScrollView {
            VStack(alignment: .leading, spacing: 6) {
              ForEach(MapLegend.states, id: \.0) { st in legendRow(g, kind: nil, state: st.0, text: st.1) }
              Rectangle().fill(UITone.rule).frame(height: 1).padding(.vertical, 4)
              ForEach(MapLegend.kinds(g), id: \.self) { k in legendRow(g, kind: k, state: nil, text: mapKindName(k)) }
            }
          }
          .frame(width: 190)
        }
        .padding(14)
      }
    }
  }

  private func legendRow(_ g: Game, kind: MapKind?, state: String?, text: String) -> some View {
    HStack(spacing: 8) {
      Canvas { c, size in drawMapLegendIcon(c, size: size, game: g, kind: kind, state: state) }
        .frame(width: 30, height: 22)
      Text(text).font(.mono(11)).foregroundStyle(UITone.body)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Legend entries of fullMapHtml (minimap.ts LEGEND_STATES + room kinds present on the floor).
enum MapLegend {
  static let states: [(String, String)] = [
    ("current", "Estás aquí"), ("visited", "Visitada"), ("known", "Tras una puerta"), ("far", "Sin explorar"), ("cleared", "Despejada"),
  ]
  static func kinds(_ g: Game) -> [MapKind] {
    let present = Set(g.visibleRooms.map { mapKindOf(mapRoom($0)) })
    return MapKind.allCases.filter { present.contains($0) }
  }
}

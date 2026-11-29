import SwiftUI

/// The run screen: the world canvas (Render agent), driven by TimelineView like main.ts frame(),
/// with the touch HUD and controls on top (src/mobile.css landscape layout).
struct GameScreenView: View {
  @Bindable var model: KernelModel

  var body: some View {
    GeometryReader { geo in
      let s = UIScale(size: geo.size)
      TimelineView(.animation(minimumInterval: nil, paused: model.panel != .none)) { ctx in
        let t = ctx.date.timeIntervalSinceReferenceDate
        let _ = model.frame(t)
        // Keep the bottom wall above the weapon strip (bigger on iPad).
        let _ = (RenderState.shared.bottomReservePoints = Double(64 * s.k))
        ZStack {
          if let g = model.game {
            Canvas { c, size in
              renderGame(c, size: size, game: g, time: t,
                         touchAssist: model.aimAssist || model.autoAim,
                         autoTarget: model.autoTarget.map { Point($0.x, $0.y) })
            }
            .ignoresSafeArea()
            .accessibilityLabel("Arena de combate vectorial de KERNEL")
            GlitchOverlay(on: g.breaching || g.vent > 0 || g.damageFlash > 0)
            if model.crt { ScanlinesOverlay(opacity: 0.1).ignoresSafeArea() }
            TouchControlsView(model: model, game: g, scale: s)
            HUDView(model: model, game: g, scale: s, now: t)
          }
        }
      }
    }
    .background(UITone.bgDeep.ignoresSafeArea())
    .statusBarHidden()
  }
}

/// `.glitch .scan`: pink / cyan inner glow while breaching, venting or hurt.
struct GlitchOverlay: View {
  let on: Bool
  var body: some View {
    if on {
      ZStack {
        LinearGradient(colors: [Color(hex: "#ff286a").opacity(0.35), .clear], startPoint: .leading, endPoint: .init(x: 0.12, y: 0.5))
        LinearGradient(colors: [.clear, Color(hex: "#00eafa").opacity(0.28)], startPoint: .init(x: 0.88, y: 0.5), endPoint: .trailing)
        ScanlinesOverlay(opacity: 0.06)
      }
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }
}

// MARK: - HUD

struct HUDView: View {
  @Bindable var model: KernelModel
  let game: Game
  let scale: UIScale
  let now: Double

  var body: some View {
    let g = game
    let k = scale.k
    ZStack(alignment: .topLeading) {
      // Top-left stats (#estadisticas in landscape touch)
      VStack(alignment: .leading, spacing: 4 * k) {
        HStack(alignment: .top, spacing: 22 * k) {
          lifeBlock(g, k)
          heatBlock(g, k)
        }
        equipmentLine(g, k)
        // .hud-rail-movil
        HStack(spacing: 8) {
          Text(floorLabel(g)).foregroundStyle(Color(hex: "#7f98a4"))
          Text(uiPad(g.score, 6)).foregroundStyle(Color(hex: "#a5fff3")).bold()
        }
        .font(.mono(9.5 * k)).tracking(1.4)
        .shadow(color: UITone.bgDeep, radius: 2)
      }
      .padding(.leading, HUDInset.side)
      .padding(.top, HUDInset.top)
      .allowsHitTesting(false)

      // Centre messages (.mensajes-movil): weapon toast, first-room door hint, tutorial card.
      VStack(spacing: 6) {
        if model.weaponToastTime > 0 {
          Text(weapons[g.weapon])
            .font(.mono(14 * k, .bold, italic: true))
            .foregroundStyle(.white)
            .shadow(color: UITone.cyanHot.opacity(0.55), radius: 8)
        }
        if g.room.type == .start && g.level == 1 && model.tutorial.hidden {
          Text("Cruza la puerta cian para entrar al siguiente sector.")
            .font(.mono(11 * k)).foregroundStyle(Color(hex: "#b9d5db"))
            .shadow(color: .black, radius: 3)
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 64 * k)
      .padding(.horizontal, 180 * k)
      .allowsHitTesting(false)

      // Tutorial / tip card: bottom centre, between the stick and SALTO, above the weapon strip,
      // so it never covers the player (who starts in the middle of the room).
      if !model.tutorial.hidden {
        TutorialCardView(tutorial: model.tutorial, tick: now)
          .frame(maxWidth: 330 * k)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .padding(.top, 34 * k)
      }

      // Top-right: minimap (tap → full map) and pause.
      HStack(alignment: .top, spacing: 8) {
        Spacer()
        Button { model.toggleFullMap() } label: {
          let natural = minimapNaturalSize(g)
          let f = natural.width > 0 ? min(0.62 * k, 170 * k / natural.width, 120 * k / natural.height) : 0
          Canvas { c, size in drawMinimap(c, size: size, game: g) }
            .frame(width: max(44, natural.width * f), height: max(44, natural.height * f))
            .neonGlass(UITone.c, strength: 0.08, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous), interactive: false)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Abrir mapa del piso")
        Button { model.pausePressed() } label: {
          Image(systemName: "pause.fill")
            .font(.system(size: 18 * k, weight: .bold))
            .foregroundStyle(UITone.c)
            .frame(width: 48 * k, height: 48 * k)
            .neonGlass(UITone.c, strength: 0.15, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(Color(hex: "#37636d"), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pausa y ajustes")
      }
      .padding(.top, HUDInset.top)
      .padding(.trailing, HUDInset.side)

      if now < model.weaponSelectorUntil {
        WeaponSelectorView(model: model, game: g, scale: scale)
      }
    }
    // Fill the screen so the HUD pins to the top corners instead of centring on its content.
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // Landscape: the side safe areas only matter mid-height (Dynamic Island / camera); the top
    // corners are free, so the HUD sits a fixed distance from the physical edges on both sides.
    .ignoresSafeArea(.container, edges: .horizontal)
  }

  private func floorLabel(_ g: Game) -> String {
    let objective = g.objective.isEmpty ? UIBridge.roomName(g).uppercased() : g.objective
    return "PISO \(uiPad(g.level, 2)) · \(objective)"
  }

  private func lifeBlock(_ g: Game, _ k: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 4 * k) {
      Text("VIDA").font(.mono(10.5 * k, .semibold)).tracking(1).foregroundStyle(Color(hex: "#ffaac5"))
      HStack(spacing: 3 * k) {
        if g.maxHp <= 6 {
          ForEach(0..<max(0, g.maxHp), id: \.self) { i in HeartIcon(empty: i >= max(0, g.hp), size: 20 * k) }
        } else {
          HeartIcon(size: 20 * k)
          Text("\(g.hp)/\(g.maxHp)").font(.mono(13 * k, .semibold)).foregroundStyle(UITone.ink)
        }
        if g.armor > 0 {
          ForEach(0..<g.armor, id: \.self) { _ in ShieldIcon(size: 20 * k) }.padding(.leading, 4)
        }
      }
      .shadow(color: Color(hex: "#ff4276").opacity(0.23), radius: 3)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(g.hp) de \(g.maxHp) corazones, blindaje \(g.armor)")
  }

  private func heatBlock(_ g: Game, _ k: CGFloat) -> some View {
    let label = g.breaching ? "BRECHA" : g.vent > 0 ? "VENTILANDO" : "CALOR"
    let tint = g.cooling ? UITone.heatCool : g.hot ? UITone.heatHot : UITone.heatWarm
    let text = g.cooling ? Color(hex: "#79dfff") : g.hot ? Color(hex: "#ff668c") : Color(hex: "#ffcc64")
    let carga = min(1, (ceil(g.heat / 10) * 10) / 100)
    return VStack(alignment: .leading, spacing: 4 * k) {
      Text(label).font(.mono(10.5 * k, .semibold)).tracking(1).foregroundStyle(UITone.label)
      HStack(spacing: 9 * k) {
        // #termometro: segmented bar
        ZStack(alignment: .leading) {
          Rectangle().fill(Color(hex: "#34333e"))
          Rectangle().fill(tint).frame(width: 104 * k * carga)
          HStack(spacing: 0) {
            ForEach(0..<10, id: \.self) { _ in
              Color.clear.frame(width: 104 * k * 0.08)
              Color(hex: "#101720").frame(width: 104 * k * 0.02)
            }
          }
        }
        .frame(width: 104 * k, height: 7 * k)
        .clipped()
        Text("\(Int(ceil(g.heat))) °C").font(.mono(16 * k, .semibold)).foregroundStyle(text).lineLimit(1)
      }
      .frame(height: 20 * k)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(label): \(Int(ceil(g.heat))) grados")
  }

  private func equipmentLine(_ g: Game, _ k: CGFloat) -> some View {
    let pu = g.powerup.map { UIBridge.powerupShort($0).uppercased() } ?? "SIN POWER-UP"
    let text = "\(g.credits) CR · PEM ×\(g.emp) · \(pu)" + (g.keys > 0 ? " · LLAVE ×\(g.keys)" : "")
    return HStack(spacing: 7) {
      Rectangle().fill(Color(hex: "#c2ed8d")).frame(width: 8 * k, height: 8 * k)
      Text(text).font(.mono(12 * k)).foregroundStyle(Color(hex: "#c2ed8d")).lineLimit(1)
    }
    .padding(.top, 6 * k)
  }
}

// MARK: - Weapon selector (index.html #selector-arma, touch version)

struct WeaponSelectorView: View {
  @Bindable var model: KernelModel
  let game: Game
  let scale: UIScale

  var body: some View {
    let g = game
    let k = scale.k
    VStack(spacing: 10) {
      HStack(spacing: 14) {
        Eyebrow(text: "SELECTOR DE ARMA")
        Text("\((g.inventory.firstIndex(of: g.weapon) ?? 0) + 1) / 3").font(.mono(19 * k, .semibold)).foregroundStyle(UITone.ink)
      }
      HStack(spacing: 12 * k) {
        ForEach(0..<3, id: \.self) { slot in
          card(slot, g, k)
        }
      }
      Text("Toca una tarjeta o desliza ← → · se cierra solo").font(.mono(10)).tracking(0.8).foregroundStyle(UITone.mut)
    }
    .padding(.top, 14)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RadialGradient(colors: [UITone.bgDeep.opacity(0.75), UITone.bgDeep.opacity(0.94)], center: .center, startRadius: 40, endRadius: 500).ignoresSafeArea())
    .gesture(DragGesture(minimumDistance: 24).onEnded { v in
      model.cycleWeapon(v.translation.width > 0 ? 1 : -1)
    })
  }

  @ViewBuilder private func card(_ slot: Int, _ g: Game, _ k: CGFloat) -> some View {
    let w: Int? = slot < g.inventory.count ? g.inventory[slot] : nil
    let active = w == g.weapon
    Button { model.selectSlot(slot) } label: {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("\(slot + 1)").font(.mono(11, .bold)).frame(width: 18, height: 18)
            .background(active ? UITone.cyanHot : .clear)
            .foregroundStyle(active ? Color(hex: "#051718") : UITone.mut)
            .roundedEdge(active ? UITone.cyanHot : UITone.line, lineWidth: 1)
          Spacer()
          if w != nil { Text(active ? "EN MANO" : "LISTA").font(.mono(9, .semibold)).foregroundStyle(active ? UITone.cyanHot : UITone.mut) }
        }
        Group {
          if let w { ItemIconView(id: weapons[w], color: active ? UITone.cyanHot : Color(hex: "#6f8f9a"), size: 40 * k) }
          else { Color.clear.frame(width: 40 * k, height: 40 * k) }
        }
        .frame(maxWidth: .infinity)
        Text(w.map { weapons[$0] } ?? "Espacio vacío").font(.mono(13 * k, .bold)).foregroundStyle(UITone.ink).lineLimit(2)
        Text(w.map { weaponFiles[$0].skill } ?? "Recoge un arma en un cofre o en la clínica.")
          .font(.mono(9.5 * k)).foregroundStyle(UITone.mut).lineLimit(3)
      }
      .padding(10)
      .frame(width: 152 * k, height: 190 * k, alignment: .top)
      .background(active ? Color(hex: "#12404b") : Color(hex: "#0b1c25"))
      .clipShape(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(active ? UITone.cyanHot : Color(hex: "#2f4651"), style: StrokeStyle(lineWidth: 1, dash: w == nil ? [4, 3] : [])))
      .scaleEffect(active ? 1.06 : 0.96)
      .offset(y: active ? -8 : 0)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(w.map { "\(slot + 1): \(weapons[$0])" } ?? "\(slot + 1): Espacio vacío")
  }
}

/// Same distance from the screen edge for every top-corner HUD element (stats left, map + pause right).
enum HUDInset {
  static let side: CGFloat = 22
  static let top: CGFloat = 10
}

import SwiftUI

// Touch controls (index.html #mandos + main.ts pad handlers, src/mobile.css layout):
// left move stick that appears where you touch, right aim/fire pad with a 24 pt dead zone,
// SALTO / PEM / USAR around it, the 1·2·3 weapon strip + INV at the bottom centre.

struct TouchControlsView: View {
  @Bindable var model: KernelModel
  let game: Game
  let scale: UIScale

  @State private var stickCenter: CGPoint?
  @State private var stickKnob = CGSize.zero
  @GestureState private var stickActive = false
  @State private var aimOrigin: CGPoint?
  @State private var aimKnob = CGSize.zero
  @GestureState private var aimActive = false
  @State private var stripStart: CGFloat?

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let k = scale.k
      // Lighter controls: a smaller footprint so more of the arena shows (was 22 % / 132 pt).
      let stick = min(max(88, size.width * 0.18), 116 * k)
      let restCenter = CGPoint(x: 14 + stick / 2, y: size.height - 20 - stick / 2)
      let aimCenter = CGPoint(x: size.width - 14 - stick / 2, y: size.height - 20 - stick / 2)
      let dimmed = now < model.weaponSelectorUntil

      ZStack(alignment: .topLeading) {
        // Left zone: half the screen, 86 % of the height from the bottom.
        Color.clear
          .contentShape(Rectangle())
          .frame(width: size.width / 2, height: size.height * 0.86)
          .gesture(moveGesture(stick: stick, size: size))
          .position(x: size.width / 4, y: size.height - size.height * 0.43)
          .accessibilityHidden(true)

        // Move stick
        StickView(knob: stickKnob, size: stick, fire: false, showHint: model.showStickHints)
          .position(stickCenter ?? restCenter)
          .allowsHitTesting(false)
          // Faint at rest (it appears wherever the thumb lands anyway), full while moving.
          .opacity(dimmed ? 0.28 : (stickCenter != nil ? 1 : 0.4))

        // Aim / fire pad
        StickView(knob: aimKnob, size: stick, fire: true, showHint: model.showStickHints)
          .gesture(aimGesture())
          .position(aimCenter)
          .opacity(dimmed ? 0.28 : (aimOrigin != nil ? 1 : 0.6))
          .accessibilityElement()
          .accessibilityLabel("Apuntar y disparar")

        actionButtons(aimCenter: aimCenter, stick: stick, k: k)
          .opacity(dimmed ? 0.28 : 0.88)

        weaponStrip(k: k)
          .frame(width: max(0, size.width - 2 * (stick + 26)))
          .position(x: size.width / 2, y: size.height - 8 - 26 * k)
          .opacity(0.85)
      }
    }
    .onChange(of: stickActive) { _, on in if !on { resetStick() } }
    .onChange(of: aimActive) { _, on in if !on { resetAim(cancel: true) } }
    .onChange(of: model.panel) { _, _ in resetStick(); resetAim(cancel: false) }
  }

  private var now: Double { model.now }

  // MARK: gestures

  private func moveGesture(stick: CGFloat, size: CGSize) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .local)
      .updating($stickActive) { _, s, _ in s = true }
      .onChanged { v in
        guard model.mode == .play else { return }
        if model.stickHintTime > 0 { model.hideStickHints() }
        // The local space of the zone starts at (0, 14 % of the height).
        let zoneTop = size.height * 0.14
        if stickCenter == nil {
          let half = stick / 2
          let x = min(max(v.startLocation.x, 14 + half), size.width / 2 - half)
          let y = min(max(v.startLocation.y + zoneTop, half + 8), size.height - 18 - half)
          stickCenter = CGPoint(x: x, y: y)
        }
        guard let c = stickCenter else { return }
        let dx = v.location.x - c.x, dy = v.location.y + zoneTop - c.y
        let d = hypot(dx, dy)
        let dir = d > 5 ? CGVector(dx: dx / d, dy: dy / d) : .zero
        model.movimiento = dir
        stickKnob = CGSize(width: dir.dx * min(40, d), height: dir.dy * min(40, d))
      }
      .onEnded { _ in resetStick() }
  }

  private func aimGesture() -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .global)
      .updating($aimActive) { _, s, _ in s = true }
      .onChanged { v in
        guard model.mode == .play else { return }
        if model.stickHintTime > 0 { model.hideStickHints() }
        if aimOrigin == nil { aimOrigin = v.startLocation; model.aimHeld = true }
        guard let o = aimOrigin else { return }
        let dx = v.location.x - o.x, dy = v.location.y - o.y
        let d = hypot(dx, dy)
        // Prompt 28: 24 pt dead zone — a plain hold fires at the marked enemy.
        let dir = d > 24 ? CGVector(dx: dx / d, dy: dy / d) : .zero
        model.disparo = dir
        aimKnob = CGSize(width: dir.dx * min(40, d), height: dir.dy * min(40, d))
      }
      .onEnded { _ in resetAim(cancel: false) }
  }

  private func resetStick() {
    stickCenter = nil
    stickKnob = .zero
    model.movimiento = .zero
  }

  private func resetAim(cancel: Bool) {
    if cancel && aimOrigin != nil { game.cancelChargedShot() }
    aimOrigin = nil
    aimKnob = .zero
    model.aimHeld = false
    model.disparo = .zero
  }

  // MARK: SALTO / PEM / USAR (positions from .btn-salto, .btn-pem, .btn-usar relative to .pulgar)

  @ViewBuilder private func actionButtons(aimCenter: CGPoint, stick: CGFloat, k: CGFloat) -> some View {
    let left = aimCenter.x - stick / 2, top = aimCenter.y - stick / 2
    let g = game
    let cd = min(1, max(0, g.blinkCD) / max(0.0001, g.blinkCooldown))
    let disc = UIBridge.discInFlight(g)
    let ready = usarReady(g)
    let saltoSize = 60 * k, smallSize = 48 * k

    TouchDownButton(action: { model.juego("salto") }) { pressed in
      ZStack {
        Circle().fill(.clear).neonGlass(UITone.cyanHot, strength: 0.3, in: Circle(), interactive: false)
        Circle().strokeBorder(UITone.cyanHot, lineWidth: 1.5)
        Circle().trim(from: 0, to: 1 - cd).stroke(UITone.cyanHot, lineWidth: 3).rotationEffect(.degrees(-90)).padding(-4)
        VStack(spacing: 1) {
          Image(systemName: "arrow.up.right").font(.system(size: 18 * k, weight: .semibold))
          Text("SALTO").font(.mono(9.5 * k, .semibold)).tracking(1.2)
          if disc { Text("al disco").font(.mono(8 * k)).foregroundStyle(Color(hex: "#9fe9ea")) }
        }
        .foregroundStyle(UITone.c)
      }
      .frame(width: saltoSize, height: saltoSize)
      .shadow(color: UITone.cyanHot.opacity(0.2), radius: 9)
      .scaleEffect(pressed ? 0.94 : 1)
    }
    .position(x: left - 70 * k + saltoSize / 2, y: top + 30 * k + saltoSize / 2)
    .accessibilityLabel("Salto")

    TouchDownButton(action: { if g.emp > 0 { model.juego("pem") } }) { pressed in
      ZStack(alignment: .topTrailing) {
        ZStack {
          Circle().fill(.clear).neonGlass(UITone.pinkHot, strength: 0.22, in: Circle(), interactive: false)
          Circle().strokeBorder(UITone.pinkHot.opacity(0.55), lineWidth: 1.5)
          VStack(spacing: 1) {
            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 16 * k))
            Text("PEM").font(.mono(9.5 * k, .semibold)).tracking(1.2)
          }
          .foregroundStyle(Color(hex: "#ffd2df"))
        }
        Text("\(g.emp)").font(.mono(11, .bold)).foregroundStyle(.white)
          .padding(.horizontal, 4).frame(minWidth: 20, minHeight: 20)
          .background(Capsule().fill(UITone.pinkHot)).offset(x: 4, y: -4)
      }
      .frame(width: smallSize, height: smallSize)
      .opacity(g.emp == 0 ? 0.45 : 1)
      .scaleEffect(pressed ? 0.94 : 1)
    }
    .position(x: left - 14 * k + smallSize / 2, y: top - 48 * k + smallSize / 2)
    .accessibilityLabel("PEM, \(g.emp) cargas")

    Button { model.juego("usar") } label: {
      ZStack {
        Circle().fill(.clear).neonGlass(ready ? Neon.lime : nil, strength: 0.25, in: Circle())
        Circle().strokeBorder(ready ? Neon.lime : Color(hex: "#2a3a44"), lineWidth: 1.5)
        VStack(spacing: 1) {
          Image(systemName: "shippingbox").font(.system(size: 16 * k))
          Text("USAR").font(.mono(9.5 * k, .semibold)).tracking(1.2)
        }
        .foregroundStyle(ready ? Neon.lime : Color(hex: "#7f98a4"))
      }
      .frame(width: smallSize, height: smallSize)
      .shadow(color: ready ? Neon.lime.opacity(0.27) : .clear, radius: 8)
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .position(x: left + max(52 * k, stick - 68 * k) + smallSize / 2, y: top - 54 * k + smallSize / 2)
    .accessibilityLabel("Usar")
  }

  private func usarReady(_ g: Game) -> Bool {
    let near = hypot(g.p.x - W / 2, g.p.y - H / 2) < CHEST_TUNING.interactRadius
    return g.nearbyChest != nil || g.nearNullwallTerminal || g.nearRipperdoc ||
      (g.room.type == .boss && g.room.clear && near)
  }

  // MARK: weapon strip (Prompt 24: 1 Arma · 2 PEM · 3 Power-up, plus INV)

  private func weaponStrip(k: CGFloat) -> some View {
    let g = game
    let slotW = (scale.isCompact ? 42 : 52) * k, slotH = (scale.isCompact ? 42 : 48) * k
    let mark = UIBridge.markLabel(g)
    // One glass container for the whole strip: rendered together (cheaper) without merging shapes.
    return GlassEffectContainer(spacing: 2) { HStack(alignment: .bottom, spacing: 8) {
      HStack(spacing: 6) {
        // 1 · weapon: tap = next weapon, swipe = cycle
        ZStack(alignment: .topLeading) {
          VStack(spacing: 2) {
            ItemIconView(id: weapons[g.weapon], color: UITone.cyanHot, size: 26 * k)
            MkPips(level: mark.level, icon: mark.modIcon)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          SlotKey("1", on: true)
        }
        .frame(width: slotW, height: slotH)
        .neonGlass(UITone.cyanHot, strength: 0.28, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(UITone.cyanHot, lineWidth: 1))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
          if abs(v.translation.width) > 24 { model.cycleWeapon(v.translation.width > 0 ? 1 : -1) }
          else {
            let next = ((g.inventory.firstIndex(of: g.weapon) ?? 0) + 1) % max(1, g.inventory.count)
            model.selectSlot(next)
          }
        })
        .accessibilityElement()
        .accessibilityLabel("1: \(weapons[g.weapon]), Mk \(mark.level). Toca para cambiar de arma")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.cycleWeapon(1) }

        // 2 · PEM
        TouchDownButton(action: { model.juego("pem") }) { _ in
          ZStack(alignment: .topLeading) {
            VStack(spacing: 2) {
              Text("PEM").font(.mono(11 * k, .bold))
              Text("×\(g.emp)").font(.mono(10 * k))
            }
            .foregroundStyle(g.emp > 0 ? Color(hex: "#ffd2df") : UITone.mut)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            SlotKey("2", on: false)
          }
          .frame(width: slotW, height: slotH)
          .neonGlass(g.emp > 0 ? UITone.pinkHot : nil, strength: 0.18, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous), interactive: false)
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(g.emp > 0 ? UITone.pinkHot.opacity(0.6) : Color(hex: "#2f4651"), style: StrokeStyle(lineWidth: 1, dash: g.emp > 0 ? [] : [3, 3])))
        }
        .accessibilityLabel("2: PEM, \(g.emp) cargas")

        // 3 · power-up
        TouchDownButton(action: { model.juego("powerup") }) { _ in
          let color = g.powerup.map { UIBridge.powerupColor($0) } ?? UITone.mut
          ZStack(alignment: .topLeading) {
            Text(g.powerup.map { UIBridge.powerupShort($0) } ?? "Vacío")
              .font(.mono(10 * k, .bold)).foregroundStyle(color)
              .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 3)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
            SlotKey("3", on: false)
          }
          .frame(width: slotW, height: slotH)
          .neonGlass(g.powerup != nil ? color : nil, strength: 0.18, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous), interactive: false)
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(g.powerup != nil ? color.opacity(0.7) : Color(hex: "#2f4651"), style: StrokeStyle(lineWidth: 1, dash: g.powerup != nil ? [] : [3, 3])))
        }
        .accessibilityLabel(g.powerup.map { "3: \(UIBridge.powerupName($0)), \(UIBridge.powerupDesc($0))" } ?? "3: Sin power-up")
      }
      .shadow(color: .black.opacity(0.35), radius: 6, y: 3)

      Button { model.juego("arma") } label: {
        VStack(spacing: 1) {
          Image(systemName: "archivebox").font(.system(size: 18 * k))
          Text("INV").font(.mono(9 * k, .semibold)).tracking(1.2)
        }
        .foregroundStyle(UITone.c)
        .frame(width: (scale.isCompact ? 42 : 48) * k, height: slotH)
        .neonGlass(UITone.c, strength: 0.12, in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(Color(hex: "#37636d"), lineWidth: 1))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Inventario")
    } }
  }
}

private struct SlotKey: View {
  let key: String
  let on: Bool
  init(_ key: String, on: Bool) { self.key = key; self.on = on }
  var body: some View {
    Text(key).font(.mono(8.5, .bold))
      .frame(minWidth: 13, minHeight: 13)
      .foregroundStyle(on ? Color(hex: "#051718") : UITone.mut)
      .background(on ? UITone.cyanHot : .clear)
      .roundedEdge(on ? UITone.cyanHot : Color(hex: "#41505e"), lineWidth: 1)
      .padding(4)
  }
}

/// weaponUpgradePips: three markers lit up to the Mk level, plus the mod icon.
struct MkPips: View {
  let level: Int
  var icon: String?
  var body: some View {
    HStack(spacing: 2) {
      ForEach(0..<3, id: \.self) { i in
        Rectangle().fill(i < level ? UITone.cyanHot : Color(hex: "#2f4651")).frame(width: 5, height: 3)
      }
      if let icon { Text(icon).font(.mono(8, .bold)).foregroundStyle(UITone.cyanHot) }
    }
    .accessibilityLabel("Mk \(["I", "II", "III"][max(0, min(2, level - 1))])")
  }
}

/// `.palanca`: dashed ring + knob. Cyan for movement, pink for aim/fire.
struct StickView: View {
  let knob: CGSize
  let size: CGFloat
  let fire: Bool
  var showHint = false
  var body: some View {
    let edge = fire ? Color(hex: "#ff347b").opacity(0.4) : Color(hex: "#38727a").opacity(0.53)
    ZStack {
      Circle().fill(RadialGradient(colors: [fire ? Color(hex: "#3b1530").opacity(0.6) : Color(hex: "#15343b").opacity(0.6), Color(hex: "#0a101b").opacity(0.53)],
                                   center: .center, startRadius: 0, endRadius: size / 2 * 0.7))
      Circle().strokeBorder(edge, lineWidth: 1.5)
      Circle().strokeBorder(edge.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).padding(14)
      Circle()
        .fill(RadialGradient(colors: fire ? [Color(hex: "#ff6f9e"), Color(hex: "#8e1d48")] : [Color(hex: "#4a8c93"), Color(hex: "#1d4a52")],
                             center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 30))
        .overlay(Circle().strokeBorder(fire ? Color(hex: "#ff9dbd") : Color(hex: "#6ae5df"), lineWidth: 1.5))
        .frame(width: 54, height: 54)
        .shadow(color: fire ? Color(hex: "#ff347b").opacity(0.45) : UITone.cyanHot.opacity(0.27), radius: 8)
        .offset(knob)
      if showHint {
        Text(fire ? "DISPARAR" : "MOVER").font(.mono(9.5)).tracking(1.6)
          .foregroundStyle(fire ? Color(hex: "#ffb3cb") : Color(hex: "#9fc4ca"))
          .shadow(color: .black, radius: 2)
          .offset(y: size / 2 + 12)
      }
    }
    .frame(width: size, height: size)
    .contentShape(Circle())
  }
}

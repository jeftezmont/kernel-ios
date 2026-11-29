import SwiftUI

// Port of src/render/roomTraps.ts (draw side of the room traps + the glitch-room darkness).

private enum TrapTone { case idle, warning, active }

private func tone(_ phase: LaserPhase) -> TrapTone {
  phase == .active ? .active : phase == .warning ? .warning : .idle
}

func drawRoomTrap(_ base: GraphicsContext, _ trap: RoomTrap, _ colorHex: Color, _ touch: Bool) {
  let traps = TRAP_TUNING
  let display = traps.display
  let age = trap.age
  let color = colorHex
  let flicker = sin(age * display.warningFrequency * TAU) > 0
  func intensity(_ t: TrapTone) -> Double {
    t == .active ? 1 : t == .warning ? (flicker ? display.warningAlpha : display.flashAlpha) : display.dimAlpha
  }
  let dashPattern = display.outlineDash.map { CGFloat($0) }
  func lw(_ t: TrapTone) -> Double { t == .active ? display.coreStroke : display.stroke }
  func box(_ area: Box, _ t: TrapTone, filled: Bool = true, dash: [CGFloat] = []) {
    var c = base
    let r = rectPath(area.x, area.y, area.w, area.h)
    if filled {
      c.opacity = intensity(t) * display.fillAlpha
      c.fill(r, with: .color(color))
    }
    c.opacity = intensity(t)
    c.stroke(r, with: .color(color), style: StrokeStyle(lineWidth: lw(t), dash: dash))
  }
  func field(_ center: Point, _ radius: Double, _ t: TrapTone) {
    var c = base
    let circle = circlePath(center.x, center.y, radius)
    c.opacity = intensity(t) * display.fillAlpha
    c.fill(circle, with: .color(color))
    c.opacity = intensity(t)
    c.stroke(circle, with: .color(color), style: StrokeStyle(lineWidth: lw(t), dash: t == .active ? [] : dashPattern))
    c.stroke(circlePath(center.x, center.y, display.markerRadius), with: .color(color), lineWidth: lw(t))
  }
  func line(_ t: TrapTone, _ x: Double, _ y: Double, _ ex: Double, _ ey: Double, _ col: Color) {
    var c = base
    c.opacity = intensity(t)
    c.stroke(linePath(x, y, ex, ey), with: .color(col), lineWidth: lw(t))
  }

  switch trap.kind {
  case .laser:
    let t = tone(laserPhase(age))
    for gate in trap.gates {
      let a = gate.area
      box(a, t, filled: t != .idle, dash: t == .warning ? dashPattern : [])
      if t != .active { continue }
      if a.w > a.h { line(t, a.x, a.y + a.h / 2, a.x + a.w, a.y + a.h / 2, css("#e7ffff")) }
      else { line(t, a.x + a.w / 2, a.y, a.x + a.w / 2, a.y + a.h, css("#e7ffff")) }
    }
  case .stream:
    let t: TrapTone = age < traps.warning ? .warning : .active
    let arrowSize = display.arrowSize, arrowSpacing = display.arrowSpacing
    for lane in trap.lanes {
      let area = lane.area
      box(area, t)
      var c = base
      c.clip(to: rectPath(area.x, area.y, area.w, area.h))
      if lane.axis == .y {
        c.translateBy(x: area.x + area.w / 2, y: area.y)
        c.rotate(by: .radians(.pi / 2))
      } else { c.translateBy(x: area.x, y: area.y + area.h / 2) }
      let direction = lane.direction
      let length = lane.axis == .x ? area.w : area.h
      let drift = (max(0, age - traps.warning) * traps.stream.speed * direction).truncatingRemainder(dividingBy: arrowSpacing)
      var p = Path()
      var x = drift - arrowSpacing
      while x <= length + arrowSpacing {
        p.move(to: CGPoint(x: x - arrowSize * direction, y: -arrowSize))
        p.addLine(to: CGPoint(x: x, y: 0))
        p.addLine(to: CGPoint(x: x - arrowSize * direction, y: arrowSize))
        x += arrowSpacing
      }
      c.opacity = intensity(t)
      c.stroke(p, with: .color(color), lineWidth: lw(t))
    }
  case .vent:
    let pulsing = trap.lastPulse.map { age < $0 + display.aftermath } ?? false
    let t: TrapTone = pulsing ? .active : trap.nextPulse - age <= traps.warning ? .warning : .idle
    for center in trap.points { field(center, traps.vent.radius, t) }
  case .mines:
    for mine in trap.mines {
      if let spent = mine.spentAt, age >= spent + display.aftermath { continue }
      let t: TrapTone = mine.spentAt != nil ? .active : mine.detonateAt != nil ? .warning : .idle
      field(mine.center, age < traps.mines.armDelay ? display.markerRadius : traps.mines.radius, t)
    }
  case .glitch:
    for tile in trap.tiles {
      let flashing = tile.spentAt.map { age < $0 + display.aftermath } ?? false
      let t: TrapTone = flashing ? .active : tile.hitAt != nil ? .warning : .idle
      let a = tile.area
      box(a, t)
      line(t, a.x, a.y, a.x + a.w, a.y + a.h, color)
      line(t, a.x + a.w, a.y, a.x, a.y + a.h, color)
    }
  }
}

func isGlitchTrap(_ trap: RoomTrap?) -> Bool { trap?.kind == .glitch }

func drawRoomDarkness(_ c: GraphicsContext, _ player: Point) {
  let traps = TRAP_TUNING
  let r = traps.glitch.lightRadius
  let gradient = Gradient(stops: [
    .init(color: css("#080e1600"), location: traps.display.glowStart),
    .init(color: css("#080e16"), location: 1),
  ])
  c.fill(rectPath(-W, -H, W * 3, H * 3),
         with: .radialGradient(gradient, center: player.cg, startRadius: 0, endRadius: r))
}

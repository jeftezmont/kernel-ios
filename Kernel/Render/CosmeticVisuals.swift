import SwiftUI

// Port of src/render/cosmetic-visuals.ts — the pilot (hull + jacket + helmet + module + trail)
// drawn in the player's local frame (nose along +x), used in game and in the vestidor preview.

private let hull = "M20 0L-12 -12L-6 0L-12 12Z"
private let cyanHex = "#00f0ff", pinkHex = "#ff347b"

/// Canvas-state bundle for the pilot pieces (fill/stroke colour, line width).
private struct Ink {
  var c: GraphicsContext
  var fill: Color
  var stroke: Color
  var lineWidth: Double = 2.2

  func trace(_ d: String, fill doFill: Bool = false) {
    let p = svgPath(d)
    if doFill { c.fill(p, with: .color(fill)) }
    c.stroke(p, with: .color(stroke), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
  }
  func circle(_ x: Double, _ y: Double, _ r: Double, fill doFill: Bool = false) {
    let p = circlePath(x, y, r)
    if doFill { c.fill(p, with: .color(fill)) } else { c.stroke(p, with: .color(stroke), lineWidth: lineWidth) }
  }
  func hexagon(_ x: Double, _ radius: Double) {
    var p = Path()
    for i in 0..<6 {
      let a = (Double(i) - 0.5) * TAU / 6
      p.lineToOrMove(x + cos(a) * radius, sin(a) * radius)
    }
    p.closeSubpath()
    c.stroke(p, with: .color(stroke), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
  }
}

private func drawTrail(_ base: GraphicsContext, _ jacket: String, _ color: Color, _ heat: Double, _ time: Double, _ moving: Bool, _ angle: Double) {
  let alpha = base.opacity
  var c = base
  c.rotate(by: .radians(angle))
  var ink = Ink(c: c, fill: color, stroke: color, lineWidth: 1.3)
  if jacket == "gabardina-datos" {
    let bits = [1, 0, 1, 1, 0, 1, 0, 0, 1, 1, 0, 1]
    let progress = (time * 13).truncatingRemainder(dividingBy: Double(bits.count))
    for i in 0..<bits.count {
      let x = -18 - (Double(i) + progress.truncatingRemainder(dividingBy: 1)) * 6.2
      let height = bits[(i + Int(floor(progress))) % bits.count] == 1 ? 5.5 : 2.4
      var b = c
      b.opacity = alpha * (0.7 - Double(i) * 0.05)
      b.fillRect(x, -height / 2, 2.2, height, color)
    }
  } else if jacket == "capa-termica" {
    let hue = 184 - max(0, min(heat, 100)) * 1.5
    let grad = Gradient(colors: [hsl(hue, 100, 55, 0), hsl(hue, 100, 55, 0.65)])
    let shading = GraphicsContext.Shading.linearGradient(grad, startPoint: CGPoint(x: -65, y: 0), endPoint: CGPoint(x: -17, y: 0))
    let p1 = svgPath("M-16 0C-28 -7 -40 -4 -54 0C-40 4 -28 7 -16 0Z")
    c.fill(p1, with: shading); c.stroke(p1, with: shading, lineWidth: 1.3)
    var c2 = c
    c2.opacity = alpha * 0.55
    let p2 = svgPath("M-22 0C-34 -4 -46 -2 -62 0C-46 2 -34 4 -22 0Z")
    c2.fill(p2, with: shading); c2.stroke(p2, with: shading, lineWidth: 1.3)
  } else if jacket == "firewall" {
    for i in 0..<4 {
      ink.c.opacity = alpha * (0.7 - Double(i) * 0.19)
      ink.hexagon(-22 - Double(i) * 11, 5 - Double(i) * 0.8)
    }
  } else {
    ink.c.opacity = alpha * (moving ? 0.55 : 0.16)
    ink.trace("M-16 0L-22 -5L-19.5 0L-22 5Z", fill: true)
    if moving {
      ink.c.opacity = alpha * 0.28
      ink.trace("M-24 0L-32 -4L-29 0L-32 4Z", fill: true)
      ink.c.opacity = alpha * 0.12
      ink.trace("M-34 0L-44 -3L-40.5 0L-44 3Z", fill: true)
    }
  }
}

private func drawModule(_ base: Ink, _ id: String, _ color: Color) {
  var ink = base
  if id == "antena" {
    ink.lineWidth = 1.8
    ink.trace("M-10 0L-24 -9L-28 -14")
    ink.fill = color
    ink.circle(-28, -14, 2.1, fill: true)
  } else if id == "aletas" {
    ink.trace("M-5 -5L-18 -15L-24 -9L-11 -1.5ZM-5 5L-18 15L-24 9L-11 1.5Z", fill: true)
    ink.lineWidth = 1.3
    ink.trace("M-14 -9L-20 -7M-14 9L-20 7")
  } else if id == "tanque-coolant" {
    ink.trace("M-19 -6H-13Q-10 -6 -10 -3V3Q-10 6 -13 6H-19Q-22 6 -22 3V-3Q-22 -6 -19 -6Z", fill: true)
    ink.trace("M-16 -6V-10")
    ink.fill = color
    ink.circle(-16, -11.5, 1.8, fill: true)
  } else if id == "ala-nullwall" {
    ink.stroke = css(pinkHex)
    ink.trace("M-7 -7L-26 -16L-14 -1L-26 14L-7 7")
    ink.stroke = css(cyanHex)
    ink.trace("M-9 -5L-24 -14L-13 0L-24 14L-9 5")
    ink.stroke = color
    ink.trace("M-8 -6L-25 -15L-13.5 0L-25 15L-8 6Z", fill: true)
  }
}

private func drawJacket(_ base: Ink, _ id: String) {
  var ink = base
  let shape: [String] = id == "gabardina-datos"
    ? ["M18 0L-7 -13.5L-20 -17.5L-13 -4.2L-7 0L-13 4.2L-20 17.5L-7 13.5Z", "M5 -5.5L12 -3.2M5 5.5L12 3.2"]
    : id == "capa-termica"
      ? ["M18.5 0L-5 -13.5C-16 -20 -26 -11 -16 -2.2L-8 0L-16 2.2C-26 11 -16 20 -5 13.5Z", "M-2 -6C-10 -8 -14 -3 -10 0C-14 3 -10 8 -2 6"]
      : id == "firewall"
        ? ["M19 0L-6 -13L-15 -7.5L-9 0L-15 7.5L-6 13Z", "M-1 -6L5 -6L8 0L5 6L-1 6L-4 0Z"]
        : [hull]
  ink.trace(shape[0], fill: true)
  if shape.count > 1 {
    ink.lineWidth = 1.3
    ink.trace(shape[1])
  }
}

private func drawHelmet(_ base: Ink, _ id: String, _ color: Color) {
  var ink = base
  ink.lineWidth = 1.7
  if id == "halo-tactico" {
    ink.circle(11, 0, 8.5)
    ink.trace("M11 -12.2V-9.4M11 12.2V9.4M21.2 0H18.4M2.2 0H5M7 -3.2H16M7 3.2H16")
    ink.fill = .white
    ink.circle(12, 0, 1.7, fill: true)
  } else if id == "craneo-glitch" {
    ink.stroke = css(pinkHex)
    ink.trace("M6 -8L17 -9L23 0L17 9L6 8L4 0Z")
    ink.stroke = css(cyanHex)
    ink.trace("M4 -7L15 -7.6L21 0L15 7.6L4 7L3 0Z")
    ink.stroke = color
    ink.trace("M5 -7.4L16 -8L22 0L16 8L5 7.4L3.2 0Z", fill: true)
    ink.stroke = .white
    ink.lineWidth = 1.3
    ink.trace("M7 -2L19 3")
    ink.fill = color
    ink.circle(11, -3.4, 1.5, fill: true)
    ink.circle(11, 3.4, 1.5, fill: true)
  } else if id == "corona-root" {
    ink.trace("M7.5 0L9.5 -5.5L13.5 -3.2L15.2 -10.5L18 0L15.2 10.5L13.5 3.2L9.5 5.5Z", fill: true)
    ink.trace("M18 0L24 0M15.2 -10.5L17.2 -14.2M15.2 10.5L17.2 14.2")
    ink.fill = color
    ink.stroke = .white
    ink.lineWidth = 0.9
    ink.trace("M13.2 -2.3L17.2 0L13.2 2.3L9.4 0Z", fill: true)
  } else {
    ink.trace("M7 -4.2L18.5 -2.6L18.5 2.6L7 4.2Z", fill: true)
    ink.stroke = .white
    ink.lineWidth = 1.5
    ink.trace("M9 0H16.5")
  }
}

struct PilotOptions {
  var heat: Double = 0
  var time: Double = 0
  var moving: Bool = false
  var blink: Bool = false
  var trailAngle: Double = 0
  var overclock: Bool = false
  var tactile: Bool = false
  var trail: Bool = true
  init(heat: Double = 0, time: Double = 0, moving: Bool = false, blink: Bool = false, trailAngle: Double = 0,
       overclock: Bool = false, tactile: Bool = false, trail: Bool = true) {
    self.heat = heat; self.time = time; self.moving = moving; self.blink = blink; self.trailAngle = trailAngle
    self.overclock = overclock; self.tactile = tactile; self.trail = trail
  }
}

/// The pilot in its local frame (origin = ship centre, nose along +x). Translate/scale `c` first.
func drawPilot(_ c: GraphicsContext, loadout: CosmeticLoadout, options: PilotOptions) {
  let color = css(COSMETIC_BY_ID[loadout.color]?.hex ?? cyanHex)
  if options.trail && (options.moving || options.blink || loadout.chamarra == "basica") {
    drawTrail(c, loadout.chamarra, color, options.heat, options.time, options.moving, options.trailAngle)
  }
  // Glow: shadowBlur 13/18 off touch only (the in-game call passes tactile on iOS).
  let body = options.tactile ? c : c.glowing(color, options.overclock ? 18 : 13)
  let ink = Ink(c: body, fill: css(options.overclock ? "#1a1020" : "#0a1520"), stroke: color, lineWidth: 2.2)
  if options.blink && loadout.chamarra == "firewall" { ink.hexagon(33, 8) }
  drawModule(ink, loadout.modulo, color)
  drawJacket(ink, loadout.chamarra)
  drawHelmet(ink, loadout.casco, color)
}

func drawGamePilot(_ c: GraphicsContext, _ game: Game, _ overclock: Bool) {
  let state = RenderState.shared
  let current = Point(game.p.x, game.p.y)
  let prior = state.pilotPrevious ?? current
  let dx = current.x - prior.x, dy = current.y - prior.y
  state.pilotPrevious = current
  let blink = game.fx.contains { $0.type == "blink" }
  let moving = hypot(dx, dy) > 0.1
  drawPilot(c, loadout: cosmeticLoadout(game.save), options: PilotOptions(
    heat: game.heat, time: game.time, moving: moving, blink: blink,
    trailAngle: moving && !blink ? atan2(dy, dx) - game.aim : 0, overclock: overclock, tactile: true))
}

/// Animated ink of the legendary weapon skins (nil for other skins).
func weaponSkinInk(_ skin: String?, _ time: Double, _ shift: Double = 0) -> Color? {
  switch skin {
  case "filo-espectro": return hsl((180 + time * 150 + shift).truncatingRemainder(dividingBy: 360), 100, 68)
  case "carga-iris": return hsl((time * 85 + shift).truncatingRemainder(dividingBy: 360), 100, 65)
  case "riel-aurora": return hsl((160 + sin(time * 2 + shift) * 45).truncatingRemainder(dividingBy: 360), 100, 68)
  default: return nil
  }
}

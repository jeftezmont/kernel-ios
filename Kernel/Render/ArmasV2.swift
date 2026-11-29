import SwiftUI

// Port of src/render/armas-v2.ts — KERNEL Weapon VFX v2 (visual design: Bez, 2026-11-20).
// Simulation owns events, collisions and timings; this module only draws.
// Performance: on touch the web game sets shadowScale = 0 (no bitmap blur); the layered neon
// strokes (halo + body + hot core) with additive blending carry the glow, same as here.

private let CYAN = "#00f0ff"
private let PINK = "#ff347b"
private let GOLD = "#ffb800"
private let PELLET = "#ffba45"
private let ORANGE = "#ff7a2a"
private let HOT = "#fff4c8"

enum VfxQuality {
  static var shadowScale: Double = 1
  // Prompt 21: on touch, enemy bullets are bigger and outlined so they read on a phone.
  static var foeShotScale: Double = 1
  static var tactile: Bool { shadowScale == 0 }
}

func setVfxQuality(_ tactile: Bool) {
  VfxQuality.shadowScale = tactile ? VFX_TUNING.mobileShadowScale : 1
  VfxQuality.foeShotScale = tactile ? 1.4 : 1
}

enum ShotLayer { case player, foe }

func isOverclock(_ g: Game) -> Bool { g.hot }

func mobileCount(_ n: Double, _ tactile: Bool = false) -> Int {
  max(1, Int((tactile ? n * VFX_TUNING.mobileCountScale : n).rounded()))
}

/// Layered neon stroke: soft halo + color body + hot core, additive.
func neonPath(_ base: GraphicsContext, _ color: Color, _ width: Double, _ path: Path, core: Bool = true) {
  var c = base
  c.blendMode = .plusLighter
  let opacity = c.opacity
  let style = { (w: Double) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
  c.opacity = opacity * 0.4
  c.stroke(path, with: .color(color), style: style(width * 2.4))
  c.opacity = opacity
  c.stroke(path, with: .color(color), style: style(width))
  if core {
    c.opacity = opacity * 0.85
    c.stroke(path, with: .color(.white), style: style(max(0.8, width * 0.35)))
  }
}

func hazWidthOf(_ overclock: Bool) -> Double { overclock ? KATANA_TUNING.waveWidthScaleOverclock : 1 }

/// Player ship + weapon silhouette in hand.
func drawPlayerAndWeapon(_ base: GraphicsContext, _ g: Game) {
  let oc = isOverclock(g)
  var c = base
  c.translateBy(x: g.p.x, y: g.p.y)
  c.rotate(by: .radians(g.aim))
  c.opacity = g.inv > 0 ? 0.55 + abs(sin(g.time * 30)) * 0.45 : 1
  drawGamePilot(c, g, oc)
  drawWeaponInHand(c, g.weapon, g.time, oc, equippedCosmetic(g.save, .skin))
  c.stroke(circlePath(0, 0, 3), with: .color(.white), lineWidth: 2)
}

func drawWeaponInHand(_ base: GraphicsContext, _ weapon: Int, _ time: Double, _ overclock: Bool = false, _ equippedSkin: String? = nil) {
  let skin = weapon >= 0 && weapon < WEAPON_SKINS.count && equippedSkin == WEAPON_SKINS[weapon] ? equippedSkin : nil
  let skinColor = weaponSkinInk(skin, time)
  var c = base
  if weapon == 0 {
    // Plasma disc emitter at the nose
    c.translateBy(x: 22, y: 0)
    if skin == "disco-prisma" {
      c.scaleBy(x: 0.58, y: 0.58)
      drawDiscoPrisma(c, Point(0, 0), nil, time, PrismaOptions(tactile: VfxQuality.shadowScale == 0))
      return
    }
    neonPath(c, css(CYAN), 1.6, circlePath(0, 0, 7))
    c.rotate(by: .radians(time * 13))
    var p = Path()
    for i in 0..<3 {
      let a = Double(i) * TAU / 3
      p.move(to: CGPoint(x: cos(a) * 3, y: sin(a) * 3))
      p.addLine(to: CGPoint(x: cos(a) * 7.5, y: sin(a) * 7.5))
    }
    neonPath(c, css(CYAN), 1.3, p, core: false)
  } else if weapon == 1 {
    // Thermal katana blade
    let col = skinColor ?? css(overclock ? PINK : GOLD)
    var blade = Path()
    blade.move(to: CGPoint(x: 14, y: -2)); blade.addLine(to: CGPoint(x: 46, y: -1)); blade.addLine(to: CGPoint(x: 50, y: 0))
    blade.addLine(to: CGPoint(x: 46, y: 1)); blade.addLine(to: CGPoint(x: 14, y: 2))
    neonPath(c, col, 2.2, blade)
    c.strokeLine(16, 0, 44, 0, css(ORANGE), 1)
    // guard
    c.strokeLine(14, -5, 14, 5, col, 2)
  } else if weapon == 2 {
    // Glitch shotgun — short double barrel
    let col = skinColor ?? css(PELLET)
    var p = Path()
    p.move(to: CGPoint(x: 12, y: -5)); p.addLine(to: CGPoint(x: 30, y: -5))
    p.move(to: CGPoint(x: 12, y: 5)); p.addLine(to: CGPoint(x: 30, y: 5))
    p.move(to: CGPoint(x: 12, y: -8)); p.addLine(to: CGPoint(x: 12, y: 8))
    neonPath(c, col, 1.8, p, core: false)
    if overclock {
      var o = c
      o.opacity = 0.7
      o.strokeLine(12, -5, 30, -5, css(PINK), 1)
    }
  } else {
    // Ricochet rail — long twin rails
    var p = Path()
    p.move(to: CGPoint(x: 14, y: -3)); p.addLine(to: CGPoint(x: 44, y: -3))
    p.move(to: CGPoint(x: 14, y: 3)); p.addLine(to: CGPoint(x: 44, y: 3))
    p.move(to: CGPoint(x: 14, y: -5)); p.addLine(to: CGPoint(x: 14, y: 5))
    neonPath(c, skinColor ?? css(CYAN), 1.6, p, core: false)
    c.fillRect(42, -1.5, 4, 3, .white)
  }
}

func drawShotsV2(_ c: GraphicsContext, _ g: Game, _ layer: ShotLayer?) {
  let oc = isOverclock(g)
  let skin = equippedCosmetic(g.save, .skin)
  for s in g.shots {
    if s.foe {
      if layer != .player { drawFoeShot(c, s) }
      continue
    }
    if layer == .foe { continue }
    if s.type == "disc" && skin == "disco-prisma" {
      drawDiscoPrisma(c, Point(s.x, s.y), s.trail, g.time,
                      PrismaOptions(intense: s.weaponMod == .prisma, tactile: g.tactile, colorIndex: s.prisma))
    } else if s.type == "disc" { drawDisc(c, s, g.time, oc) }
    else if s.type == "pellet" {
      drawPellet(c, s, g.time, oc, skin == "carga-iris" ? weaponSkinInk(skin, g.time, atan2(s.vy, s.vx) * 340) : nil)
    } else if s.type == "haz" {
      drawKatanaHaz(c, s, g.tactile, skin == "filo-espectro" ? weaponSkinInk(skin, g.time) : nil)
    } else if s.type == "rail" || s.type == "beam" {
      drawRailBolt(c, s, oc, skin == "riel-aurora" ? weaponSkinInk(skin, g.time) : nil)
    } else { drawDefaultBolt(c, s, oc) }
  }
}

private func ribbon(_ base: GraphicsContext, _ pts: [Point], _ x: Double, _ y: Double, _ color: Color, _ width: Double) {
  if pts.isEmpty { return }
  var c = base
  c.blendMode = .plusLighter
  // The additive layers keep the ribbon bright without a shadow pass per segment.
  let n = pts.count
  for i in 0..<n {
    let a = Double(i + 1) / Double(n)
    let nx = i + 1 < n ? pts[i + 1].x : x, ny = i + 1 < n ? pts[i + 1].y : y
    c.opacity = a * 0.85
    c.stroke(linePath(pts[i].x, pts[i].y, nx, ny), with: .color(color), style: StrokeStyle(lineWidth: width * a, lineCap: .round))
  }
}

private func drawDisc(_ base: GraphicsContext, _ s: Shot, _ time: Double, _ oc: Bool) {
  let color = s.prisma == nil ? css(CYAN) : css(WEAPON_UPGRADES.prisma.colors[s.prisma!])
  ribbon(base, s.trail, s.x, s.y, color, oc ? 8 : 5.5)
  var c = base
  c.blendMode = .plusLighter
  c.translateBy(x: s.x, y: s.y)
  c.stroke(circlePath(0, 0, 12), with: .color(color), lineWidth: 3.2)
  var r = c
  r.rotate(by: .radians(time * 13))
  var spokes = Path()
  for i in 0..<3 {
    let a = Double(i) * TAU / 3
    spokes.move(to: CGPoint(x: cos(a) * 4, y: sin(a) * 4))
    spokes.addLine(to: CGPoint(x: cos(a) * 11, y: sin(a) * 11))
  }
  r.stroke(spokes, with: .color(color), lineWidth: 2)
  r.stroke(circlePath(0, 0, 5), with: .color(.white), lineWidth: 1.2)
  if oc {
    r.opacity = 0.55
    r.stroke(circlePath(VFX_TUNING.rgbSplit, -1, 12), with: .color(css(PINK)), lineWidth: 1.2)
    r.stroke(circlePath(-VFX_TUNING.rgbSplit, 1, 12), with: .color(css(CYAN)), lineWidth: 1.2)
  }
}

private func drawPellet(_ base: GraphicsContext, _ s: Shot, _ time: Double, _ oc: Bool, _ colorIn: Color? = nil) {
  let color = colorIn ?? css(PELLET)
  let ang = atan2(s.vy, s.vx)
  let len = 11.0
  let frame = floor(time * 60)
  let seed = sin(floor(s.vy) + frame * 127.1)
  let glitch = Int(frame + floor(abs(s.vy))) % Int(VFX_TUNING.pelletGlitchFrames) == 0
  let sign: Double = seed > 0 ? 1 : seed < 0 ? -1 : 0
  let jx = glitch ? VFX_TUNING.rgbSplit * sign : 0
  let jy = glitch ? VFX_TUNING.rgbSplit * seed : 0
  let x = s.x + jx, y = s.y + jy
  let tx = x - cos(ang) * len, ty = y - sin(ang) * len
  if oc || glitch {
    var c = base
    c.blendMode = .plusLighter
    c.opacity = 0.7
    c.strokeLine(tx + VFX_TUNING.rgbSplit, ty, x + VFX_TUNING.rgbSplit, y, css(PINK), 2)
    c.strokeLine(tx - VFX_TUNING.rgbSplit, ty, x - VFX_TUNING.rgbSplit, y, css(CYAN), 2)
  }
  ribbon(base, s.trail, x, y, color, 3.2)
  neonPath(base, color, 2.2, linePath(tx, ty, x, y))
}

private func drawRailBolt(_ c: GraphicsContext, _ s: Shot, _ oc: Bool, _ colorIn: Color? = nil) {
  let color = colorIn ?? css(CYAN)
  // Fast bolt is also drawn as a short core streak; lingering beam is fx type "beam".
  let ang = atan2(s.vy, s.vx)
  let len = 28.0
  let x = s.x - cos(ang) * len, y = s.y - sin(ang) * len
  if oc { drawSplit(c, x, y, s.x, s.y) }
  ribbon(c, s.trail, s.x, s.y, color, oc ? 3.4 : 2.6)
  neonPath(c, color, oc ? 3.4 : 2.6, linePath(x, y, s.x, s.y))
}

private func drawDefaultBolt(_ c: GraphicsContext, _ s: Shot, _ oc: Bool) {
  let col = css(CYAN)
  if !s.trail.isEmpty { ribbon(c, s.trail, s.x, s.y, col, oc ? 4 : 3) }
  if oc { drawSplit(c, s.x - s.vx * 0.02, s.y - s.vy * 0.02, s.x, s.y) }
  neonPath(c, col, 2.2, circlePath(s.x, s.y, 3))
}

private func drawSplit(_ base: GraphicsContext, _ x: Double, _ y: Double, _ x2: Double, _ y2: Double) {
  let offset = VFX_TUNING.rgbSplit
  var c = base
  c.blendMode = .plusLighter
  c.opacity = 0.55
  c.strokeLine(x + offset, y, x2 + offset, y2, css(PINK), 1.5)
  c.strokeLine(x - offset, y, x2 - offset, y2, css(CYAN), 1.5)
}

private func drawFoeShot(_ c: GraphicsContext, _ s: Shot) {
  let frost = s.type == "ice-shard"
  let color = css(frost ? "#91ddff" : PINK)
  let k = VfxQuality.foeShotScale
  var p = Path()
  if frost {
    p.move(to: CGPoint(x: s.x, y: s.y - 6 * k))
    p.addLine(to: CGPoint(x: s.x + 4 * k, y: s.y))
    p.addLine(to: CGPoint(x: s.x, y: s.y + 6 * k))
    p.addLine(to: CGPoint(x: s.x - 4 * k, y: s.y))
    p.closeSubpath()
  } else { p = circlePath(s.x, s.y, 4.5 * k) }
  if k > 1 {
    // Dark rim under the neon so bullets separate from the floor grid.
    c.stroke(p, with: .color(css("#05070b")), lineWidth: 3 * k + 3)
  }
  c.stroke(p, with: .color(color), lineWidth: 3 * k)
  c.fillRect(s.x - 1.5 * k, s.y - 1.5 * k, 3 * k, 3 * k, .white)
}

func drawFxV2(_ base: GraphicsContext, _ g: Game) {
  let oc = isOverclock(g)
  let skin = equippedCosmetic(g.save, .skin)
  for f in g.fx {
    var c = base
    c.opacity = max(0, f.t / f.life)
    switch f.type {
    case "slash": drawKatanaSlash(c, f, f.overclocked ?? oc, skin == "filo-espectro" ? g.time : nil)
    case "muzzle": drawMuzzle(c, f)
    case "beam": drawRailBeam(c, f, f.overclocked ?? oc, skin == "riel-aurora" ? g.time : nil)
    case "blink": drawBlinkFlash(c, f)
    case "ember": drawEmber(c, f)
    case "pixel": drawPixel(c, f)
    case "prismaBounce":
      drawModPrismaBounce(c, f.x, f.y, Int(jsNumber(f.label)), 1 - f.t / f.life,
                          PrismaOptions(intense: skin == "disco-prisma", tactile: g.tactile))
    case "spark":
      c.blendMode = .plusLighter
      c.strokeLine(f.x, f.y, f.x - f.vx * 0.034, f.y - f.vy * 0.034, css(f.color), 2)
    case "ring", "emp":
      let age = 1 - f.t / f.life
      let mult = jsNumber(f.label) == 0 ? 1 : jsNumber(f.label)
      c.strokeCircle(f.x, f.y, 5 + age * (f.type == "emp" ? 750 : 65) * mult, css(f.color), 2)
    case "text":
      fillText(c, f.label, f.x, f.y - 18, css(f.color), size: 14)
    default: break
    }
  }
}

/// Crescent slash at the player, 120 ms, bright edge + fading afterimage tail.
func drawKatanaSlash(_ base: GraphicsContext, _ f: Fx, _ overclock: Bool = false, _ skinTime: Double? = nil) {
  let a = jsParseFloat(f.label) ?? 0
  let age = 1 - f.t / f.life
  let span = overclock ? 1.8 : 1.15
  let r0 = 58.0
  let r1 = 58 + age * 38
  var c = base
  c.blendMode = .plusLighter
  // Afterimage tail: two fading wider arcs behind the leading edge
  for i in stride(from: 3, through: 0, by: -1) {
    let k = Double(i) / 3
    let r = r0 + (r1 - r0) * (1 - k * 0.35) - k * 8
    let spanI = span * (1 - k * 0.12)
    var shading = GraphicsContext.Shading.color(css(i == 0 ? HOT : i == 1 ? GOLD : ORANGE))
    if let skinTime {
      let stops = (0..<3).map { weaponSkinInk("filo-espectro", skinTime, Double($0) * 80 + Double(i) * 30)! }
      shading = .linearGradient(Gradient(colors: stops), startPoint: CGPoint(x: f.x - r, y: f.y - r), endPoint: CGPoint(x: f.x + r, y: f.y + r))
    }
    c.opacity = (1 - age) * (0.25 + 0.75 * (1 - k))
    c.stroke(arcPath(f.x, f.y, r, a - spanI, a + spanI), with: shading,
             style: StrokeStyle(lineWidth: (overclock ? 8 : 5.5) * (1 - k * 0.45), lineCap: .round))
  }
  // White edge flash (hit hook can boost this via label suffix or color)
  if f.color == "#ffffff" || f.label.hasSuffix("|hit") {
    c.opacity = 0.9 * (1 - age)
    c.stroke(arcPath(f.x, f.y, r1 + 2, a - span, a + span), with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
  }
}

func drawKatanaHaz(_ base: GraphicsContext, _ s: Shot, _ tactile: Bool = false, _ skinColor: Color? = nil) {
  let overclock = s.overclocked ?? false
  let a = atan2(s.vy, s.vx)
  let fade = max(0, s.life / (s.duration ?? 1))
  let age = 1 - fade
  let w = hazWidthOf(overclock)
  let radius = 36 * w + age * 16 * w
  let span = asin(min(1, KATANA_TUNING.waveHalfWidth * w / radius))
  // The bright leading edge follows the simulated wave, including its wall/shield stop.
  let cx = s.x - cos(a) * radius
  let cy = s.y - sin(a) * radius
  var c = base
  c.blendMode = .plusLighter
  let arc = arcPath(cx, cy, radius, a - span, a + span)
  let round = { (lw: Double) in StrokeStyle(lineWidth: lw, lineCap: .round) }
  // Pink / orange glow halo
  c.opacity = fade * 0.4
  c.stroke(arc, with: .color(skinColor ?? css(PINK)), style: round(14 * w))
  c.opacity = fade * 0.75
  c.stroke(arc, with: .color(css(ORANGE)), style: round(8 * w))
  // Thick hot core
  c.opacity = fade
  c.stroke(arc, with: .color(skinColor ?? css(GOLD)), style: round(4.2 * w))
  c.stroke(arcPath(cx, cy, radius, a - span * 0.92, a + span * 0.92), with: .color(css(HOT)), style: round(1.8 * w))
  // Ember streaks trailing behind the crescent
  let embers = mobileCount(overclock ? 7 : 5, tactile)
  for i in 0..<embers {
    let t = (Double(i) + 0.5) / Double(embers)
    let off = (t - 0.5) * span * 2
    let behind = 10 + t * 22 + age * 8
    let ex = cx - cos(a) * behind + cos(a + .pi / 2) * off * radius * 0.35
    let ey = cy - sin(a) * behind + sin(a + .pi / 2) * off * radius * 0.35
    c.opacity = fade * (0.4 + 0.5 * (1 - t))
    c.stroke(linePath(ex, ey, ex - cos(a) * (10 + t * 14), ey - sin(a) * (10 + t * 14)),
             with: .color(css(i % 2 == 1 ? ORANGE : GOLD)), style: round(1.4))
  }
}

func drawMuzzle(_ base: GraphicsContext, _ f: Fx) {
  let a = jsParseFloat(f.label) ?? 0
  var width = 1.0
  if let bar = f.label.firstIndex(of: "|") {
    let v = jsNumber(String(f.label[f.label.index(after: bar)...]))
    width = v == 0 ? 1 : v
  } else {
    let v = jsNumber(f.label)
    width = v == 0 ? 1 : v
  }
  let age = 1 - f.t / f.life
  let r = 8 + age * 22
  var c = base
  c.blendMode = .plusLighter
  c.translateBy(x: f.x, y: f.y)
  c.rotate(by: .radians(a))
  // Cone burst at the barrel
  var cone = Path()
  cone.move(to: .zero)
  cone.addLine(to: CGPoint(x: r, y: -r * 0.7 * width))
  cone.addLine(to: CGPoint(x: r * 0.55, y: 0))
  cone.addLine(to: CGPoint(x: r, y: r * 0.7 * width))
  cone.closeSubpath()
  c.opacity = max(0, f.t / f.life) * 0.55
  c.fill(cone, with: .color(css(f.color)))
  c.opacity = max(0, f.t / f.life)
  c.strokeLine(0, 0, r * 0.85, 0, .white, 1.6)
}

func drawRailBeam(_ base: GraphicsContext, _ f: Fx, _ overclock: Bool = false, _ skinTime: Double? = nil) {
  guard let pts = f.path, pts.count >= 2 else { return }
  let fade = max(0, f.t / f.life)
  var c = base
  c.blendMode = .plusLighter
  var beam = GraphicsContext.Shading.color(css(CYAN))
  if let skinTime {
    let first = pts[0], last = pts[pts.count - 1]
    let stops = (0..<3).map { weaponSkinInk("riel-aurora", skinTime, Double($0) * 2)! }
    beam = .linearGradient(Gradient(colors: stops), startPoint: first.cg, endPoint: last.cg)
  }
  var path = Path()
  path.move(to: pts[0].cg)
  for p in pts.dropFirst() { path.addLine(to: p.cg) }
  let round = { (lw: Double) in StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round) }
  // thin glow
  c.opacity = fade * 0.45
  c.stroke(path, with: beam, style: round(overclock ? 10 : 7))
  // thick core
  c.opacity = fade
  c.stroke(path, with: beam, style: round(overclock ? 3.4 : 2.4))
  c.stroke(path, with: .color(.white), style: round(1.1))
}

func drawRailCharge(_ base: GraphicsContext, _ p: Point, _ a: Double, _ timeLeft: Double) {
  let k = 1 - timeLeft / VFX_TUNING.railChargeLife
  var c = base
  c.blendMode = .plusLighter
  c.translateBy(x: p.x, y: p.y)
  c.rotate(by: .radians(a))
  // Lines converging to the barrel
  let reach = 46 - k * 28
  c.opacity = 0.35 + k * 0.65
  for s in [-1.0, 1.0] {
    c.strokeLine(8, s * reach, VFX_TUNING.muzzleOffset[3], s * (3 - k * 1.5), css(CYAN), 1.2)
  }
  c.strokeLine(16, 0, 16 + 10 + k * 16, 0, .white, 1.4)
}

func drawRailGuide(_ base: GraphicsContext, _ g: Game) {
  let pts = g.railPath(true)
  if pts.count < 2 { return }
  var c = base
  var path = Path()
  path.move(to: pts[0].cg)
  for p in pts.dropFirst() { path.addLine(to: p.cg) }
  c.opacity = 0.35
  c.stroke(path, with: .color(css(CYAN)), style: StrokeStyle(lineWidth: 1.2, dash: [5, 6]))
  if pts.count >= 3 {
    c.opacity = 0.5
    c.stroke(circlePath(pts[1].x, pts[1].y, 4), with: .color(css(CYAN)), lineWidth: 1.2)
  }
}

func drawBlinkFlash(_ base: GraphicsContext, _ f: Fx) {
  // label "x2,y2" = arrival (origin is the departure). Afterimage line + flash circle.
  let parts = f.label.split(separator: ",").map { Double($0) }
  guard parts.count >= 2, let x2 = parts[0], let y2 = parts[1], x2.isFinite else { return }
  let age = 1 - f.t / f.life
  var c = base
  c.blendMode = .plusLighter
  neonPath(c, css(CYAN), 2.4, linePath(f.x, f.y, x2, y2))
  c.opacity = max(0, f.t / f.life)
  c.strokeCircle(x2, y2, 10 + age * 22, css(CYAN), 3)
  c.strokeCircle(x2, y2, 6 + age * 8, .white, 1.4)
}

private func drawEmber(_ base: GraphicsContext, _ f: Fx) {
  var c = base
  c.blendMode = .plusLighter
  c.strokeLine(f.x, f.y, f.x - f.vx * 0.03, f.y - f.vy * 0.03, css(f.color.isEmpty ? ORANGE : f.color), 1.4)
}

private func drawPixel(_ base: GraphicsContext, _ f: Fx) {
  let s = 3 + (1 - f.t / f.life) * 2
  var c = base
  c.blendMode = .plusLighter
  c.fillRect(f.x - s / 2, f.y - s / 2, s, s, css(f.color.isEmpty ? PELLET : f.color))
}

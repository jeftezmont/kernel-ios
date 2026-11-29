import SwiftUI

// Port of src/render/arena.ts (touch path: the iOS app is always "tactil").
// `c` already carries the camera transform (arena units); `hud` carries the whole-room transform
// (the web game's 1080×600, HUD_W×HUD_H, fitted to the screen) used for the boss bar and notices,
// so they stay on screen and keep their size while the camera is zoomed into the bigger room.

/// Touch visuals: shadow blurs are 0 on touch in the web game (VFX_TUNING.mobileShadowScale = 0).
let RENDER_TOUCH = true

struct SectorPaletteColors {
  let grid: Color, wall: Color, dot: Color, accent: Color
  let accentHex: String
}

func sectorPalette(_ g: Game) -> SectorPaletteColors {
  let p = SECTOR_PALETTES[g.sector.palette]
  return SectorPaletteColors(grid: css(p.grid), wall: css(p.wall), dot: css(p.dot), accent: css(p.accent), accentHex: p.accent)
}

/// JS Number(s) (0 for an empty or invalid string).
func jsNumber(_ s: String) -> Double { Double(s.trimmingCharacters(in: .whitespaces)) ?? 0 }
/// JS parseFloat(s): the leading number of the string, or nil (NaN).
func jsParseFloat(_ s: String) -> Double? {
  var end = s.startIndex
  var seen = false
  for (k, ch) in zip(s.indices, s) {
    if ch.isNumber || ch == "." || ((ch == "-" || ch == "+") && k == s.startIndex) || (ch == "e" && seen) { end = s.index(after: k); if ch.isNumber { seen = true } }
    else { break }
  }
  return Double(s[s.startIndex..<end])
}

private let PANEL_FILL = "#10151e"

/// arena.ts `poly`: dark-filled polygon with a 2 px outline.
func arenaPoly(_ c: GraphicsContext, _ x: Double, _ y: Double, _ r: Double, _ n: Int, _ ang: Double, _ col: Color) {
  let p = polyPath(x, y, r, n, ang)
  c.fill(p, with: .color(css(PANEL_FILL)))
  c.stroke(p, with: .color(col), lineWidth: 2)
}

func arenaLabel(_ c: GraphicsContext, _ s: String, _ x: Double, _ y: Double, _ col: Color, _ size: Double = 14, align: TextAlign = .center) {
  fillText(c, s, x, y, col, size: size, align: align)
}

func arena(_ base: GraphicsContext, _ hud: GraphicsContext, _ g: Game, visible: CGRect) {
  let touch = RENDER_TOUCH
  setVfxQuality(touch)
  let palette = sectorPalette(g)
  let dark = isGlitchTrap(g.roomTrap) || (g.runMods.darkRooms && g.room.type == .combat && !g.room.clear)
  let left = Double(visible.minX), top = Double(visible.minY), right = Double(visible.maxX), bottom = Double(visible.maxY)
  base.fillRect(left, top, right - left, bottom - top, css("#080e16"))
  let shake = max(g.shieldShake > 0 ? AEGIS_SHIELD.shake : 0, g.shake)
  let visualTime = g.time + (g.state == .victory ? PROGRESSION.victoryBurstTime - g.victoryTime : 0)
  var c = base
  c.translateBy(x: sin(visualTime * 110) * shake + g.kick.x, y: cos(visualTime * 98) * shake + g.kick.y)
  let pad = 32.0 // Cover the edges even while the camera shakes.
  // Prompt 21: a quieter floor on touch so bullets and enemies stand out on a small screen.
  // iOS: bigger floor cells (FLOOR_GRID instead of the web's 32) plus a small brighter cross every
  // second intersection, so the floor reads at phone size without getting busy.
  do {
    var grid = Path()
    var i = floor((left - pad) / FLOOR_GRID) * FLOOR_GRID
    while i < right + pad { grid.move(to: CGPoint(x: i, y: top - pad)); grid.addLine(to: CGPoint(x: i, y: bottom + pad)); i += FLOOR_GRID }
    var j = floor((top - pad) / FLOOR_GRID) * FLOOR_GRID
    while j < bottom + pad { grid.move(to: CGPoint(x: left - pad, y: j)); grid.addLine(to: CGPoint(x: right + pad, y: j)); j += FLOOR_GRID }
    var gc = c
    gc.opacity = touch ? 0.4 : 1
    gc.stroke(grid, with: .color(palette.grid), lineWidth: 1)
    var marks = Path()
    let major = FLOOR_GRID * 2
    var mx = floor((left - pad) / major) * major
    while mx < right + pad {
      var my = floor((top - pad) / major) * major
      while my < bottom + pad {
        marks.move(to: CGPoint(x: mx - 5, y: my)); marks.addLine(to: CGPoint(x: mx + 5, y: my))
        marks.move(to: CGPoint(x: mx, y: my - 5)); marks.addLine(to: CGPoint(x: mx, y: my + 5))
        my += major
      }
      mx += major
    }
    var mc = c
    mc.opacity = touch ? 0.75 : 1
    mc.stroke(marks, with: .color(palette.grid), lineWidth: 1.5)
  }
  // Touch never draws the floor dots (arena.ts: `if (!touch)`).
  c.clip(to: Path(CGRect(x: 0, y: 0, width: W, height: H)))

  // Floor ripple of ring / emp effects.
  for f in g.fx where f.type == "ring" || f.type == "emp" {
    let age = 1 - f.t / f.life
    let mult = jsNumber(f.label) == 0 ? 1 : jsNumber(f.label)
    let radius = age * (f.type == "emp" ? 750 : 80) * mult
    let edge = radius + 24, outer = edge * edge, inner = pow(max(0, radius - 24), 2)
    var ripple = Path()
    var x = max(FLOOR_GRID, ceil((f.x - edge) / FLOOR_GRID) * FLOOR_GRID)
    while x < W && x <= f.x + edge {
      var y = max(FLOOR_GRID, ceil((f.y - edge) / FLOOR_GRID) * FLOOR_GRID)
      while y < H && y <= f.y + edge {
        let squared = (x - f.x) * (x - f.x) + (y - f.y) * (y - f.y)
        if squared <= outer && squared >= inner {
          let delta = abs(squared.squareRoot() - radius)
          let shift = (1 - delta / 24) * 7
          ripple.move(to: CGPoint(x: x - 8, y: y))
          ripple.addLine(to: CGPoint(x: x, y: y - shift))
          ripple.addLine(to: CGPoint(x: x + 8, y: y))
        }
        y += FLOOR_GRID
      }
      x += FLOOR_GRID
    }
    var rc = c
    rc.opacity = (1 - age) * 0.45
    rc.stroke(ripple, with: .color(css(f.color)), lineWidth: 1)
  }

  let bounds = g.bounds
  if bounds.left > 0 {
    let shade = css("#080a12de")
    c.fillRect(0, 0, bounds.left, H, shade)
    c.fillRect(bounds.right, 0, W - bounds.right, H, shade)
    c.fillRect(bounds.left, 0, bounds.right - bounds.left, bounds.top, shade)
    c.fillRect(bounds.left, bounds.bottom, bounds.right - bounds.left, H - bounds.bottom, shade)
  }
  c.strokeRect(bounds.left + 12, bounds.top + 12, bounds.right - bounds.left - 24, bounds.bottom - bounds.top - 24,
               bounds.left > 0 ? palette.accent : palette.wall, 3)

  // Doors.
  let pink = css("#ff347b"), lime = css("#a8ff35")
  for (i, r) in g.neighbors().enumerated() {
    guard let r, bounds.left <= 0 else { continue }
    let x = [W / 2, W - 12, W / 2, 12][i], y = [12, H / 2, H - 12, H / 2][i]
    let col = !g.room.clear ? pink : r.type == .boss ? css("#ff9842") : palette.accent
    var d = c
    d.translateBy(x: x, y: y)
    d.rotate(by: .radians(Double(i) * .pi / 2))
    d.fillRect(-70, -5, 140, 14, css("#081019"))
    d.strokeLine(-68, 0, 68, 0, col, g.room.clear ? 1 : 5)
    d.strokeLine(-70, 0, -70, 14, col, 4)
    d.strokeLine(70, 0, 70, 14, col, 4)
    // The bottom door is drawn turned 180°; flip its label back so it reads upright.
    if i == 2 { d.translateBy(x: 0, y: 18); d.rotate(by: .radians(.pi)); d.translateBy(x: 0, y: -27) }
    arenaLabel(d, g.room.clear ? roomTypeName(r.type).uppercased() : "BLOQUEADA", 0, 27, col, 12)
  }

  if let wall = g.hiddenNullwallWall {
    let side = wall.side
    let inset = NULLWALL_ROOM.wallInset
    let wx = [W / 2, W - inset, W / 2, inset][side], wy = [inset, H / 2, H - inset, H / 2][side]
    let visual = NULLWALL_ROOM.visual
    var w = c
    w.translateBy(x: wx, y: wy)
    w.rotate(by: .radians(Double(side) * TAU / 4))
    w.opacity = visual.crackAlpha
    func crack(_ color: Color, _ offset: Double = 0) {
      var p = Path()
      for pt in visual.crack { p.lineToOrMove(pt[0] * NULLWALL_ROOM.markHalfWidth + offset, pt[1] * visual.crackDepth + offset) }
      w.stroke(p, with: .color(color), lineWidth: 2)
    }
    crack(pink)
    if sin(g.time * visual.flickerHz * TAU) > 0 { crack(palette.accent, visual.glitchOffset) }
  }
  // The start-room hints are desktop only (`!touch`).

  if let trap = g.roomTrap { drawRoomTrap(c, trap, palette.accent, touch) }
  if g.room.type != .clinic {
    for b in g.room.cover {
      c.fillRect(b.x, b.y, b.w, b.h, css("#15232d"))
      c.strokeRect(b.x, b.y, b.w, b.h, css("#50818c"), 2)
      c.strokeRect(b.x + 5, b.y + 5, b.w - 10, b.h - 10, css("#50818c"), 2)
      var hatch = Path()
      var k = 8.0
      while k < b.w - 6 { hatch.move(to: CGPoint(x: b.x + k, y: b.y + 7)); hatch.addLine(to: CGPoint(x: b.x + k - 5, y: b.y + 14)); k += 12 }
      c.stroke(hatch, with: .color(css("#407886")), lineWidth: 1)
    }
  }
  let nearbyChest = g.nearbyChest
  for chest in g.room.chests {
    let x = chest.x, y = chest.y, opened = chest.opened, tier = chest.tier
    let color = opened ? palette.dot : tier == .vault ? css("#ffbb55") : tier == .rare ? css("#c385ff") : lime
    let scale = g.room.type == .combat ? 0.65 : 1
    var cc = c
    cc.translateBy(x: x, y: y)
    cc.scaleBy(x: scale, y: scale)
    arenaPoly(cc, 0, 0, 30, tier == .vault ? 6 : 4, tier == .vault ? 0 : .pi / 4, color)
    cc.strokeCircle(0, 0, 41, color, 1)
    cc.fillRect(-6, -4, 12, 9, color)
    if tier == .vault && !opened && chest.free != true { cc.stroke(arcPath(0, -5, 4, .pi, 0), with: .color(color), lineWidth: 2) }
    let name = tier == .vault ? "BÓVEDA" : tier == .rare ? "COFRE RARO" : "COFRE COMÚN"
    let action = opened ? " · ABIERTO" : chest.free == true ? " · GRATIS" : tier == .vault ? " · LLAVE O \(CHEST_TUNING.vaultPrice) CR" : ""
    arenaLabel(c, name + action, x, y + 56 * scale, color, 14)
    if touch && nearbyChest === chest { arenaLabel(c, "USAR · ABRIR", x, y + 56 * scale + 20, color, 14) }
  }
  if let secret = g.room.secret {
    let fragments = NULLWALL_ROOM.fragments, terminal = NULLWALL_ROOM.terminal, visual = NULLWALL_ROOM.visual
    if !secret.fragmentsTaken {
      let y = fragments.y + sin(g.time * visual.flickerHz) * visual.fragmentFloat
      arenaPoly(c, fragments.x, y, visual.fragmentRadius, 4, 0, lime)
      arenaLabel(c, "+\(fragments.amount) FRAGMENTOS", fragments.x, fragments.y + visual.terminalHeight, lime)
    }
    let l = terminal.x - visual.terminalWidth / 2, t = terminal.y - visual.terminalHeight / 2
    c.fillRect(l, t, visual.terminalWidth, visual.terminalHeight, css(PANEL_FILL))
    c.strokeRect(l, t, visual.terminalWidth, visual.terminalHeight, pink, 2)
    arenaLabel(c, "//", terminal.x, terminal.y + visual.fragmentRadius, pink)
    arenaLabel(c, secret.terminalRead ? "VOLVER A LEER" : touch && g.nearNullwallTerminal ? "USAR · LEER TERMINAL" : "TERMINAL",
               terminal.x, terminal.y + visual.terminalHeight, pink)
  }
  if g.room.type == .boss && g.room.clear && g.state != .victory {
    arenaPoly(c, W / 2, H / 2, 32, 6, 0, lime)
    c.strokeCircle(W / 2, H / 2, 43, lime)
    arenaLabel(c, touch ? "USAR · ASCENSOR KERNEL" : "ASCENSOR KERNEL", W / 2, H / 2 + 69, lime)
  }
  if g.room.type == .clinic { drawRipperdocRoom(c, g) }
  drawEncountersBack(c, g, touch)

  for f in g.foes {
    if f.hp <= 0 { continue }
    if drawEncounterFoe(c, g, f, touch) { continue }
    let col = f.flash > 0 ? Color.white : f.k == .aegis && f.shield <= 0 ? css("#a5325d") : css(enemyColor(f.k))
    let r: Double = f.k == .boss ? 38 : 17
    let sides = f.k == .hunter ? 3 : f.k == .sentry ? 4 : 6
    let angle = f.k == .node ? (g.ghost > 0 ? f.angle : g.time) : f.angle
    if g.breaching {
      let offset = sin(g.time * 30 + Double(f.id)) * 6
      arenaPoly(c, f.x + offset, f.y - 2, r, sides, angle, css("#00f0ff88"))
      arenaPoly(c, f.x - offset, f.y + 2, r, sides, angle, css("#ff347b88"))
    }
    if f.spawn > 0 {
      c.strokeCircle(f.x, f.y, r + f.spawn * 42, col, 1)
      c.stroke(arcPath(f.x, f.y, r, 0, (g.time * 5).truncatingRemainder(dividingBy: TAU)), with: .color(col), lineWidth: 1)
      continue
    }
    if (f.k == .hunter && f.charge > 0.35) || (f.k == .boss && f.charge > 0) {
      let firing = f.k == .boss && f.charge < 1.65
      c.strokeLine(f.x, f.y, f.x + cos(f.angle) * rs(1400), f.y + sin(f.angle) * rs(1400),
                   firing ? css("#ff2a6d") : css("#ff418a83"), firing ? 9 : 1.5)
    }
    arenaPoly(c, f.x, f.y, r, sides, angle, col)
    arenaPoly(c, f.x, f.y, r * 0.53, 4, g.time, col)
    if f.k == .aegis { drawAegisShield(c, f, g.time, touch) }
    if f.k == .boss { c.strokeCircle(f.x, f.y, 50, col, 1) }
  }
  if g.weapon == 3 && g.railAiming { drawRailGuide(c, g) }
  drawShotsV2(c, g, dark ? .player : nil)
  for o in g.room.orbs {
    let col = o.kind == .vital ? css("#ff5387") : o.kind == .dorado ? css("#ffd454") : css("#73ffab")
    let y = o.y + sin(g.time * 3 + o.x) * 2
    c.strokeCircle(o.x, y, o.kind == .curacion ? 9 : 13, col, 2)
    if o.kind == .vital {
      let rows = ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]
      var heart = Path()
      for (j, row) in rows.enumerated() {
        for (i, ch) in row.enumerated() where ch == "1" {
          heart.addRect(CGRect(x: o.x - 7 + 2 * Double(i), y: y - 6 + Double(j) * 2, width: 2, height: 2))
        }
      }
      c.fill(heart, with: .color(col))
    } else if o.kind == .dorado {
      arenaPoly(c, o.x, y, 7, 4, -.pi / 2, col)
    } else {
      c.strokeLine(o.x - 4, y, o.x + 4, y, col, 2)
      c.strokeLine(o.x, y - 4, o.x, y + 4, col, 2)
    }
  }
  for l in g.loot { arenaPoly(c, l.x, l.y, 5, 4, g.time, lime) }
  for key in g.room.vaultKeys {
    let y = key.y + sin(g.time * 4) * 3, k = css("#ffc548")
    c.strokeCircle(key.x - 5, y, 5, k, 2)
    c.strokeLine(key.x, y, key.x + 12, y, k, 2)
    c.strokeLine(key.x + 9, y, key.x + 9, y + 5, k, 2)
  }
  drawPlayerAndWeapon(c, g)
  if g.drone > 0 {
    // Prompt 24 · Dron centinela orbiting the player.
    let d = g.dronePoint()
    var dc = c
    dc.translateBy(x: d.x, y: d.y)
    dc.rotate(by: .radians(g.time * 4))
    dc.opacity = g.drone < 1.5 ? 0.4 + 0.6 * abs(sin(g.time * 12)) : 1
    var p = Path()
    p.move(to: CGPoint(x: 0, y: -7)); p.addLine(to: CGPoint(x: 7, y: 0)); p.addLine(to: CGPoint(x: 0, y: 7)); p.addLine(to: CGPoint(x: -7, y: 0))
    p.closeSubpath()
    dc.stroke(p, with: .color(lime), lineWidth: 2)
  }
  if g.weapon == 3 && g.railCharge > 0 { drawRailCharge(c, Point(g.p.x, g.p.y), g.aim, g.railCharge) }
  drawFxV2(c, g)
  // Audit: darkness goes under the encounter front layer; room objectives are drawn later in the HUD layer.
  if dark { drawRoomDarkness(c, Point(g.p.x, g.p.y)) }
  drawEncountersFront(c, g, touch)
  for f in g.fx where f.type == "shield-line" {
    var sc = c
    sc.opacity = max(0, f.t / f.life)
    let a = jsNumber(f.label) + (f.life - f.t) * 5
    sc.strokeLine(f.x, f.y, f.x + cos(a) * 6, f.y + sin(a) * 6, css(f.color), 2)
  }
  if dark { drawShotsV2(c, g, .foe) }

  // HUD layers in the whole-room transform.
  drawEncountersHud(hud, g, touch)
  if let boss = g.foes.first(where: { $0.k == .boss && $0.hp > 0 }) {
    hud.fillRect(HUD_W * 0.27, 44, HUD_W * 0.46, 5, css("#54243b"))
    hud.fillRect(HUD_W * 0.27, 44, (HUD_W * 0.46 * Double(boss.hp)) / Double(boss.max), 5, pink)
    arenaLabel(hud, BOSS_NAMES[g.bossId] ?? "", HUD_W / 2, 35, pink)
  }
  // The minimap is drawn by the UI (drawMinimap in its own Canvas, tap → full map).
  if g.cosmeticToastTime > 0 { arenaLabel(hud, g.cosmeticToast, HUD_W / 2, 108, css("#ffc548"), 15) }
  if g.noticeTime > 0 { arenaLabel(hud, g.notice, HUD_W / 2, 82, css("#e7ffff"), 18) }
}

/// roomNames[type] (catalog.ts).
func roomTypeName(_ t: RoomType) -> String {
  roomNames[t]
}

func enemyColor(_ k: Kind) -> String {
  enemies[k].color
}

/// Floor cell size in arena units (the web game uses 32; bigger on iOS so it reads at phone size).
let FLOOR_GRID: Double = 48

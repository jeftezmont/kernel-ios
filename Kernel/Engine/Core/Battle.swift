import SwiftUI

// Port of src/game/battle.ts: shared encounter hooks and small combat helpers.
// TS structural typing (`Foe`, `Shot`, `Fx`… are all `Point &`) is modelled with PointLike:
// every helper that takes a TS `Point` accepts any PointLike value (Point, Foe, Shot, Fx…).

protocol PointLike {
  var x: Double { get }
  var y: Double { get }
}
extension PointLike {
  /// A plain Point copy of this position.
  var point: Point { Point(x: x, y: y) }
}
extension Point: PointLike {}

/// A PointLike reference whose position can be changed in place (Foe, Shot, Fx, Credit…).
protocol PointObject: AnyObject, PointLike {
  var x: Double { get set }
  var y: Double { get set }
}

struct Bounds: Equatable {
  var left: Double
  var right: Double
  var top: Double
  var bottom: Double
}
let ARENA_BOUNDS = Bounds(left: 0, right: W, top: 0, bottom: H)

/// TS onKill result `"normal" | "heat" | "none"`. A hook returning nil is TS `void` (keep the
/// previous value); return `KillReward.none` explicitly (not `.none`, which is nil).
enum KillReward: String, CaseIterable, Codable {
  case normal, heat, none
}

/// TS `Encounter`: every hook is optional. Not final so room modes can subclass it
/// (TS `RoomModeEncounter = Encounter & { … }`).
class Encounter {
  var start: ((Game) -> Void)?
  var tick: ((Game, Double) -> Void)?
  var pending: (() -> Bool)?
  var shot: ((Game, Shot, Double) -> Void)?
  var ai: ((Game, Foe, Double) -> Bool)?
  var radius: ((Foe) -> Double?)?
  var damageTarget: ((Game, Foe) -> Foe?)?
  var damageFactor: ((Game, Foe) -> Double)?
  var onHit: ((Game, Foe, Bool) -> Void)?
  var onKill: ((Game, Foe) -> KillReward?)?
  var onBlink: ((Game) -> Void)?
  var drawBack: ((inout GraphicsContext, Game, Bool) -> Void)?
  var drawFoe: ((inout GraphicsContext, Game, Foe, Bool) -> Bool)?
  var drawFront: ((inout GraphicsContext, Game, Bool) -> Void)?
  /// iOS: screen-space overlay drawn in the HUD transform (HUD_W×HUD_H, the web game's 1080×600),
  /// for text that must stay visible while the camera follows the player in the bigger room.
  var drawHud: ((inout GraphicsContext, Game, Bool) -> Void)?

  init(
    start: ((Game) -> Void)? = nil,
    tick: ((Game, Double) -> Void)? = nil,
    pending: (() -> Bool)? = nil,
    shot: ((Game, Shot, Double) -> Void)? = nil,
    ai: ((Game, Foe, Double) -> Bool)? = nil,
    radius: ((Foe) -> Double?)? = nil,
    damageTarget: ((Game, Foe) -> Foe?)? = nil,
    damageFactor: ((Game, Foe) -> Double)? = nil,
    onHit: ((Game, Foe, Bool) -> Void)? = nil,
    onKill: ((Game, Foe) -> KillReward?)? = nil,
    onBlink: ((Game) -> Void)? = nil,
    drawBack: ((inout GraphicsContext, Game, Bool) -> Void)? = nil,
    drawFoe: ((inout GraphicsContext, Game, Foe, Bool) -> Bool)? = nil,
    drawFront: ((inout GraphicsContext, Game, Bool) -> Void)? = nil
  ) {
    self.start = start
    self.tick = tick
    self.pending = pending
    self.shot = shot
    self.ai = ai
    self.radius = radius
    self.damageTarget = damageTarget
    self.damageFactor = damageFactor
    self.onHit = onHit
    self.onKill = onKill
    self.onBlink = onBlink
    self.drawBack = drawBack
    self.drawFoe = drawFoe
    self.drawFront = drawFront
  }
}

func aimAt(_ from: some PointLike, _ to: some PointLike) -> Double {
  atan2(to.y - from.y, to.x - from.x)
}
func distance(_ a: some PointLike, _ b: some PointLike) -> Double {
  hypot(a.x - b.x, a.y - b.y)
}
@discardableResult
func enemyShot(_ g: Game, _ from: some PointLike, _ angle: Double, _ speed: Double, _ life: Double = 7, _ type: String = "hostile") -> Shot {
  g.projectile(from, angle, speed, type, 1, life, 0, true)
}
func fan(_ g: Game, _ at: some PointLike, _ angle: Double, _ count: Int, _ spread: Double, _ speed: Double) {
  for i in 0..<max(0, count) {
    enemyShot(g, at, angle + (Double(i) - Double(count - 1) / 2) * spread, speed)
  }
}
func ring(_ g: Game, _ at: some PointLike, _ angle: Double, _ count: Int, _ speed: Double) {
  for i in 0..<max(0, count) { enemyShot(g, at, angle + Double(i) * TAU / Double(count), speed) }
}

// ─── Canvas helpers (TS hex / circle / drawOrbitDrone) ───
// Canvas 2D keeps lineWidth/shadow as context state; GraphicsContext does not, so they are
// explicit parameters here. Apply a shadow with `c.addFilter(.shadow(...))` before calling.

func cssColor(_ value: String) -> Color {
  switch value {
  case "white": return .white
  case "black": return .black
  default: return Color(hex: value)
  }
}

func hex(_ c: inout GraphicsContext, _ p: some PointLike, _ radius: Double, _ color: String,
         _ rotation: Double = 0, _ sides: Int = 6, lineWidth: Double = 1) {
  var path = Path()
  for i in 0..<sides {
    let angle = rotation + Double(i) * TAU / Double(sides)
    let q = CGPoint(x: p.x + radius * cos(angle), y: p.y + radius * sin(angle))
    if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
  }
  path.closeSubpath()
  c.fill(path, with: .color(Color(hex: "#10151e")))
  c.stroke(path, with: .color(cssColor(color)), lineWidth: lineWidth)
}

func circle(_ c: inout GraphicsContext, _ p: some PointLike, _ radius: Double, _ color: String,
            lineWidth: Double = 1, dash: [CGFloat] = []) {
  let path = Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
  c.stroke(path, with: .color(cssColor(color)), style: StrokeStyle(lineWidth: lineWidth, dash: dash))
}

func drawOrbitDrone(_ c: inout GraphicsContext, _ g: Game, _ f: Foe, _ touch: Bool) {
  var layer = c
  if !touch { layer.addFilter(.shadow(color: cssColor("#a8ff35"), radius: 4)) }
  hex(&layer, f, 14, f.flash > 0 ? "white" : "#a8ff35", g.time + Double(f.id), 4, lineWidth: 2)
  circle(&layer, f, 5, "#a8ff35", lineWidth: 2)
}

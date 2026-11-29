import SwiftUI

// Port of src/render/touchCamera.ts + src/render/desktopLayout.ts (arenaTransform) and the frame
// composition of src/main.ts (frame → arena, bracket, offscreen markers).
// Prompt 21 · Touch camera: the camera zooms in and follows the player, with arrows at the screen
// edge for enemies out of view and a bracket on the auto-aim target. Sizes are in points (CSS px).

/// Render-side state that survives between frames (camera smoothing, pilot motion, frame clock).
final class RenderState {
  static let shared = RenderState()
  /// Camera centre in arena units.
  var camX: Double = W / 2
  var camY: Double = H / 2
  var camReady = false
  /// Last `time` passed to renderGame (for dt).
  var lastTime: Double? = nil
  /// Band kept free at the bottom of the screen for the touch weapon strip, in points
  /// (main.ts: min(0.18, 58 / h) of the height in landscape). The UI can change it.
  var bottomReservePoints: Double = 58
  /// Fraction of the height reserved at the bottom (derived every frame).
  var bottomReserve: Double = 0
  /// Previous player position, to know whether the pilot is moving (cosmetic-visuals drawGamePilot).
  var pilotPrevious: Point? = nil
  /// Last view, so the UI can map taps (screen point → arena point) like pointInArena.
  var view = CameraView(scale: 1, x: 0, y: 0, zoomed: false)
  /// Whole-room HUD transform of the last frame (minimap hit-testing on touch).
  var hud = CameraView(scale: 1, x: 0, y: 0, zoomed: false)

  /// Screen point → arena point with the last frame's camera.
  func arenaPoint(_ p: CGPoint) -> Point {
    Point((Double(p.x) - view.x) / view.scale, (Double(p.y) - view.y) / view.scale)
  }
  /// Screen point → arena point in the whole-room HUD transform (minimap taps).
  func hudPoint(_ p: CGPoint) -> Point {
    Point((Double(p.x) - hud.x) / hud.scale, (Double(p.y) - hud.y) / hud.scale)
  }
}

struct CameraView {
  var scale: Double
  var x: Double
  var y: Double
  var zoomed: Bool
}

// Target size: about this many points per arena unit on touch screens (same as the web). Rooms on
// iOS are bigger instead (ROOM_SCALE), so there is more space to move without zooming everything.
private let TARGET_CSS_SCALE = 0.85
private let MAX_ZOOM = 1.8
// The outer wall is stroked at 12 units from the room edge (3 wide); the camera stops 14 units in,
// so the screen edge is the wall.
private let WALL_INSET: Double = 14

/// desktopLayout.ts arenaTransform: the whole W×H room fitted above the reserved band.
func arenaTransform(_ width: Double, _ height: Double) -> CameraView {
  fitTransform(width, height, W, H)
}

/// The web game's 1080×600 (HUD_W×HUD_H) fitted above the reserved band: the HUD canvas, and the
/// reference the touch zoom is computed from, so ROOM_SCALE makes rooms bigger, not the view smaller.
func hudTransform(_ width: Double, _ height: Double) -> CameraView {
  fitTransform(width, height, HUD_W, HUD_H)
}

private func fitTransform(_ width: Double, _ height: Double, _ w: Double, _ h: Double) -> CameraView {
  let usable = height * (1 - RenderState.shared.bottomReserve)
  let scale = min(width / w, usable / h)
  return CameraView(scale: scale, x: (width - w * scale) / 2, y: (usable - h * scale) / 2, zoomed: false)
}

func touchView(_ g: Game, _ cw: Double, _ ch: Double, _ dt: Double) -> CameraView {
  let cam = RenderState.shared
  let base = arenaTransform(cw, ch)
  // Same scale the web game picks for its 1080×600 room; the bigger iOS room just scrolls more.
  let reference = hudTransform(cw, ch).scale
  let s = reference * min(MAX_ZOOM, max(1, TARGET_CSS_SCALE / reference))
  if s <= base.scale * 1.02 {
    cam.camReady = false
    return base
  }
  // iOS: the room fills the whole screen. The controls float over the floor (no reserved band),
  // and the camera stops just inside the outer wall line, so nothing past the room is ever shown
  // and the wall outline stays off-screen (doors and their labels still show at the edge).
  let usable = ch
  let viewW = cw / s, viewH = usable / s
  func clampAxis(_ v: Double, _ view: Double, _ size: Double) -> Double {
    let inset = WALL_INSET
    return view >= size - inset * 2 ? size / 2 : max(view / 2 + inset, min(size - view / 2 - inset, v))
  }
  let tx = clampAxis(g.p.x, viewW, W), ty = clampAxis(g.p.y, viewH, H)
  // Snap on room changes (the player jumps to the door), ease otherwise.
  if !cam.camReady || hypot(tx - cam.camX, ty - cam.camY) > 260 {
    cam.camX = tx; cam.camY = ty; cam.camReady = true
  } else {
    let k = min(1, dt * 9)
    cam.camX += (tx - cam.camX) * k
    cam.camY += (ty - cam.camY) * k
  }
  return CameraView(scale: s, x: cw / 2 - cam.camX * s, y: usable / 2 - cam.camY * s, zoomed: true)
}

private func visibleFoe(_ f: Foe) -> Bool { f.hp > 0 && f.spawn <= 0 && f.k != .rootkit }

/// Arrows at the edge of the screen for enemies outside the view (screen space).
func drawOffscreenMarkers(_ c: GraphicsContext, _ g: Game, _ view: CameraView, _ size: CGSize) {
  if !view.zoomed { return }
  let cw = Double(size.width), ch = Double(size.height) * (1 - RenderState.shared.bottomReserve)
  let pad = 22.0, s = 9.0
  var marks: [(x: Double, y: Double, color: String)] = []
  for f in g.foes where visibleFoe(f) {
    marks.append((f.x, f.y, f.k == .boss ? "#ff9842" : "#ff347b"))
  }
  // Open doors out of view get a cyan arrow, so you always know where to go.
  if g.room.clear && g.bounds.left == 0 {
    let doors: [(Double, Double)] = [(W / 2, 12), (W - 12, H / 2), (W / 2, H - 12), (12, H / 2)]
    for (i, r) in g.neighbors().enumerated() {
      if let r { marks.append((doors[i].0, doors[i].1, r.type == .boss ? "#ff9842" : "#53f8ed")) }
    }
  }
  var arrow = Path()
  arrow.move(to: CGPoint(x: s, y: 0))
  arrow.addLine(to: CGPoint(x: -s * 0.8, y: s * 0.75))
  arrow.addLine(to: CGPoint(x: -s * 0.8, y: -s * 0.75))
  arrow.closeSubpath()
  for f in marks {
    let sx = f.x * view.scale + view.x, sy = f.y * view.scale + view.y
    if sx >= 0 && sx <= cw && sy >= 0 && sy <= ch { continue }
    let cx = cw / 2, cy = ch / 2
    let a = atan2(sy - cy, sx - cx)
    // Push the arrow out from the center until it meets the padded screen edge.
    let kx = (cw / 2 - pad) / max(1e-6, abs(cos(a)))
    let ky = (ch / 2 - pad) / max(1e-6, abs(sin(a)))
    let r = min(kx, ky)
    var c2 = c
    c2.translateBy(x: cx + cos(a) * r, y: cy + sin(a) * r)
    c2.rotate(by: .radians(a))
    c2.opacity = 0.9
    let col = css(f.color)
    // Cheap glow (shadowBlur 8): a soft wider copy under the arrow.
    c2.stroke(arrow, with: .color(col.opacity(0.35)), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
    c2.fill(arrow, with: .color(col))
  }
}

/// Corner brackets around the enemy the auto-aim is locked on (arena space).
func drawAutoAimBracket(_ c: GraphicsContext, _ target: Point?, _ time: Double) {
  guard let f = target else { return }
  let r = 24 + sin(time * 6) * 2, l = 8.0
  var p = Path()
  for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)] {
    let x = f.x + sx * r, y = f.y + sy * r
    p.move(to: CGPoint(x: x - sx * l, y: y))
    p.addLine(to: CGPoint(x: x, y: y))
    p.addLine(to: CGPoint(x: x, y: y - sy * l))
  }
  var c2 = c
  c2.opacity = 0.85
  c2.stroke(p, with: .color(css("#a8ff35")), lineWidth: 2)
}

// MARK: - Frame

/// Draws one game frame: background, arena, entities, fx, darkness, auto-aim bracket and
/// offscreen markers, with the touch camera (zoom + follow) over the W×H arena.
func renderGame(_ c: GraphicsContext, size: CGSize, game: Game, time: Double, touchAssist: Bool, autoTarget: Point?) {
  let state = RenderState.shared
  let w = Double(size.width), h = Double(size.height)
  guard w > 0, h > 0 else { return }
  let dt = min(0.1, max(0, time - (state.lastTime ?? time)))
  state.lastTime = time
  // Keep the bottom wall and its door above the touch weapon strip in landscape.
  state.bottomReserve = w > h ? min(0.18, state.bottomReservePoints / h) : 0
  c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(css("#080e16")))
  let view = touchView(game, w, h, dt)
  state.view = view
  let hud = hudTransform(w, h)
  state.hud = hud
  var world = c
  world.translateBy(x: view.x, y: view.y)
  world.scaleBy(x: view.scale, y: view.scale)
  var hudCtx = c
  hudCtx.translateBy(x: hud.x, y: hud.y)
  hudCtx.scaleBy(x: hud.scale, y: hud.scale)
  // Visible arena rectangle (the floor is drawn past the walls up to the screen edges).
  let visible = CGRect(x: floor(-view.x / view.scale), y: floor(-view.y / view.scale),
                       width: ceil(w / view.scale) + 1, height: ceil(h / view.scale) + 1)
  arena(world, hudCtx, game, visible: visible)
  if touchAssist && game.state == .play { drawAutoAimBracket(world, autoTarget, time) }
  drawOffscreenMarkers(c, game, view, size)
}

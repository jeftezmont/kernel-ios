import SwiftUI

// Port of src/render/minimap.ts (canvas side). Prompt 37 · Minimap + full floor map.
// The legend / dialog text is the UI's; this file only draws: the always-on minimap, the full map
// and the small legend icons (drawMapLegendIcon).

enum MapKind: String, CaseIterable {
  case start, combat, chest, vault, clinic, boss, secret, rest
  case waves, survive, core, elite, cold, miniboss
}
enum MapNodeState: String { case current, visited, known, far }
enum MapIconKind { case kind(MapKind), check }

let MODE_NAMES: [MapKind: String] = [
  .waves: "Oleadas", .survive: "Sobrevive", .core: "Núcleo", .elite: "Élite", .cold: "Sala fría", .miniboss: "Mini-jefe",
]

private let KIND_COLOR: [MapKind: String] = [
  .start: "#e7ffff", .combat: "#ff6a88", .waves: "#ff6a88", .survive: "#ff6a88", .core: "#ff6a88",
  .cold: "#9fe8ff", .elite: "#ffc548", .miniboss: "#ff9842", .boss: "#ff347b",
  .chest: "#a8ff35", .vault: "#ffbb55", .clinic: "#c385ff", .rest: "#7dffc8", .secret: "#b48cff",
]
let ROUTE_COLOR: [String: String] = ["short": "#5ff0c8", "long": "#ffb840"]
private let CHECK = "#6fe3a0"

/// Minimal room description the map needs (built from the Engine's Room).
struct MapRoom {
  var x: Int
  var y: Int
  var type: String
  var mode: String?
  var route: String?
  var seen: Bool
  var clear: Bool
  var looted: Bool
}

func mapKindOf(_ r: MapRoom) -> MapKind {
  if r.type == "combat", let m = r.mode, let k = MapKind(rawValue: m) { return k }
  return MapKind(rawValue: r.type) ?? .combat
}
func mapKindName(_ k: MapKind) -> String {
  if let n = MODE_NAMES[k] { return n }
  switch k {
  case .start: return "Entrada"
  case .combat: return "Combate"
  case .chest: return "Cofre"
  case .vault: return "Bóveda"
  case .secret: return "NULLWALL"
  case .clinic: return "Clínica"
  case .rest: return "Respiro"
  case .boss: return "Jefe"
  default: return k.rawValue
  }
}
private func fights(_ r: MapRoom) -> Bool { r.type == "combat" || r.type == "boss" }
private func adjacent(_ a: MapRoom, _ b: MapRoom) -> Bool { abs(a.x - b.x) + abs(a.y - b.y) == 1 }

private func mapRooms(_ g: Game) -> (rooms: [MapRoom], current: Int) {
  let rooms = g.visibleRooms.map(mapRoom)
  let cur = mapRoom(g.room)
  let index = rooms.firstIndex { $0.x == cur.x && $0.y == cur.y } ?? -1
  return (rooms, index)
}

private func computeStates(_ rooms: [MapRoom], _ current: Int) -> [MapNodeState] {
  var states = [MapNodeState](repeating: .far, count: rooms.count)
  for i in rooms.indices {
    let r = rooms[i]
    states[i] = i == current ? .current : (r.seen || (fights(r) && r.clear)) ? .visited : .far
  }
  for i in rooms.indices where states[i] == .far {
    for j in rooms.indices where states[j] != .far && states[j] != .known && adjacent(rooms[i], rooms[j]) {
      states[i] = .known
      break
    }
  }
  return states
}

func floorLabel(_ g: Game) -> String {
  let sector = (SECTORS.firstIndex { $0.palette == g.sector.palette } ?? 0) + 1
  return "PISO \(String(format: "%02d", g.level)) · S\(sector)"
}

/// Vector icon centred on (x, y); `s` is the half-size.
func drawMapIcon(_ c: GraphicsContext, _ kind: MapIconKind, _ x: Double, _ y: Double, _ s: Double, _ color: Color) {
  var lw = max(1.1, s * 0.24)
  let style = { (w: Double) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
  var p = Path()
  func stroke() { c.stroke(p, with: .color(color), style: style(lw)) }
  func fill(_ q: Path) { c.fill(q, with: .color(color)) }
  func m(_ a: Double, _ b: Double) { p.move(to: CGPoint(x: x + a * s, y: y + b * s)) }
  func l(_ a: Double, _ b: Double) { p.addLine(to: CGPoint(x: x + a * s, y: y + b * s)) }
  switch kind {
  case .check:
    m(-0.7, 0); l(-0.15, 0.55); l(0.8, -0.55); stroke()
  case .kind(let k):
    switch k {
    case .start:
      m(-0.55, -0.8); l(0.8, 0); l(-0.55, 0.8); p.closeSubpath(); stroke()
    case .combat:
      fill(circlePath(x, y, s * 0.34))
    case .chest, .vault:
      p.addRect(CGRect(x: x - s * 0.85, y: y - s * 0.55, width: s * 1.7, height: s * 1.15))
      m(-0.85, -0.12); l(0.85, -0.12); stroke()
      if k == .vault { fill(rectPath(x - s * 0.2, y - s * 0.02, s * 0.4, s * 0.42)) }
      else { p = Path(); m(0, -0.12); l(0, 0.2); stroke() }
    case .clinic:
      lw *= 1.35
      m(-0.75, 0); l(0.75, 0); m(0, -0.75); l(0, 0.75); stroke()
    case .rest:
      lw *= 1.35
      m(-0.35, -0.65); l(-0.35, 0.65); m(0.35, -0.65); l(0.35, 0.65); stroke()
    case .boss:
      for i in 0..<6 {
        let a = Double.pi / 6 + Double(i) * Double.pi / 3
        p.lineToOrMove(x + cos(a) * s * 0.95, y + sin(a) * s * 0.95)
      }
      p.closeSubpath(); stroke()
      var eyes = circlePath(x - s * 0.32, y - s * 0.08, s * 0.17)
      eyes.addPath(circlePath(x + s * 0.32, y - s * 0.08, s * 0.17))
      fill(eyes)
      p = Path(); m(-0.22, 0.42); l(0.22, 0.42); stroke()
    case .secret:
      m(-0.9, -0.45); l(0.2, -0.45); m(-0.2, 0); l(0.9, 0); m(-0.7, 0.45); l(0.45, 0.45); stroke()
    case .elite:
      m(-0.85, 0.55); l(-0.85, -0.4); l(-0.42, 0.05); l(0, -0.7); l(0.42, 0.05); l(0.85, -0.4); l(0.85, 0.55)
      p.closeSubpath(); stroke()
    case .miniboss:
      m(-0.75, -0.05); l(0, -0.7); l(0.75, -0.05); m(-0.75, 0.6); l(0, -0.05); l(0.75, 0.6); stroke()
    case .waves:
      m(-0.8, -0.5); l(0.8, -0.5); m(-0.55, 0); l(0.55, 0); m(-0.3, 0.5); l(0.3, 0.5); stroke()
    case .survive:
      p = circlePath(x, y, s * 0.82)
      m(0, -0.5); l(0, 0); l(0.38, 0.2); stroke()
    case .core:
      p = circlePath(x, y, s * 0.82); stroke()
      fill(circlePath(x, y, s * 0.3))
    case .cold:
      for i in 0..<3 {
        let a = Double.pi / 2 + Double(i) * Double.pi / 3, dx = cos(a) * 0.85, dy = sin(a) * 0.85
        m(-dx, -dy); l(dx, dy)
      }
      stroke()
    }
  }
}

private struct NodeStyle { var fill: Color; var stroke: Color; var icon: Color; var alpha: Double; var dash: Bool }
private func nodeStyle(_ r: MapRoom, _ state: MapNodeState, _ accent: Color) -> NodeStyle {
  let color = css(KIND_COLOR[mapKindOf(r)] ?? "#ff6a88")
  switch state {
  case .current: return NodeStyle(fill: accent, stroke: accent, icon: .white, alpha: 1, dash: false)
  case .visited: return NodeStyle(fill: css("#16242e"), stroke: css("#557684"), icon: color, alpha: r.looted ? 0.5 : 1, dash: false)
  case .known: return NodeStyle(fill: css("#0a1118"), stroke: color, icon: color, alpha: 0.95, dash: true)
  case .far: return NodeStyle(fill: css("#0a1016"), stroke: css("#2a3843"), icon: css("#3b4b56"), alpha: 1, dash: false)
  }
}

/// One room cell (shared by the minimap and the full map).
private func drawNode(_ base: GraphicsContext, _ r: MapRoom, _ state: MapNodeState, _ accent: Color,
                      _ cx: Double, _ cy: Double, _ w: Double, _ h: Double, _ iconY: Double, _ iconS: Double, _ lw: Double) {
  let st = nodeStyle(r, state, accent)
  var c = base
  let shape = roundRectPath(cx - w / 2, cy - h / 2, w, h, min(w, h) * 0.24)
  if state == .current {
    c.opacity = 0.28; c.fill(shape, with: .color(st.fill)); c.opacity = 1
  } else { c.fill(shape, with: .color(st.fill)) }
  c.opacity = state == .known ? 0.75 : 1
  c.stroke(shape, with: .color(st.stroke), style: StrokeStyle(lineWidth: state == .current ? lw * 1.5 : lw,
                                                              dash: st.dash ? [lw * 2.2, lw * 1.6] : []))
  c.opacity = 1
  if state == .far { return }
  let cleared = fights(r) && r.clear && state != .current
  var ic = c
  ic.opacity = st.alpha
  if cleared && r.type == "combat" && r.mode == nil { drawMapIcon(ic, .check, cx, iconY, iconS, css(CHECK)) }
  else { drawMapIcon(ic, .kind(mapKindOf(r)), cx, iconY, iconS, cleared ? css("#7f97a3") : st.icon) }
  if cleared && (r.type != "combat" || r.mode != nil) {
    // Small check badge at the top-right corner.
    drawMapIcon(c, .check, cx + w / 2 - iconS * 0.45, cy - h / 2 + iconS * 0.45, iconS * 0.42, css(CHECK))
  }
}

// MARK: - Minimap

private let TOUCH_MAP = (cell: 28.0, maxW: 250.0, maxH: 160.0, pad: 9.0, font: 17.0)

private struct MinimapLayout {
  var minX: Int, minY: Int, cols: Int, rows: Int, cell: Double, innerW: Double, width: Double, height: Double, label: String
}

private func minimapLayout(_ g: Game, _ rooms: [MapRoom]) -> MinimapLayout? {
  guard !rooms.isEmpty else { return nil }
  let T = TOUCH_MAP
  let minX = rooms.map(\.x).min()!, maxX = rooms.map(\.x).max()!
  let minY = rooms.map(\.y).min()!, maxY = rooms.map(\.y).max()!
  let cols = maxX - minX + 1, rows = maxY - minY + 1
  let cell = max(T.cell * 0.6, min(T.cell, T.maxW / Double(cols), T.maxH / Double(rows)))
  let labelH = T.font + 5
  let label = floorLabel(g)
  let labelW = Double(label.count) * T.font * 0.62 + T.font * 2.2
  let innerW = max(Double(cols) * cell, labelW)
  return MinimapLayout(minX: minX, minY: minY, cols: cols, rows: rows, cell: cell, innerW: innerW,
                       width: innerW + T.pad * 2, height: Double(rows) * cell + T.pad * 2 + labelH, label: label)
}

/// Natural size of the minimap box in arena units (≈ points at the whole-room scale); the UI can
/// size its frame with it (aspect ratio) before calling drawMinimap.
func minimapNaturalSize(_ g: Game) -> CGSize {
  guard let l = minimapLayout(g, mapRooms(g).rooms) else { return .zero }
  return CGSize(width: l.width, height: l.height)
}

/// Always-on minimap (touch layout), fitted into `size` and anchored top-right.
func drawMinimap(_ base: GraphicsContext, size: CGSize, game g: Game) {
  let (rooms, current) = mapRooms(g)
  guard let L = minimapLayout(g, rooms), size.width > 0, size.height > 0 else { return }
  let k = min(Double(size.width) / L.width, Double(size.height) / L.height)
  var c = base
  c.translateBy(x: Double(size.width) - L.width * k, y: 0)
  c.scaleBy(x: k, y: k)
  drawMinimapBox(c, g, rooms, current, L, left: 0, top: 0, time: g.time)
}

/// Draws the minimap inside the arena HUD transform at the top-right (as arena.ts does).
func drawMinimapHud(_ c: GraphicsContext, _ g: Game, touch: Bool, time: Double) {
  let (rooms, current) = mapRooms(g)
  guard let L = minimapLayout(g, rooms) else { return }
  let right = HUD_W - 34
  drawMinimapBox(c, g, rooms, current, L, left: right - L.width, top: 14, time: time)
}

private func drawMinimapBox(_ c: GraphicsContext, _ g: Game, _ rooms: [MapRoom], _ current: Int, _ L: MinimapLayout,
                            left: Double, top: Double, time: Double) {
  let T = TOUCH_MAP
  let right = left + L.width, bottom = top + L.height
  let cell = L.cell
  let accent = sectorPalette(g).accent
  let states = computeStates(rooms, current)
  let box = roundRectPath(left, top, right - left, bottom - top, 7)
  c.fill(box, with: .color(Color(.sRGB, red: 5 / 255, green: 9 / 255, blue: 14 / 255, opacity: 0.74)))
  c.stroke(box, with: .color(css("#1e303a")), lineWidth: 1)
  let ox = left + T.pad + (L.innerW - Double(L.cols) * cell) / 2 + cell / 2 - Double(L.minX) * cell
  let oy = top + T.pad + cell / 2 - Double(L.minY) * cell
  // Corridors under the cells.
  let corridor = StrokeStyle(lineWidth: max(1.5, cell * 0.13), lineCap: .round)
  for i in rooms.indices {
    for j in (i + 1)..<max(i + 1, rooms.count) where adjacent(rooms[i], rooms[j]) {
      let a = states[i], b = states[j]
      let col = a != .far && a != .known && b != .far && b != .known ? "#557684" : a == .far && b == .far ? "#1b262e" : "#2f424d"
      c.stroke(linePath(ox + Double(rooms[i].x) * cell, oy + Double(rooms[i].y) * cell,
                        ox + Double(rooms[j].x) * cell, oy + Double(rooms[j].y) * cell), with: .color(css(col)), style: corridor)
    }
  }
  let boxS = cell * 0.68, lw = 1.6, iconS = boxS * 0.3
  for i in rooms.indices where states[i] != .current {
    let x = ox + Double(rooms[i].x) * cell, y = oy + Double(rooms[i].y) * cell
    drawNode(c, rooms[i], states[i], accent, x, y, boxS, boxS, y, iconS, lw)
  }
  if current >= 0 {
    let x = ox + Double(rooms[current].x) * cell, y = oy + Double(rooms[current].y) * cell
    let pulse = (sin(time * 4) + 1) / 2
    let ring = boxS + 4 + pulse * 5
    var rc = c
    rc.opacity = 0.85 - pulse * 0.55
    rc.stroke(roundRectPath(x - ring / 2, y - ring / 2, ring, ring, ring * 0.28), with: .color(accent), lineWidth: lw)
    drawNode(c, rooms[current], .current, accent, x, y, boxS, boxS, y, iconS, lw)
  }
  // Floor label and the small "expand" mark (tapping the map opens the full map).
  let ly = bottom - T.pad * 0.6 - 1
  c.fillRect(left + T.pad, ly - T.font * 0.62, T.font * 0.42, T.font * 0.42, accent)
  fillText(c, L.label, left + T.pad + T.font * 0.75, ly, css("#9bb6c2"), size: T.font, weight: .semibold, align: .left)
  let s = T.font * 0.36, ex = right - T.pad - s, ey = ly - T.font * 0.4, k = s * 0.55
  var p = Path()
  p.moveTo(ex - s, ey - s + k); p.lineTo(ex - s, ey - s); p.lineTo(ex - s + k, ey - s)
  p.moveTo(ex + s - k, ey - s); p.lineTo(ex + s, ey - s); p.lineTo(ex + s, ey - s + k)
  p.moveTo(ex + s, ey + s - k); p.lineTo(ex + s, ey + s); p.lineTo(ex + s - k, ey + s)
  p.moveTo(ex - s + k, ey + s); p.lineTo(ex - s, ey + s); p.lineTo(ex - s, ey + s - k)
  c.stroke(p, with: .color(css("#9bb6c2")), lineWidth: 1.6)
}

// MARK: - Full map

/// The full floor map (pause dialog "mapa") drawn into `size` (the legend is the UI's).
func drawFullMap(_ c: GraphicsContext, size: CGSize, game g: Game) {
  let (rooms, current) = mapRooms(g)
  let w = Double(size.width), h = Double(size.height)
  if rooms.isEmpty || w < 10 || h < 10 { return }
  let states = computeStates(rooms, current)
  let accent = sectorPalette(g).accent
  let minX = rooms.map(\.x).min()!, maxX = rooms.map(\.x).max()!
  let minY = rooms.map(\.y).min()!, maxY = rooms.map(\.y).max()!
  let cols = Double(maxX - minX + 1), rows = Double(maxY - minY + 1), pad = 10.0, topPad = 16.0
  let cell = min((w - pad * 2) / cols, (h - pad - topPad) / rows, 128)
  let ox = (w - cols * cell) / 2 + cell / 2 - Double(minX) * cell
  let oy = topPad + (h - pad - topPad - rows * cell) / 2 + cell / 2 - Double(minY) * cell
  let bw = cell * 0.84, bh = cell * 0.72, lw = cell > 60 ? 1.8 : 1.4
  func at(_ r: MapRoom) -> (Double, Double) { (ox + Double(r.x) * cell, oy + Double(r.y) * cell) }

  // Corridors.
  let corridor = StrokeStyle(lineWidth: max(3, cell * 0.08), lineCap: .round)
  for i in rooms.indices {
    for j in (i + 1)..<max(i + 1, rooms.count) where adjacent(rooms[i], rooms[j]) {
      let a = states[i], b = states[j]
      let ra = rooms[i].route, rb = rooms[j].route
      let col: String
      if let ra, ra == rb, let rc = ROUTE_COLOR[ra] { col = rc + (a == .far || b == .far ? "55" : "aa") }
      else { col = a != .far && a != .known && b != .far && b != .known ? "#557684" : a == .far && b == .far ? "#1d2a33" : "#334753" }
      let (x1, y1) = at(rooms[i]), (x2, y2) = at(rooms[j])
      c.stroke(linePath(x1, y1, x2, y2), with: .color(css(col)), style: corridor)
    }
  }

  let labelFont = max(8, min(13, cell * 0.15))
  let withLabel = bh >= 30
  let iconS = min(bh * (withLabel ? 0.19 : 0.28), 13)
  for i in rooms.indices {
    let r = rooms[i]
    let (x, y) = at(r)
    // The full map is a route planner: rooms on either route, the rest room and the boss are
    // scanned from the start. Rooms off both routes stay hidden.
    let state: MapNodeState = states[i] == .far && (r.route != nil || r.type == "rest" || r.type == "boss") ? .known : states[i]
    if state == .current {
      c.glowing(accent, 14).stroke(roundRectPath(x - bw / 2 - 3, y - bh / 2 - 3, bw + 6, bh + 6, min(bw, bh) * 0.28),
                                   with: .color(accent), lineWidth: 1.5)
    }
    let iconY = withLabel && state != .far ? y - bh * 0.13 : y
    drawNode(c, r, state, accent, x, y, bw, bh, iconY, iconS, lw)
    if let route = r.route, let rc = ROUTE_COLOR[route] {
      var rcx = c
      rcx.opacity = state == .far ? 0.45 : 0.9
      rcx.fillRect(x - bw * 0.3, y + bh / 2 - max(2, bh * 0.06) - 2, bw * 0.6, max(2, bh * 0.06), css(rc))
    }
    if state == .far {
      fillText(c, "?", x, y + 1, css("#4d606c"), size: max(11, min(24, bh * 0.38)), weight: .bold, baseline: .middle)
    } else if withLabel {
      let name = mapKindName(mapKindOf(r))
      var size = labelFont
      let fit = bw - 6, measured = measureText(c, name, size: size, weight: .semibold)
      if measured > fit { size = max(7, size * fit / measured) }
      let col = state == .current ? "#ffffff" : state == .known ? "#b5c6cf" : "#d6e3ea"
      fillText(c, name, x, y + bh * 0.24, css(col), size: size, weight: .semibold, baseline: .middle)
    }
  }

  // "TÚ" tag above the current room, and one tag per route above the route room nearest the start.
  func tag(_ text: String, _ x: Double, _ y: Double, _ color: Color) {
    let size = max(8, min(11, cell * 0.13))
    let tw = measureText(c, text, size: size, weight: .bold) + 8, th = max(12, min(16, cell * 0.18))
    let tx = max(2, min(w - tw - 2, x - tw / 2)), ty = max(1, y - th)
    let shape = roundRectPath(tx, ty, tw, th, 3)
    c.fill(shape, with: .color(css("#05090ee6")))
    c.stroke(shape, with: .color(color), lineWidth: 1)
    fillText(c, text, tx + tw / 2, ty + th / 2 + 0.5, color, size: size, weight: .bold, baseline: .middle)
  }
  let start = rooms.first { $0.type == "start" } ?? (current >= 0 ? rooms[current] : rooms[0])
  for route in ["short", "long"] {
    var best: Int? = nil, dist = Int.max
    for (i, r) in rooms.enumerated() where r.route == route {
      let d = abs(r.x - start.x) + abs(r.y - start.y)
      if d < dist { dist = d; best = i }
    }
    if let best, best != current {
      let (x, y) = at(rooms[best])
      tag(route == "short" ? "RUTA CORTA" : "RUTA LARGA", x, y - bh / 2 - 2, css(ROUTE_COLOR[route]!))
    }
  }
  if current >= 0 {
    let (cx, cy) = at(rooms[current])
    tag("TÚ", cx, cy - bh / 2 - 4, accent)
  }
}

/// Legend icon of the full map: a room kind (`kind`) or a state ("current", "visited", "known",
/// "far", "cleared"), drawn centred in `size` (paintFullMap's map-ico canvases).
func drawMapLegendIcon(_ c: GraphicsContext, size: CGSize, game g: Game, kind: MapKind? = nil, state: String? = nil) {
  let w = Double(size.width), h = Double(size.height)
  if w < 8 || h < 8 { return }
  let accent = sectorPalette(g).accent
  var sample = MapRoom(x: 0, y: 0, type: "combat", mode: nil, route: nil, seen: false, clear: state == "cleared", looted: false)
  let bw = min(w - 4, h * 1.25), bh = h - 4
  if let kind {
    if MODE_NAMES[kind] != nil { sample.type = "combat"; sample.mode = kind.rawValue } else { sample.type = kind.rawValue }
    sample.clear = !fights(sample)
    drawNode(c, sample, .visited, accent, w / 2, h / 2, bw, bh, h / 2, bh * 0.28, 1.2)
    return
  }
  if state == "far" {
    drawNode(c, sample, .far, accent, w / 2, h / 2, bw, bh, h / 2, bh * 0.28, 1.2)
    fillText(c, "?", w / 2, h / 2 + 1, css("#4d606c"), size: bh * 0.6, weight: .bold, baseline: .middle)
    return
  }
  if state == "cleared" { sample.mode = "elite" }
  let st: MapNodeState = state == "cleared" ? .visited : MapNodeState(rawValue: state ?? "visited") ?? .visited
  drawNode(c, sample, st, accent, w / 2, h / 2, bw, bh, h / 2, bh * 0.28, 1.2)
}

/// Engine Room → MapRoom.
func mapRoom(_ r: Room) -> MapRoom {
  MapRoom(x: r.x, y: r.y, type: r.type.rawValue, mode: r.mode?.rawValue, route: r.route?.rawValue,
          seen: r.seen ?? false, clear: r.clear, looted: !r.chests.isEmpty && r.chests.allSatisfy { $0.opened })
}

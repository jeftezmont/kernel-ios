import SwiftUI

// Render helpers shared by every Render/*.swift file: a cached CSS colour parser, canvas-like path
// builders, text drawing with canvas alignment/baselines and a tiny SVG path-data parser (used by
// the pilot cosmetics and the item icons).

// MARK: - Colours

enum RenderColorCache {
  static var table: [String: Color] = [:]
}

/// CSS colour string → Color, cached (the render loop asks for the same few dozen strings every
/// frame; Color(hex:) runs a Scanner). Accepts #hex, "white", "#fff" and hsl()/rgba() strings.
func css(_ s: String) -> Color {
  if let c = RenderColorCache.table[s] { return c }
  let c: Color
  switch s {
  case "white": c = .white
  case "black": c = .black
  default:
    if s.hasPrefix("hsl") { c = parseHsl(s) }
    else if s.hasPrefix("rgba") || s.hasPrefix("rgb") { c = parseRgba(s) }
    else { c = Color(hex: s) }
  }
  RenderColorCache.table[s] = c
  return c
}

private func numbers(_ s: String) -> [Double] {
  var out: [Double] = []
  var cur = ""
  for ch in s {
    if ch.isNumber || ch == "." || ch == "-" { cur.append(ch) } else if !cur.isEmpty { out.append(Double(cur) ?? 0); cur = "" }
  }
  if !cur.isEmpty { out.append(Double(cur) ?? 0) }
  return out
}
private func parseHsl(_ s: String) -> Color {
  let n = numbers(s)
  guard n.count >= 3 else { return .white }
  return hsl(n[0], n[1], n[2], n.count > 3 ? n[3] : 1)
}
private func parseRgba(_ s: String) -> Color {
  let n = numbers(s)
  guard n.count >= 3 else { return .white }
  return Color(.sRGB, red: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, opacity: n.count > 3 ? n[3] : 1)
}

/// CSS hsl(): hue in degrees, saturation and lightness in percent.
func hsl(_ hue: Double, _ saturation: Double, _ lightness: Double, _ alpha: Double = 1) -> Color {
  var h = hue.truncatingRemainder(dividingBy: 360)
  if h < 0 { h += 360 }
  let s = saturation / 100, l = lightness / 100
  let k = { (n: Double) -> Double in (n + h / 30).truncatingRemainder(dividingBy: 12) }
  let a = s * min(l, 1 - l)
  let f = { (n: Double) -> Double in l - a * max(-1, min(k(n) - 3, min(9 - k(n), 1))) }
  return Color(.sRGB, red: f(0), green: f(8), blue: f(4), opacity: alpha)
}

// MARK: - Path builders (canvas semantics)

extension Path {
  /// canvas lineTo: on an empty path it starts the path (moveTo).
  mutating func lineToOrMove(_ x: Double, _ y: Double) {
    if isEmpty { move(to: CGPoint(x: x, y: y)) } else { addLine(to: CGPoint(x: x, y: y)) }
  }
  mutating func moveTo(_ x: Double, _ y: Double) { move(to: CGPoint(x: x, y: y)) }
  mutating func lineTo(_ x: Double, _ y: Double) { lineToOrMove(x, y) }
  /// canvas arc(x, y, r, a, b) (clockwise on screen, from a to b).
  mutating func arc(_ x: Double, _ y: Double, _ r: Double, _ a: Double, _ b: Double, anticlockwise: Bool = false) {
    let start = CGPoint(x: x + cos(a) * r, y: y + sin(a) * r)
    if isEmpty { move(to: start) } else { addLine(to: start) }
    if !anticlockwise && b - a >= TAU {
      addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .radians(a), endAngle: .radians(a + TAU - 0.0001), clockwise: false)
      closeSubpath()
      return
    }
    addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .radians(a), endAngle: .radians(b), clockwise: anticlockwise)
  }
}

func linePath(_ x: Double, _ y: Double, _ X: Double, _ Y: Double) -> Path {
  var p = Path()
  p.move(to: CGPoint(x: x, y: y))
  p.addLine(to: CGPoint(x: X, y: Y))
  return p
}
func circlePath(_ x: Double, _ y: Double, _ r: Double) -> Path {
  Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
func arcPath(_ x: Double, _ y: Double, _ r: Double, _ a: Double, _ b: Double) -> Path {
  var p = Path()
  p.arc(x, y, r, a, b)
  return p
}
/// Regular polygon (closed) centred on (x, y), first vertex at angle `ang`.
func polyPath(_ x: Double, _ y: Double, _ r: Double, _ n: Int, _ ang: Double) -> Path {
  var p = Path()
  for i in 0..<n {
    let a = ang + Double(i) * TAU / Double(n)
    p.lineToOrMove(x + cos(a) * r, y + sin(a) * r)
  }
  p.closeSubpath()
  return p
}
func rectPath(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path {
  Path(CGRect(x: x, y: y, width: w, height: h).standardized)
}

func roundRectPath(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path {
  let rr = max(0, min(r, w / 2, h / 2))
  return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: rr, style: .circular)
}

// MARK: - Context helpers

extension GraphicsContext {
  func strokeLine(_ x: Double, _ y: Double, _ X: Double, _ Y: Double, _ col: Color, _ w: Double = 1, cap: CGLineCap = .butt) {
    stroke(linePath(x, y, X, Y), with: .color(col), style: StrokeStyle(lineWidth: w, lineCap: cap))
  }
  func strokeCircle(_ x: Double, _ y: Double, _ r: Double, _ col: Color, _ w: Double = 1) {
    stroke(circlePath(x, y, r), with: .color(col), lineWidth: w)
  }
  func fillRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ col: Color) {
    fill(rectPath(x, y, w, h), with: .color(col))
  }
  func strokeRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ col: Color, _ lw: Double = 1, dash: [CGFloat] = [], phase: Double = 0) {
    stroke(rectPath(x, y, w, h), with: .color(col), style: StrokeStyle(lineWidth: lw, dash: dash, dashPhase: phase))
  }
  /// Copy with a canvas-like shadow glow. Only used where the web game keeps shadowBlur on touch.
  func glowing(_ color: Color, _ blur: Double) -> GraphicsContext {
    var c = self
    if blur > 0 { c.addFilter(.shadow(color: color, radius: blur / 2)) }
    return c
  }
}

// MARK: - Text

enum TextAlign { case left, center, right }
enum TextBaseline { case alphabetic, middle, top }

func monoFont(_ size: Double, _ weight: Font.Weight = .regular) -> Font {
  .system(size: size, weight: weight, design: .monospaced)
}

/// canvas fillText(s, x, y) with textAlign / textBaseline.
func fillText(_ c: GraphicsContext, _ s: String, _ x: Double, _ y: Double, _ color: Color, size: Double = 14,
              weight: Font.Weight = .regular, align: TextAlign = .center, baseline: TextBaseline = .alphabetic) {
  let r = c.resolve(Text(s).font(monoFont(size, weight)).foregroundColor(color))
  let m = r.measure(in: CGSize(width: 10000, height: 10000))
  var ox = x
  switch align {
  case .left: break
  case .center: ox -= m.width / 2
  case .right: ox -= m.width
  }
  var oy = y
  switch baseline {
  case .alphabetic: oy -= r.firstBaseline(in: m)
  case .middle: oy -= m.height / 2
  case .top: break
  }
  c.draw(r, at: CGPoint(x: ox, y: oy), anchor: .topLeading)
}

func measureText(_ c: GraphicsContext, _ s: String, size: Double, weight: Font.Weight = .regular) -> Double {
  let r = c.resolve(Text(s).font(monoFont(size, weight)))
  return r.measure(in: CGSize(width: 10000, height: 10000)).width
}

// MARK: - SVG path data

enum SVGPathCache {
  static var table: [String: Path] = [:]
}

/// Parses SVG path data (M L H V C S Q T A Z, absolute and relative). Cached by string.
func svgPath(_ d: String) -> Path {
  if let p = SVGPathCache.table[d] { return p }
  var parser = SVGPathParser(d)
  let p = parser.parse()
  SVGPathCache.table[d] = p
  return p
}

private struct SVGPathParser {
  let chars: [Character]
  var i = 0
  init(_ d: String) { chars = Array(d) }

  mutating func skip() {
    while i < chars.count, chars[i] == " " || chars[i] == "," || chars[i] == "\n" || chars[i] == "\t" { i += 1 }
  }
  mutating func number() -> Double? {
    skip()
    guard i < chars.count else { return nil }
    var s = ""
    var seenDot = false, seenExp = false
    if chars[i] == "-" || chars[i] == "+" { s.append(chars[i]); i += 1 }
    while i < chars.count {
      let ch = chars[i]
      if ch.isNumber { s.append(ch); i += 1 }
      else if ch == "." && !seenDot && !seenExp { seenDot = true; s.append(ch); i += 1 }
      else if (ch == "e" || ch == "E") && !seenExp { seenExp = true; s.append(ch); i += 1
        if i < chars.count, chars[i] == "-" || chars[i] == "+" { s.append(chars[i]); i += 1 } }
      else { break }
    }
    return Double(s)
  }
  mutating func flag() -> Double? {
    skip()
    guard i < chars.count else { return nil }
    if chars[i] == "0" || chars[i] == "1" { let v: Double = chars[i] == "1" ? 1 : 0; i += 1; return v }
    return number()
  }
  func peekIsNumber() -> Bool {
    var j = i
    while j < chars.count, chars[j] == " " || chars[j] == "," { j += 1 }
    guard j < chars.count else { return false }
    let ch = chars[j]
    return ch.isNumber || ch == "-" || ch == "." || ch == "+"
  }

  mutating func parse() -> Path {
    var p = Path()
    var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0
    var lastCtrl: CGPoint? = nil
    var lastQ: CGPoint? = nil
    var cmd: Character = "M"
    while true {
      skip()
      if i >= chars.count { break }
      if chars[i].isLetter && chars[i] != "e" && chars[i] != "E" { cmd = chars[i]; i += 1 }
      else if !peekIsNumber() { i += 1; continue }
      let rel = cmd.isLowercase
      let up = Character(cmd.uppercased())
      let bx = rel ? cx : 0, by = rel ? cy : 0
      switch up {
      case "M":
        guard let x = number(), let y = number() else { return p }
        cx = bx + x; cy = by + y; sx = cx; sy = cy
        p.move(to: CGPoint(x: cx, y: cy))
        cmd = rel ? "l" : "L"
        lastCtrl = nil; lastQ = nil
      case "L":
        guard let x = number(), let y = number() else { return p }
        cx = bx + x; cy = by + y
        p.lineToOrMove(cx, cy); lastCtrl = nil; lastQ = nil
      case "H":
        guard let x = number() else { return p }
        cx = bx + x; p.lineToOrMove(cx, cy); lastCtrl = nil; lastQ = nil
      case "V":
        guard let y = number() else { return p }
        cy = (rel ? cy : 0) + y; p.lineToOrMove(cx, cy); lastCtrl = nil; lastQ = nil
      case "C":
        guard let x1 = number(), let y1 = number(), let x2 = number(), let y2 = number(), let x = number(), let y = number() else { return p }
        let c2 = CGPoint(x: bx + x2, y: by + y2)
        p.addCurve(to: CGPoint(x: bx + x, y: by + y), control1: CGPoint(x: bx + x1, y: by + y1), control2: c2)
        cx = bx + x; cy = by + y; lastCtrl = c2; lastQ = nil
      case "S":
        guard let x2 = number(), let y2 = number(), let x = number(), let y = number() else { return p }
        let c1 = lastCtrl.map { CGPoint(x: 2 * cx - $0.x, y: 2 * cy - $0.y) } ?? CGPoint(x: cx, y: cy)
        let c2 = CGPoint(x: bx + x2, y: by + y2)
        p.addCurve(to: CGPoint(x: bx + x, y: by + y), control1: c1, control2: c2)
        cx = bx + x; cy = by + y; lastCtrl = c2; lastQ = nil
      case "Q":
        guard let x1 = number(), let y1 = number(), let x = number(), let y = number() else { return p }
        let q = CGPoint(x: bx + x1, y: by + y1)
        p.addQuadCurve(to: CGPoint(x: bx + x, y: by + y), control: q)
        cx = bx + x; cy = by + y; lastQ = q; lastCtrl = nil
      case "T":
        guard let x = number(), let y = number() else { return p }
        let q = lastQ.map { CGPoint(x: 2 * cx - $0.x, y: 2 * cy - $0.y) } ?? CGPoint(x: cx, y: cy)
        p.addQuadCurve(to: CGPoint(x: bx + x, y: by + y), control: q)
        cx = bx + x; cy = by + y; lastQ = q; lastCtrl = nil
      case "A":
        guard let rx = number(), let ry = number(), let rot = number(), let large = flag(), let sweep = flag(),
              let x = number(), let y = number() else { return p }
        svgArc(&p, cx, cy, rx, ry, rot, large != 0, sweep != 0, bx + x, by + y)
        cx = bx + x; cy = by + y; lastCtrl = nil; lastQ = nil
      case "Z":
        p.closeSubpath(); cx = sx; cy = sy; lastCtrl = nil; lastQ = nil
      default:
        i += 1
      }
    }
    return p
  }
}

/// SVG elliptical arc (endpoint parameterisation) appended as cubic-free arc segments.
private func svgArc(_ p: inout Path, _ x1: Double, _ y1: Double, _ rxIn: Double, _ ryIn: Double, _ rotDeg: Double,
                    _ large: Bool, _ sweep: Bool, _ x2: Double, _ y2: Double) {
  var rx = abs(rxIn), ry = abs(ryIn)
  if rx == 0 || ry == 0 { p.lineToOrMove(x2, y2); return }
  let phi = rotDeg * .pi / 180
  let cosP = cos(phi), sinP = sin(phi)
  let dx = (x1 - x2) / 2, dy = (y1 - y2) / 2
  let x1p = cosP * dx + sinP * dy, y1p = -sinP * dx + cosP * dy
  let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
  if lambda > 1 { rx *= lambda.squareRoot(); ry *= lambda.squareRoot() }
  let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
  let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
  var coef = den == 0 ? 0 : max(0, num / den).squareRoot()
  if large == sweep { coef = -coef }
  let cxp = coef * rx * y1p / ry, cyp = -coef * ry * x1p / rx
  let cx = cosP * cxp - sinP * cyp + (x1 + x2) / 2
  let cy = sinP * cxp + cosP * cyp + (y1 + y2) / 2
  let ang = { (ux: Double, uy: Double, vx: Double, vy: Double) -> Double in atan2(ux * vy - uy * vx, ux * vx + uy * vy) }
  let t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
  var dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
  if !sweep && dt > 0 { dt -= TAU } else if sweep && dt < 0 { dt += TAU }
  let steps = max(4, Int(abs(dt) / (Double.pi / 16)))
  for k in 1...steps {
    let t = t1 + dt * Double(k) / Double(steps)
    let ex = rx * cos(t), ey = ry * sin(t)
    p.lineToOrMove(cosP * ex - sinP * ey + cx, sinP * ex + cosP * ey + cy)
  }
}

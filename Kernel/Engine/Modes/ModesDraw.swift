import SwiftUI

// Canvas 2D state helpers for the Engine/Modes encounters (sector bosses, room modes).
// Canvas keeps lineWidth / globalAlpha / shadow / dash / transform as context state; GraphicsContext
// is a value, so `save()/restore()` becomes "work on a copy", and these helpers take the rest
// explicitly. Battle.swift's `hex`, `circle` and `cssColor` are reused for the shared shapes.

/// `c.save(); c.globalAlpha = a; c.shadowColor = color; c.shadowBlur = blur` → a configured copy.
func mxLayer(_ c: GraphicsContext, alpha: Double = 1, glow: String? = nil, blur: Double = 0) -> GraphicsContext {
  var l = c
  if alpha != 1 { l.opacity = c.opacity * alpha }
  if let glow, blur > 0 { l.addFilter(.shadow(color: cssColor(glow), radius: blur / 2)) }
  return l
}

/// Stroke a path with canvas-like options.
func mxStroke(_ c: inout GraphicsContext, _ path: Path, _ color: String, _ lineWidth: Double = 1,
              dash: [Double] = [], dashOffset: Double = 0, cap: CGLineCap = .butt) {
  c.stroke(path, with: .color(cssColor(color)),
           style: StrokeStyle(lineWidth: lineWidth, lineCap: cap, dash: dash.map { CGFloat($0) }, dashPhase: dashOffset))
}

func mxFill(_ c: inout GraphicsContext, _ path: Path, _ color: String) {
  c.fill(path, with: .color(cssColor(color)))
}

func mxLine(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Path {
  var p = Path()
  p.move(to: CGPoint(x: x0, y: y0))
  p.addLine(to: CGPoint(x: x1, y: y1))
  return p
}

func mxCircle(_ x: Double, _ y: Double, _ r: Double) -> Path {
  Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

func mxRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path {
  Path(CGRect(x: x, y: y, width: w, height: h).standardized)
}

/// Dashed / alpha `circle()` (Battle.swift's helper has no dash offset).
func mxRing(_ c: inout GraphicsContext, _ p: some PointLike, _ radius: Double, _ color: String,
            _ lineWidth: Double = 1, dash: [Double] = [], dashOffset: Double = 0) {
  mxStroke(&c, mxCircle(p.x, p.y, radius), color, lineWidth, dash: dash, dashOffset: dashOffset)
}

/// `c.font = "<size>px IBM Plex Mono"; c.textAlign = "center"; c.fillText(s, x, y)` (alphabetic baseline).
func mxText(_ c: inout GraphicsContext, _ s: String, _ x: Double, _ y: Double, _ color: String, _ size: Double = 12) {
  let r = c.resolve(Text(s).font(.system(size: size, design: .monospaced)).foregroundColor(cssColor(color)))
  let m = r.measure(in: CGSize(width: 10000, height: 10000))
  c.draw(r, at: CGPoint(x: x - m.width / 2, y: y - r.firstBaseline(in: m)), anchor: .topLeading)
}

/// createRadialGradient(x, y, 0, x, y, r) with colour stops (offset, css colour).
func mxRadial(_ x: Double, _ y: Double, _ r: Double, _ stops: [(Double, String)]) -> GraphicsContext.Shading {
  .radialGradient(
    Gradient(stops: stops.map { Gradient.Stop(color: cssColor($0.1), location: $0.0) }),
    center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r)
}

/// createLinearGradient(x0, y0, x1, y1) with colour stops.
func mxLinear(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ stops: [(Double, String)]) -> GraphicsContext.Shading {
  .linearGradient(
    Gradient(stops: stops.map { Gradient.Stop(color: cssColor($0.1), location: $0.0) }),
    startPoint: CGPoint(x: x0, y: y0), endPoint: CGPoint(x: x1, y: y1))
}

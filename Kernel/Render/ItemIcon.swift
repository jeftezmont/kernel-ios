import SwiftUI

// Port of src/render/itemIcon.ts (+ the utility icons of src/render/ripperdoc.ts shopIcon):
// 32×32 stroked line icons for weapons, implants and shop utilities.

private enum IconElement {
  case path(String, color: String? = nil, width: Double? = nil, dx: Double = 0, dy: Double = 0)
  case ellipse(cx: Double, cy: Double, rx: Double, ry: Double, rotate: Double)
  case circle(cx: Double, cy: Double, r: Double)
  case rect(x: Double, y: Double, w: Double, h: Double, rx: Double)
}

private let iconShapes: [[IconElement]] = [
  [.ellipse(cx: 16, cy: 17, rx: 13, ry: 7, rotate: -28), .ellipse(cx: 16, cy: 17, rx: 5, ry: 2.7, rotate: -28), .path("m3 20 6-7m14 7 6-7")],
  [.path("m5 28 7-8m-5-2 8 7m-4-6L27 3q1 8-13 19z")],
  [.path("m3 17 17-10 5 4-17 11zm5 4-1 5 3 1 4-7m4-10 4 4m1-6 4-2m-2 7 5-1")],
  [.path("m2 23 20-18 3 2L7 25zm7 4L28 9l2 2-18 17M12 15l6 6m-3-9 6 6")],
  [.path("M16 3q-9 12-9 17a9 9 0 0 0 18 0q0-5-9-17zm-4 17q0 4 4 5")],
  [.path("m12 4 7 2-3 9-4 2-2 7 6 1-1 3H5l4-14 3-2zm10 4 4 2-4 10-3 1")],
  [.path("m3 24 9-15 6 12 9-16m-6 1 7-2-1 7")],
  [.path("m16 3 11 4-2 13-9 8-9-8L5 7zm-6 12h12m-6-6v12")],
  [.path("M5 5v13a11 11 0 0 0 22 0V5h-6v13a5 5 0 0 1-10 0V5zm0 6h6m10 0h6")],
  [.path("M2 16q14-19 28 0-14 19-28 0z"), .circle(cx: 16, cy: 16, r: 5)],
  [.path("M4 10c2-2 4-2 6 0M4 16c2-2 4-2 6 0M4 22c2-2 4-2 6 0"), .path("M12 22V11a6 6 0 0 1 12 0v14")],
  [.path("M7 22A11 11 0 1 1 26 20"), .path("M10 21A7.5 7.5 0 1 1 23.5 19.5"), .path("M16 16l9 3.4"), .circle(cx: 16, cy: 16, r: 2.2)],
  [.circle(cx: 16, cy: 16, r: 8.5), .path("M16 3v4M16 25v4M3 16h4M25 16h4"), .circle(cx: 16, cy: 16, r: 1.6), .path("M6 6l20 20")],
  [.path("M3 8V3h5M29 8V3h-5M3 24v5h5M29 24v5h-5"),
   .path("M6 8h6M20 8h6M6 24h6M20 24h6M6 8v16M26 8v16M6 16h3.2M22.8 16H26"),
   .path("M16 9.5 22 16 16 22.5 10 16z", color: "#ff347b", width: 1.2, dx: 1.15, dy: -0.5),
   .path("M16 9.5 22 16 16 22.5 10 16z", color: "#00f0ff", width: 1.2, dx: -1.05, dy: 0.55),
   .path("M16 9.5 22 16 16 22.5 10 16z")],
]
private let placeholder: [IconElement] = [
  .rect(x: 8, y: 8, w: 16, h: 16, rx: 2),
  .path("M12 4v4m8-4v4M12 24v4m8-4v4M4 12h4m-4 8h4m16-8h4m-4 8h4"), .path("m16 12 4 4-4 4-4-4z"),
]
private let utilityIcons: [String: [IconElement]] = [
  "repair": [.path("M16 26 6 17c-6-7 3-13 10-6 7-7 16-1 10 6zM7 17h5l2-4 3 8 2-4h6")],
  "emp": [.path("m17 3-9 15h7l-1 11 10-16h-7zM3 9l3 3M26 21l3 3M26 7l3-3M3 25l3-3")],
  "stash": [.path("M4 11 8 6h16l4 5v15H4zM4 13h24M13 12v5h6v-5M10 22h12")],
  "backup": [.path("M7 4h15l3 3v21H7zM11 4v8h10V4M11 28v-9h10v9M3 10v14M29 10v14"), .circle(cx: 16, cy: 15.5, r: 1)],
]

private func iconElements(_ name: String) -> [IconElement] {
  if name == shopNames.repair { return utilityIcons["repair"]! }
  if name == shopNames.emp { return utilityIcons["emp"]! }
  if name == shopNames.stash { return utilityIcons["stash"]! }
  if name == shopNames.backup { return utilityIcons["backup"]! }
  let w = weapons.firstIndex(of: name), m = implants.firstIndex(of: name)
  let index = w ?? (m.map { weapons.count + $0 } ?? -1)
  return index >= 0 && index < iconShapes.count ? iconShapes[index] : placeholder
}

private func elementPath(_ e: IconElement) -> Path {
  switch e {
  case let .path(d, _, _, dx, dy):
    return svgPath(d).applying(CGAffineTransform(translationX: dx, y: dy))
  case let .ellipse(cx, cy, rx, ry, rotate):
    let t = CGAffineTransform(translationX: cx, y: cy).rotated(by: rotate * .pi / 180)
    return Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)).applying(t)
  case let .circle(cx, cy, r):
    return circlePath(cx, cy, r)
  case let .rect(x, y, w, h, rx):
    return roundRectPath(x, y, w, h, rx)
  }
}

/// Draws the icon of a weapon / implant / shop utility (`name` as in the catalog) in a
/// size×size square whose top-left corner is (x, y).
func drawItemIcon(_ c: GraphicsContext, _ name: String, x: Double = 0, y: Double = 0, size: Double, color: Color) {
  var ic = c
  ic.translateBy(x: x, y: y)
  ic.scaleBy(x: size / 32, y: size / 32)
  for e in iconElements(name) {
    var col = color, width = 1.8
    if case let .path(_, override, w, _, _) = e {
      if let override { col = css(override) }
      if let w { width = w }
    }
    ic.stroke(elementPath(e), with: .color(col), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
  }
}

/// SwiftUI view of an item icon (`id` = weapon / implant / utility name).
struct ItemIconView: View {
  let id: String
  var color: Color = Neon.cyan
  var size: CGFloat = 24

  init(id: String, color: Color = Neon.cyan, size: CGFloat = 24) {
    self.id = id; self.color = color; self.size = size
  }

  var body: some View {
    Canvas { c, s in
      drawItemIcon(c, id, size: Double(min(s.width, s.height)), color: color)
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

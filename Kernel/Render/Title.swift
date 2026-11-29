import SwiftUI

// Port of src/render/title.ts — orthographic projection of a fragmented icosahedral core and its
// orbits (animated title / menu background).

private typealias V3 = (Double, Double, Double)

private enum TitleGeometry {
  static let phi = (1 + 5.0.squareRoot()) / 2
  static let verts: [V3] = {
    var v: [V3] = []
    for a in [-1.0, 1.0] {
      for b in [-phi, phi] { v.append((0, a, b)); v.append((a, b, 0)); v.append((b, 0, a)) }
    }
    return v
  }()
  static let faces: [[Int]] = {
    func d(_ a: Int, _ b: Int) -> Double {
      let p = verts[a], q = verts[b]
      return ((p.0 - q.0) * (p.0 - q.0) + (p.1 - q.1) * (p.1 - q.1) + (p.2 - q.2) * (p.2 - q.2)).squareRoot()
    }
    var f: [[Int]] = []
    for i in 0..<12 { for j in (i + 1)..<12 { for k in (j + 1)..<12 {
      if [d(i, j), d(i, k), d(j, k)].allSatisfy({ abs($0 - 2) < 0.01 }) { f.append([i, j, k]) }
    } } }
    return f
  }()
  /// Face centroids (constant).
  static let centers: [V3] = faces.map { f in
    let a = verts[f[0]], b = verts[f[1]], c = verts[f[2]]
    return ((a.0 + b.0 + c.0) / 3, (a.1 + b.1 + c.1) / 3, (a.2 + b.2 + c.2) / 3)
  }
}

private func hash(_ i: Int) -> Double {
  let n = sin(Double(i) * 178.91 + 4.1) * 13845
  return n - floor(n)
}

/// The animated title/menu background.
func renderTitle(_ c: GraphicsContext, size: CGSize, time t: Double) {
  let w = Double(size.width), h = Double(size.height)
  guard w > 0, h > 0 else { return }
  let tau = Double.pi * 2
  c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(css("#080b11")))
  let narrow = w < 620
  let cx = w * (narrow ? 0.56 : 0.715), cy = h * (narrow ? 0.32 : 0.46)
  let r = narrow ? min(w * 0.2, h * 0.2) : min(w * 0.19, h * 0.315)
  c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
    Gradient(stops: [.init(color: css("#3d1742"), location: 0), .init(color: css("#191122"), location: 0.55),
                     .init(color: css("#080b1100"), location: 1)]),
    center: CGPoint(x: cx, y: cy), startRadius: 1, endRadius: r * 1.9))

  // Stars.
  var starsA = Path(), starsB = Path()
  for i in 0..<150 {
    let size = hash(i + 1) * 1.5 + 0.4
    let rect = CGRect(x: hash(i) * w, y: hash(i + 91) * h, width: size, height: size)
    if hash(i + 3) > 0.65 { starsA.addRect(rect) } else { starsB.addRect(rect) }
  }
  c.fill(starsA, with: .color(css("#965c84")))
  c.fill(starsB, with: .color(css("#4a6375")))

  // Suelo en perspectiva y pistas de circuito.
  let horizon = h * 0.71
  var rays = Path()
  for i in -24...24 { rays.move(to: CGPoint(x: cx + Double(i) * 8, y: horizon)); rays.addLine(to: CGPoint(x: cx + Double(i) * w * 0.12, y: h)) }
  c.stroke(rays, with: .color(css("#183340")), lineWidth: 0.7)
  var rows = Path()
  for i in 0..<11 {
    let y = horizon + (h - horizon) * pow(Double(i) / 10, 2)
    rows.move(to: CGPoint(x: 0, y: y)); rows.addLine(to: CGPoint(x: w, y: y))
  }
  c.stroke(rows, with: .color(css("#193340")), lineWidth: 0.7)
  var tracks = Path()
  for i in 0..<31 {
    let x = hash(i + 17) * w, y = hash(i + 33) * h, k = 8 + hash(i + 24) * 28
    tracks.move(to: CGPoint(x: x, y: y)); tracks.addLine(to: CGPoint(x: x + k, y: y))
    tracks.move(to: CGPoint(x: x + k, y: y)); tracks.addLine(to: CGPoint(x: x + k + 7, y: y - 7))
  }
  c.stroke(tracks, with: .color(css("#18303b")), lineWidth: 0.6)

  // Orbit: the arc is built in a rotated + squashed frame, the stroke is in screen space
  // (canvas: path under the transform, stroke after restore), so the line width is not squashed.
  func orbitPath(_ rad: Double, _ tilt: Double, _ roll: Double, _ start: Double, _ end: Double) -> Path {
    let tr = CGAffineTransform(translationX: cx, y: cy).rotated(by: roll).scaledBy(x: 1, y: tilt)
    return arcPath(0, 0, rad, start, end).applying(tr)
  }
  func orbit(_ rad: Double, _ tilt: Double, _ roll: Double, _ start: Double, _ end: Double, _ col: String, _ width: Double) {
    c.stroke(orbitPath(rad, tilt, roll, start, end), with: .color(css(col)), lineWidth: width)
  }
  for j in 0..<4 { orbit(r * (1.28 + Double(j) * 0.08), 0.79, -0.73, 0, tau, "#493449", 0.7) }
  var ticksDim = Path(), ticksHot = Path()
  for i in 0..<102 {
    let a = Double(i) * tau / 102
    let p = orbitPath(r * 1.57, 0.79, -0.73, a, a + 0.018)
    if i % 7 == 0 { ticksHot.addPath(p) } else { ticksDim.addPath(p) }
  }
  c.stroke(ticksDim, with: .color(css("#5f455f")), lineWidth: 1)
  c.stroke(ticksHot, with: .color(css("#ff86a9")), lineWidth: 3)
  orbit(r * 1.56, 0.79, -0.73, 2.7, 3.8, "#ff528f", 2)
  orbit(r * 1.54, 0.79, -0.73, 5, 5.55, "#00d9ed", 2)

  // Core.
  let spin = t * 0.1 + 0.53
  let cs = cos(spin), sn = sin(spin)
  func project(_ v: V3) -> V3 {
    let x = v.0 * cs + v.2 * sn, z = -v.0 * sn + v.2 * cs
    return (cx + (x * 0.967 - v.1 * 0.255) * r * 0.52, cy + (v.1 * 0.967 + x * 0.255 - z * 0.22) * r * 0.52, z)
  }
  var triangles: [(poly: [V3], i: Int, z: Double)] = []
  for (i, f) in TitleGeometry.faces.enumerated() {
    let center = TitleGeometry.centers[i]
    let k = 0.28 + hash(i) * 0.18
    let poly = f.map { j -> V3 in
      let v = TitleGeometry.verts[j]
      return project((v.0 * 0.85 + center.0 * k, v.1 * 0.85 + center.1 * k, v.2 * 0.85 + center.2 * k))
    }
    triangles.append((poly, i, poly[0].2 + poly[1].2 + poly[2].2))
  }
  triangles.sort { $0.z < $1.z }
  func mix(_ a: V3, _ b: V3, _ t: Double) -> CGPoint { CGPoint(x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t) }
  let glow = c.glowing(css("#ff237a"), 9)
  for (p, i, z) in triangles {
    var path = Path()
    path.move(to: CGPoint(x: p[0].0, y: p[0].1))
    path.addLine(to: CGPoint(x: p[1].0, y: p[1].1))
    path.addLine(to: CGPoint(x: p[2].0, y: p[2].1))
    path.closeSubpath()
    let front = z > 0
    c.fill(path, with: .linearGradient(
      Gradient(stops: [.init(color: css(front ? "#ac245c" : "#451638"), location: 0),
                       .init(color: css(front ? "#4a1338" : "#1d1227"), location: 0.45),
                       .init(color: css("#120f20"), location: 1)]),
      startPoint: CGPoint(x: p[0].0, y: p[0].1), endPoint: CGPoint(x: p[2].0, y: p[2].1)))
    (front ? glow : c).stroke(path, with: .color(css(front ? "#ff7bad" : "#b12a68")), lineWidth: front ? 1.8 : 1)
    var hatch = Path()
    for k in 1..<13 {
      hatch.move(to: mix(p[0], p[1], Double(k) / 13)); hatch.addLine(to: mix(p[0], p[2], Double(k) / 13))
    }
    c.stroke(hatch, with: .color(css(i % 2 == 1 ? "#f94e882c" : "#ff78ab38")), lineWidth: 0.8)
    var hatch2 = Path()
    for k in 1..<5 {
      hatch2.move(to: mix(p[1], p[0], Double(k) / 5)); hatch2.addLine(to: mix(p[1], p[2], Double(k) / 5))
    }
    c.stroke(hatch2, with: .color(css("#ff558b43")), lineWidth: 0.7)
  }
  for j in 0..<3 {
    orbit(r * (1.72 - Double(j) * 0.04), 0.23, -0.38, 0.03, 3.08, j == 1 ? "#ffc0d5" : "#ff3986", j == 1 ? 1.6 : 0.8)
  }
  var shards = Path()
  for i in 0..<24 {
    let a = hash(i + 43) * tau + t * 0.03
    let rad = r * (1.04 + 0.33 * hash(i + 69))
    let x = cx + cos(a) * rad, y = cy + sin(a) * rad * 0.88, s = 2 + hash(i + 4) * 6
    shards.move(to: CGPoint(x: x, y: y - s))
    shards.addLine(to: CGPoint(x: x + s * 0.7, y: y + s * 0.4))
    shards.addLine(to: CGPoint(x: x - s, y: y + s))
    shards.closeSubpath()
  }
  c.stroke(shards, with: .color(css("#eb5596")), lineWidth: 0.8)
  let x = cx + r * 0.85, y = cy - r * 1.24
  c.strokeLine(x - r * 0.27, y + 23, x, y, css("#90516b"))
  c.strokeLine(x, y, x + 52, y, css("#90516b"))
  fillText(c, "DAEMON-01", x + 3, y - 7, css("#c584a0"), size: 10, align: .left)
}

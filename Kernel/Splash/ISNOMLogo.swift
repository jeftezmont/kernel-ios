import SwiftUI

// ISNOM wordmark (isnom-v2.svg, viewBox 0 0 1803.81 266), parsed once from its SVG path data.
enum ISNOMLogo {
  static let size = CGSize(width: 1803.81, height: 266)
  static let pathData = "M1303.52 72.92C1246.14 48.2 1224.22 0 1153.94 0C1083.67 0 1061.75 48.2 1004.37 72.92C947.18 97.56 947.18 168.44 1004.37 193.08C1061.75 217.8 1083.67 266 1153.94 266C1224.22 266 1246.14 217.8 1303.52 193.08C1360.71 168.44 1360.71 97.56 1303.52 72.92ZM408.39 199.05C403.31 202.76 402.89 202.98 387.79 203L245.26 203.25C215.47 203.3 199.34 194.02 180.67 194.02C130.95 194.02 129.81 263.49 181.17 263.49C202.82 263.49 224.04 257.57 246.8 257.5L396.82 257C418.48 256.93 437.97 252.49 454.31 237.39C487.5 206.72 486.07 152.3 451.07 123.65C433.32 109.12 411.53 105.25 389.2 105.25L241.17 105.25C226.48 105.25 211.01 102.55 211.01 83.8C211.01 64.54 227.7 62.05 242.62 62L386.13 61.51C404.62 61.44 422.45 69.23 441 69.23C492.11 69.23 490.94 1.82 441.84 1.82C422.63 1.82 404 7.72 384.75 7.75L237.72 8C215.51 8.04 194.06 12.22 176.46 26.66C139.71 56.81 140.11 111.73 176.94 141.62C194.98 156.26 216.82 159.71 239.38 159.75L386.91 160C403.4 160.02 403.91 160.16 407.89 162.56C421.1 170.52 420.25 190.37 408.39 199.05ZM619.96 7.75C589.13 7.75 558.99 26.36 558.99 60.27C558.99 83.47 565.94 111.91 565.94 139.92C565.94 153.24 565.12 166.59 563.35 179.81C561.6 192.9 557.7 206.12 557.7 219.36C557.7 275.8 631.88 274.77 631.88 223.18C631.88 198.79 594.26 86.81 640.73 86.81C650.63 86.81 651.17 86.75 672.81 112.77L769.67 229.32C778.26 239.65 786.33 248.12 798.84 253.67C814.29 260.51 830.5 262.02 847.18 262.02C877.82 262.02 908.13 239.89 908.13 207.25C908.13 168.03 902.94 129.11 906.5 89.85C907.74 76.17 910.93 62.33 910.93 48.61C910.93-4.98 840.7-4.83 840.7 45.69C840.7 69.68 853.19 102.22 853.19 138.66C853.19 159.22 854.01 189.36 825.91 189.36C814.97 189.36 814.22 189.03 797.99 169.62L729.03 87.11C671.94 18.8 660.43 7.75 619.96 7.75ZM1798.45 242.88C1803.78 234.56 1803.81 227.52 1803.81 210.4L1803.81 60.86C1803.81 47.03 1802.01 34.44 1792.52 23.64C1783.66 13.57 1770.91 7.68 1757.46 7.68C1738.84 7.68 1725.09 17.57 1714.36 32.05C1686.79 69.28 1650.73 104.99 1601.31 104.99C1551.88 104.99 1515.83 69.28 1488.26 32.05C1477.53 17.57 1463.78 7.68 1445.15 7.68C1431.71 7.68 1418.95 13.57 1410.1 23.64C1400.61 34.44 1398.81 47.03 1398.81 60.86L1398.81 210.4C1398.81 227.52 1398.84 234.56 1404.17 242.88C1422.12 270.93 1464.8 259.81 1463.65 221.18L1462.07 168.2C1461.51 149.73 1475.76 135.61 1494.48 135.61C1522.32 135.61 1563.31 186.14 1601.31 186.14C1639.31 186.14 1680.3 135.61 1708.14 135.61C1726.86 135.61 1741.11 149.73 1740.55 168.2L1738.97 221.18C1737.82 259.81 1780.49 270.93 1798.45 242.88ZM0 51.86L0 217.38C0 235.29 0.21 239.78 5.43 247.24C18.09 265.35 45.53 265.35 58.19 247.24C63.41 239.78 63.62 235.29 63.62 217.38L63.62 51.86C63.62 33.95 63.41 29.46 58.19 22C45.53 3.89 18.09 3.89 5.43 22C0.21 29.46 0 33.95 0 51.86ZM1154.07 52.95C1197.68 52.95 1239.16 87.82 1239.16 133C1239.16 178.17 1197.68 213.04 1154.07 213.04C1110.45 213.04 1068.97 178.17 1068.97 133C1068.97 87.82 1110.45 52.95 1154.07 52.95Z"

  /// The whole wordmark in its own coordinate space (even-odd fill, like the SVG).
  static let path: Path = SVGPath.parse(pathData)

  /// The wordmark scaled to fit `rect`, centred.
  static func path(fitting rect: CGRect) -> Path {
    let s = min(rect.width / size.width, rect.height / size.height)
    let w = size.width * s, h = size.height * s
    let t = CGAffineTransform(translationX: rect.midX - w / 2, y: rect.midY - h / 2).scaledBy(x: s, y: s)
    return path.applying(t)
  }
}

/// Minimal SVG path-data parser: M/m L/l H/h V/v C/c S/s Q/q A/a Z/z, numbers like "48.61C910.93-4.98".
enum SVGPath {
  static func parse(_ d: String) -> Path {
    var p = Path()
    let chars = Array(d.utf8)
    var i = 0
    var cmd: UInt8 = 0
    var cur = CGPoint.zero, start = CGPoint.zero, lastCtrl: CGPoint? = nil

    func skipSeparators() {
      while i < chars.count, chars[i] == 32 || chars[i] == 44 || chars[i] == 10 || chars[i] == 9 || chars[i] == 13 { i += 1 }
    }
    func number() -> CGFloat? {
      skipSeparators()
      guard i < chars.count else { return nil }
      let begin = i
      if chars[i] == 45 || chars[i] == 43 { i += 1 } // - +
      var seenDot = false, seenDigit = false
      while i < chars.count {
        let c = chars[i]
        if c >= 48 && c <= 57 { seenDigit = true; i += 1 }
        else if c == 46 && !seenDot { seenDot = true; i += 1 }
        else if (c == 101 || c == 69) && seenDigit { // exponent
          i += 1
          if i < chars.count, chars[i] == 45 || chars[i] == 43 { i += 1 }
        } else { break }
      }
      guard seenDigit, let s = String(bytes: chars[begin..<i], encoding: .utf8), let v = Double(s) else { i = begin; return nil }
      return CGFloat(v)
    }
    func flag() -> Bool? {
      skipSeparators()
      guard i < chars.count, chars[i] == 48 || chars[i] == 49 else { return nil }
      defer { i += 1 }
      return chars[i] == 49
    }
    func pt(_ rel: Bool) -> CGPoint? {
      guard let x = number(), let y = number() else { return nil }
      return rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
    }

    while true {
      skipSeparators()
      guard i < chars.count else { break }
      let c = chars[i]
      if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) { cmd = c; i += 1 }
      let rel = cmd >= 97
      switch cmd | 0x20 { // lower-case
      case 109: // m
        guard let q = pt(rel) else { i += 1; continue }
        p.move(to: q); cur = q; start = q; lastCtrl = nil
        cmd = rel ? 108 : 76 // subsequent pairs are lineto
      case 108: // l
        guard let q = pt(rel) else { i += 1; continue }
        p.addLine(to: q); cur = q; lastCtrl = nil
      case 104: // h
        guard let x = number() else { i += 1; continue }
        cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); p.addLine(to: cur); lastCtrl = nil
      case 118: // v
        guard let y = number() else { i += 1; continue }
        cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); p.addLine(to: cur); lastCtrl = nil
      case 99: // c
        guard let c1 = pt(rel), let c2 = pt(rel), let q = pt(rel) else { i += 1; continue }
        p.addCurve(to: q, control1: c1, control2: c2); cur = q; lastCtrl = c2
      case 115: // s
        guard let c2 = pt(rel), let q = pt(rel) else { i += 1; continue }
        let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
        p.addCurve(to: q, control1: c1, control2: c2); cur = q; lastCtrl = c2
      case 113: // q
        guard let c1 = pt(rel), let q = pt(rel) else { i += 1; continue }
        p.addQuadCurve(to: q, control: c1); cur = q; lastCtrl = nil
      case 97: // a
        guard let rx = number(), let ry = number(), let rot = number(), let large = flag(), let sweep = flag(),
              let q = pt(rel) else { i += 1; continue }
        addArc(&p, from: cur, to: q, rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep)
        cur = q; lastCtrl = nil
      case 122: // z
        p.closeSubpath(); cur = start; lastCtrl = nil
      default:
        i += 1
      }
    }
    return p
  }
}

extension SVGPath {
  /// SVG elliptical arc (endpoint form) appended as cubic Béziers (SVG spec, appendix F.6).
  static func addArc(_ path: inout Path, from p0: CGPoint, to p1: CGPoint, rx rxIn: CGFloat, ry ryIn: CGFloat,
                     rotation: CGFloat, large: Bool, sweep: Bool) {
    var rx = abs(rxIn), ry = abs(ryIn)
    if rx == 0 || ry == 0 || p0 == p1 { path.addLine(to: p1); return }
    let phi = rotation * .pi / 180, cosP = cos(phi), sinP = sin(phi)
    let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
    let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
    let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
    if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
    let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
    var coef = sqrt(max(0, num / den))
    if large == sweep { coef = -coef }
    let cx1 = coef * rx * y1 / ry, cy1 = -coef * ry * x1 / rx
    let cx = cosP * cx1 - sinP * cy1 + (p0.x + p1.x) / 2
    let cy = sinP * cx1 + cosP * cy1 + (p0.y + p1.y) / 2
    func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
      let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
      return a
    }
    let theta1 = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
    var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
    if !sweep && delta > 0 { delta -= 2 * .pi }
    if sweep && delta < 0 { delta += 2 * .pi }
    let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
    let step = delta / CGFloat(segments)
    let k = 4 / 3 * tan(step / 4)
    func point(_ t: CGFloat) -> (CGPoint, CGPoint) {
      let cosT = cos(t), sinT = sin(t)
      let pt = CGPoint(x: cx + rx * cosP * cosT - ry * sinP * sinT, y: cy + rx * sinP * cosT + ry * cosP * sinT)
      let d = CGPoint(x: -rx * cosP * sinT - ry * sinP * cosT, y: -rx * sinP * sinT + ry * cosP * cosT)
      return (pt, d)
    }
    var t = theta1
    for _ in 0..<segments {
      let (a, da) = point(t), (b, db) = point(t + step)
      path.addCurve(to: b, control1: CGPoint(x: a.x + k * da.x, y: a.y + k * da.y),
                    control2: CGPoint(x: b.x - k * db.x, y: b.y - k * db.y))
      t += step
    }
  }
}

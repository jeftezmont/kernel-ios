import SwiftUI

// Port of src/render/prisma-vfx.ts — Disco Prisma skin and Mod Prisma bounce visuals.

struct PrismaOptions {
  var intense = false
  var tactile = false
  var disc = false
  var time: Double = 0
  var colorIndex: Int? = nil
}

enum PRISMA {
  static let red = "#ff3b3b"
  static let blue = "#3b8bff"
  static let yellow = "#ffd23b"
  static let colors = ["#ff3b3b", "#3b8bff", "#ffd23b"]
}

private func ribbonRainbow(_ base: GraphicsContext, _ pts: [Point], _ time: Double, _ width: Double, _ intense: Bool) {
  if pts.count < 2 { return }
  var c = base
  c.blendMode = .plusLighter
  let layers = intense ? 2 : 1
  for layer in 0..<layers {
    let wobble = intense && layer == 0 ? 1.8 : 0
    for i in 0..<(pts.count - 1) {
      let a = Double(i + 1) / Double(pts.count)
      let hue = (time * 140 + Double(i) * 22).truncatingRemainder(dividingBy: 360)
      c.opacity = a * (intense ? 0.95 : 0.8)
      c.stroke(linePath(pts[i].x, pts[i].y + wobble, pts[i + 1].x, pts[i + 1].y + wobble),
               with: .color(hsl(hue, 100, intense ? 62 : 56)),
               style: StrokeStyle(lineWidth: width * a * (layer == 0 && intense ? 1.35 : 1), lineCap: .round, lineJoin: .round))
    }
  }
}

/// Skin Disco Prisma: el disco y su estela recorren el arcoíris.
func drawDiscoPrisma(_ base: GraphicsContext, _ shot: Point, _ trail: [Point]?, _ time: Double, _ opts: PrismaOptions = PrismaOptions()) {
  let intense = opts.intense
  let pts = (trail?.isEmpty == false) ? trail! + [shot] : [shot]
  ribbonRainbow(base, pts, time, intense ? 13 : 6.5, intense)
  let hue = (time * 140).truncatingRemainder(dividingBy: 360)
  let col = opts.colorIndex.map { css(PRISMA.colors[(($0 % 3) + 3) % 3]) } ?? hsl(hue, 100, 58)
  var c = base
  c.blendMode = .plusLighter
  c.translateBy(x: shot.x, y: shot.y)
  c.stroke(circlePath(0, 0, intense ? 13 : 12), with: .color(col), lineWidth: intense ? 4.2 : 3.2)
  // Aro interior con un matiz desplazado, para que se lea el prisma al girar.
  c.rotate(by: .radians(time * 13))
  for i in 0..<3 {
    let a = Double(i) * TAU / 3
    c.stroke(linePath(cos(a) * 4, sin(a) * 4, cos(a) * 11, sin(a) * 11),
             with: .color(hsl(hue + Double(i) * 40, 100, 64)), lineWidth: intense ? 2.4 : 2)
  }
  c.stroke(circlePath(0, 0, intense ? 6 : 5), with: .color(.white), lineWidth: 1.2)
  if intense {
    c.opacity = base.opacity * 0.45
    c.stroke(circlePath(1.6, -1.2, 13), with: .color(hsl(hue + 180, 100, 70)), lineWidth: 1.4)
  }
}

/// Rebote del Mod Prisma: el disco toma rojo / azul / amarillo y suelta un estallido del color nuevo.
func drawModPrismaBounce(_ base: GraphicsContext, _ x: Double, _ y: Double, _ colorIndex: Int, _ burstAge: Double, _ opts: PrismaOptions = PrismaOptions()) {
  let col = css(PRISMA.colors[((colorIndex % 3) + 3) % 3])
  let intense = opts.intense
  let age = max(0, min(1, burstAge))
  let fade = 1 - age
  if opts.disc {
    var c = base
    c.blendMode = .plusLighter
    c.translateBy(x: x, y: y)
    c.stroke(circlePath(0, 0, 12), with: .color(col), lineWidth: 3.2)
    c.rotate(by: .radians(opts.time * 13))
    for i in 0..<3 {
      let a = Double(i) * TAU / 3
      c.stroke(linePath(cos(a) * 4, sin(a) * 4, cos(a) * 11, sin(a) * 11), with: .color(col), lineWidth: 2)
    }
    c.stroke(circlePath(0, 0, 5), with: .color(.white), lineWidth: 1.2)
  }
  var c = base
  c.blendMode = .plusLighter
  c.translateBy(x: x, y: y)
  let radius = (intense ? 28 : 20) + age * (intense ? 36 : 24)
  c.opacity = fade * 0.9
  c.stroke(circlePath(0, 0, radius), with: .color(col), lineWidth: max(1.2, (intense ? 5 : 3.2) * fade))
  // Destello interior
  c.opacity = fade * 0.55
  c.stroke(circlePath(0, 0, radius * 0.45), with: .color(col), lineWidth: 1.2)
  let sparks = intense ? 14 : 10
  c.opacity = fade
  for i in 0..<sparks {
    let a = Double(i) * TAU / Double(sparks) + age * 0.6
    let reach = radius + 6 + Double(i % 3) * 5
    let inner = radius * 0.35
    c.stroke(linePath(cos(a) * inner, sin(a) * inner, cos(a) * reach, sin(a) * reach),
             with: .color(i % 2 == 1 ? .white : col), lineWidth: i % 2 == 1 ? 1 : 1.8)
  }
}

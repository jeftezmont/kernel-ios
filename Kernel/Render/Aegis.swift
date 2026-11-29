import SwiftUI

// Port of src/render/aegis.ts — the three-segment frontal shield of the Aegis enemy.

func drawAegisShield(_ base: GraphicsContext, _ f: Foe, _ time: Double, _ touch: Bool) {
  if f.shield <= 0 { return }
  let tuning = AEGIS_SHIELD
  let segments = Int(tuning.segments)
  let remaining = Int(ceil(Double(f.shield) / Double(f.shieldMax) * Double(segments)))
  let active = Array([1, 0, 2].prefix(max(0, remaining)))
  let blink = Int(floor(time * tuning.blinkHz * 2)) % 2 == 1
  let color = f.shieldFlash > 0 ? Color.white : remaining == 1 && blink ? css("#ff347b") : css("#00f0ff")
  let arcWidth = 2 * tuning.halfArc / Double(segments)
  let halfGap = tuning.gap / (2 * tuning.radius)
  var c = base
  for index in 0..<segments {
    let intact = active.contains(index)
    let start = f.angle - tuning.halfArc + Double(index) * arcWidth + halfGap
    c.opacity = intact ? 1 : tuning.ghostAlpha
    c.stroke(arcPath(f.x, f.y, tuning.radius, start, start + arcWidth - 2 * halfGap),
             with: .color(intact ? color : css("#00f0ff")), lineWidth: intact ? 3 : 1)
  }
  c.opacity = 1
  let crackColor = f.shieldFlash > 0 ? Color.white : css("#cdfbff")
  for crack in f.shieldCracks {
    let a = f.angle + crack.angle
    let direction: Double = crack.variation < 0.5 ? -1 : 1
    let radii = [tuning.radius + 4, tuning.radius + 1, tuning.radius - 1, tuning.radius - 5]
    let angles = [a - direction * 0.1, a + direction * 0.06, a - direction * 0.04, a + direction * 0.1]
    var p = Path()
    for i in 0..<4 { p.lineToOrMove(f.x + cos(angles[i]) * radii[i], f.y + sin(angles[i]) * radii[i]) }
    c.stroke(p, with: .color(crackColor), lineWidth: 1)
  }
}

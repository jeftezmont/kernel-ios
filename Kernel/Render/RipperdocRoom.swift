import SwiftUI

// Port of drawRipperdocRoom (src/render/ripperdoc.ts): the clinic room art (sign, shelves with
// the stock icons, hooded ripperdoc, counter, touch prompt and speech bubble). The dialog itself
// is the UI's. Speech lines are set with ripperdocGreeting / ripperdocGoodbye.

private let greetings = [
  "¿Qué te instalo hoy, choomba?",
  "Acércate. El calibrador está listo.",
  "Tengo piezas frescas del subsuelo.",
]

enum RipperdocSpeech {
  static var line = ""
  static var until: Double = -1
}

@discardableResult
func ripperdocGreeting(_ game: Game) -> String {
  let line = greetings.randomElement()!
  RipperdocSpeech.line = line
  RipperdocSpeech.until = game.time + 2.8
  return line
}
@discardableResult
func ripperdocGoodbye(_ game: Game) -> String {
  let line = "Cuídate ahí fuera, choomba."
  RipperdocSpeech.line = line
  RipperdocSpeech.until = game.time + 2.8
  return line
}

private let hoodPath = "M-41 56L-36 28L-21 14L-23 -11L-12 -30L9 -33L25 -17L28 14L39 31L43 56Z"
private let maskPath = "M-13 -6L5 -17L19 -9L16 13L4 22L-11 13Z"

func drawRipperdocRoom(_ c: GraphicsContext, _ game: Game) {
  let x = W / 2, y = SHOP_TUNING.npcY, counter = RIPPERDOC_COUNTER
  let warm = css("#ffaa62"), cyan = css("#54faff")
  c.fill(rectPath(12, 12, W - 24, H - 24), with: .radialGradient(
    Gradient(stops: [.init(color: css("#ff965c36"), location: 0), .init(color: css("#a8445850"), location: 0.45),
                     .init(color: css("#a8445800"), location: 1)]),
    center: CGPoint(x: x, y: y + 32), startRadius: 20, endRadius: rs(340)))

  // Furniture keeps its size; its place in the room scales with ROOM_SCALE (web: sign top at 57).
  let signTop = rs(57)
  c.strokeRect(x - 140, signTop, 280, 49, css("#684660"), 2)
  c.fillRect(x - 139, signTop + 1, 278, 47, css("#151327"))
  fillText(c.glowing(warm, 16), "R I P P E R D O C", x, signTop + 33, warm, size: 25, weight: .bold)

  let stock = game.stock
  for i in stock.indices {
    let slotX = x + (Double(i) - Double(stock.count - 1) / 2) * 72
    let sold = game.sold.contains(i)
    let color = sold ? css("#4f424b") : css(["#bdff6d", "#55f5ff", "#ff70b2"][i % 3])
    let side = x + (i % 2 == 1 ? rs(204) : -rs(204))
    let level = y - 43 + floor(Double(i) / 2) * 53
    c.fillRect(side - 52, level, 104, 46, css("#17151fee"))
    c.strokeRect(side - 52, level, 104, 46, css("#795364"), 2)
    (sold ? c : c.glowing(color, 10)).strokeLine(side - 43, level + 41, side + 43, level + 41, color, 2)
    drawItemIcon(c, stock[i], x: side - 15, y: level + 3, size: 30, color: color)
    drawItemIcon(c, stock[i], x: slotX - 13, y: counter.y + counter.h + 13, size: 26, color: color)
  }

  var npc = c
  npc.translateBy(x: x, y: y + sin(game.time * 2.7) * 2)
  let hood = svgPath(hoodPath)
  npc.fill(hood, with: .color(css("#171724")))
  npc.stroke(hood, with: .color(css("#b5678b")), lineWidth: 2)
  npc.stroke(svgPath(maskPath), with: .color(css("#4d6280")), lineWidth: 2)
  var cables = Path()
  cables.moveTo(-25, 25); cables.lineTo(-7, 40); cables.lineTo(0, 57)
  cables.moveTo(26, 23); cables.lineTo(12, 42); cables.lineTo(7, 57)
  npc.stroke(cables, with: .color(css("#8db2b8")), lineWidth: 2)
  let blink = game.time.truncatingRemainder(dividingBy: 4.3) > 4.16
  npc.glowing(cyan, 11).fillRect(2, -7, 11, blink ? 1 : 5, cyan)

  c.fillRect(counter.x, counter.y + 10, counter.w, counter.h - 10, css("#281d2e"))
  c.strokeRect(counter.x, counter.y + 10, counter.w, counter.h - 10, css("#a75d72"), 2)
  var top = Path()
  top.moveTo(counter.x - 12, counter.y + 10); top.lineTo(counter.x + 1, counter.y - 3)
  top.lineTo(counter.x + counter.w - 1, counter.y - 3); top.lineTo(counter.x + counter.w + 12, counter.y + 10)
  top.closeSubpath()
  c.fill(top, with: .color(css("#442b3a")))
  c.glowing(warm, 8).stroke(top, with: .color(warm), lineWidth: 2)
  c.strokeRect(counter.x + 15, counter.y + 21, counter.w - 30, counter.h - 29, css("#744557"), 2)
  for led in 0..<3 { c.fillRect(counter.x + 25 + Double(led) * 8, counter.y + 28, 4, 4, warm) }
  c.fillRect(counter.x + counter.w - 50, counter.y + 28, 24, 3, cyan)

  if nearRipperdoc(game) {
    fillText(c, "USAR · Hablar", x, counter.y + counter.h + 65, warm, size: 15, weight: .bold)
  }
  if game.time < RipperdocSpeech.until && !RipperdocSpeech.line.isEmpty {
    let line = RipperdocSpeech.line
    let width = measureText(c, line, size: 14) + 24, left = x + 38, topY = y - 27
    c.fillRect(left, topY, width, 30, css("#121520"))
    c.strokeRect(left, topY, width, 30, warm, 1)
    var tail = Path()
    tail.moveTo(left, topY + 18); tail.lineTo(left - 9, topY + 27); tail.lineTo(left, topY + 24)
    c.stroke(tail, with: .color(warm), lineWidth: 1)
    fillText(c, line, left + width / 2, topY + 20, css("#ffe0bf"), size: 14)
  }
}

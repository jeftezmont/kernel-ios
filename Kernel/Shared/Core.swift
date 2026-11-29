import SwiftUI

// Shared foundation for the Swift port of KERNEL (web version: jeftezmont/kernel).
// Every module (Engine, Render, UI) uses these; nobody else redefines them.

/// iOS rooms are this much bigger than the web game's 1080×600 (more floor to move and dodge on a
/// phone, where the camera follows the player at a fixed zoom). Room *layout* (cover, spawn rings,
/// furniture, encounter anchors) scales with it; gameplay sizes (radii, speeds, ranges) do not.
let ROOM_SCALE: Double = 1.35
/// Logical arena size: the web game's 1080×600 (src/data/catalog.ts) times ROOM_SCALE.
let W: Double = 1080 * ROOM_SCALE
let H: Double = 600 * ROOM_SCALE
/// The web game's room size, still used as the HUD canvas (boss bar, notices) so on-screen text
/// keeps its size when the room grows.
let HUD_W: Double = 1080
let HUD_H: Double = 600
/// A web-game room coordinate or arena-spanning distance (1080×600 space) scaled to the iOS room.
@inline(__always) func rs(_ v: Double) -> Double { v * ROOM_SCALE }
let TAU: Double = .pi * 2

/// Math.random() equivalent: uniform in 0..<1.
@inline(__always) func rnd() -> Double { Double.random(in: 0..<1) }

@inline(__always) func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }

/// src/game/battle.ts `Point`.
struct Point: Equatable, Hashable {
  var x: Double
  var y: Double
  init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
  init(x: Double, y: Double) { self.x = x; self.y = y }
  var cg: CGPoint { CGPoint(x: x, y: y) }
}

extension Color {
  /// CSS-style hex: #rgb, #rgba, #rrggbb or #rrggbbaa (the web code's colour strings).
  init(hex: String) {
    var s = hex.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") { s.removeFirst() }
    if s.count == 3 || s.count == 4 { s = s.map { "\($0)\($0)" }.joined() }
    var v: UInt64 = 0
    Scanner(string: s).scanHexInt64(&v)
    let r, g, b, a: Double
    if s.count == 8 {
      r = Double((v >> 24) & 0xff) / 255; g = Double((v >> 16) & 0xff) / 255
      b = Double((v >> 8) & 0xff) / 255; a = Double(v & 0xff) / 255
    } else {
      r = Double((v >> 16) & 0xff) / 255; g = Double((v >> 8) & 0xff) / 255
      b = Double(v & 0xff) / 255; a = 1
    }
    self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
  }
}

/// Brand neon colours shared by splash, menus and HUD.
enum Neon {
  static let cyan = Color(hex: "#41fce5")
  static let pink = Color(hex: "#ff537f")
  static let lime = Color(hex: "#a8ff35")
  static let amber = Color(hex: "#ffcf5c")
  static let ink = Color(hex: "#dff6ff")
  static let dim = Color(hex: "#9fb4c2")
  static let bg = Color(hex: "#05070b")
  static let panel = Color(hex: "#0a121b")
  static let edge = Color(hex: "#2b4656")
}

import Foundation

// Port of src/game/autoAim.ts. Prompt 21 · Touch auto-aim: the game aims at the nearest visible
// enemy and fires on its own. Dragging the right pad still overrides aim while held.

/// How close an enemy must be before auto-fire starts, per weapon (disc, katana, shotgun, rail).
private let FIRE_RANGE: [Double] = [620, 260, 380, 720]
/// Rootkits are invisible beyond this distance unless the Córnea táctica is installed.
private let ROOTKIT_REVEAL: Double = 180
/// Keep the current target unless another one is clearly closer, so the aim doesn't flicker.
private let STICKY: Double = 1.25

private var currentAutoAim: Int? = nil

private func targetable(_ g: Game, _ f: Foe) -> Bool {
  if f.hp <= 0 || f.spawn > 0 { return false }
  if f.k == .rootkit && !g.mods.contains(IMPLANT.cornea) && distance(f, g.p) > ROOTKIT_REVEAL { return false }
  return true
}

func autoAimTarget(_ g: Game) -> Foe? {
  var best: Foe?, bestD = Double.infinity, kept: Foe?, keptD = Double.infinity
  for f in g.foes {
    if !targetable(g, f) { continue }
    let d = distance(f, g.p)
    if d < bestD { best = f; bestD = d }
    if f.id == currentAutoAim { kept = f; keptD = d }
  }
  let pick = kept != nil && keptD <= bestD * STICKY ? kept : best
  currentAutoAim = pick?.id
  return pick
}

func autoAimInRange(_ g: Game, _ f: Foe) -> Bool {
  distance(f, g.p) <= (g.weapon >= 0 && g.weapon < FIRE_RANGE.count ? FIRE_RANGE[g.weapon] : 600)
}

func resetAutoAim() {
  currentAutoAim = nil
}

private let AUTO_AIM_KEY = "kernel-auto-aim"
func readAutoAim() -> Bool {
  // Prompt 23: off by default (it does the work for you); turn it on in the pause menu.
  UserDefaults.standard.string(forKey: AUTO_AIM_KEY) == "on"
}
func writeAutoAim(_ on: Bool) {
  UserDefaults.standard.set(on ? "on" : "off", forKey: AUTO_AIM_KEY)
}

/// Prompt 26 · Aim assist (separate from auto-fire). On by default on touch.
/// The nearest enemy within `cone` radians of a direction, preferring small angle then distance.
func coneTarget(_ g: Game, _ angle: Double, _ cone: Double = 0.6) -> Foe? {
  var best: Foe?, bestScore = Double.infinity
  for f in g.foes {
    if !targetable(g, f) { continue }
    let a = atan2(f.y - g.p.y, f.x - g.p.x)
    let diff = abs(atan2(sin(a - angle), cos(a - angle)))
    if diff > cone { continue }
    let score = diff * 400 + distance(f, g.p)
    if score < bestScore { best = f; bestScore = score }
  }
  return best
}

private let ASSIST_KEY = "kernel-aim-assist"
func readAimAssist() -> Bool {
  UserDefaults.standard.string(forKey: ASSIST_KEY) != "off"
}
func writeAimAssist(_ on: Bool) {
  UserDefaults.standard.set(on ? "on" : "off", forKey: ASSIST_KEY)
}

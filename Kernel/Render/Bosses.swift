import SwiftUI

// Encounter drawing (sector bosses, proxy, room modes). The draw hooks live on each Engine
// `Encounter` (drawBack / drawFoe / drawFront closures) because they read the encounter's private
// state (attached leeches, frost rays, teleport nodes, wave timers…); arena.ts calls them in the
// same order as the web game: back layer under the foes, per-foe override, front layer over fx.

func drawEncountersBack(_ c: GraphicsContext, _ g: Game, _ touch: Bool) {
  for encounter in g.encounters {
    guard let draw = encounter.drawBack else { continue }
    var layer = c
    draw(&layer, g, touch)
  }
}

/// true when an encounter drew this foe (the default foe drawing is then skipped).
func drawEncounterFoe(_ c: GraphicsContext, _ g: Game, _ f: Foe, _ touch: Bool) -> Bool {
  for encounter in g.encounters {
    guard let draw = encounter.drawFoe else { continue }
    var layer = c
    if draw(&layer, g, f, touch) { return true }
  }
  return false
}

func drawEncountersFront(_ c: GraphicsContext, _ g: Game, _ touch: Bool) {
  for encounter in g.encounters {
    guard let draw = encounter.drawFront else { continue }
    var layer = c
    draw(&layer, g, touch)
  }
}

/// iOS: encounter overlays in the HUD transform (room objectives), drawn over the arena so they stay
/// on screen while the camera follows the player.
func drawEncountersHud(_ hud: GraphicsContext, _ g: Game, _ touch: Bool) {
  for encounter in g.encounters {
    guard let draw = encounter.drawHud else { continue }
    var layer = hud
    draw(&layer, g, touch)
  }
}

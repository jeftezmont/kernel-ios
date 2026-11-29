import Foundation

// Port of src/game/floorEvents.ts
// Prompt 37 · Floor events: rolling, neutral-filling and describing them, plus combineMods().

/// Fill every key with its neutral value so callers can just multiply / add / test.
/// (RunMods fields already default to neutral, so this only unwraps the optional.)
func fillMods(_ mods: RunMods?) -> RunMods {
  mods ?? NEUTRAL_MODS
}

/// Roll the event for a floor. Floor 1 never has one; otherwise ~35 % "sin evento".
/// Never repeats the previous floor's event; weights by sector palette.
func rollFloorEvent(_ level: Int, _ random: () -> Double = rnd, _ previousId: String? = nil) -> FloorEvent? {
  if level < FLOOR_EVENT_TUNING.firstFloor { return nil }
  if random() < FLOOR_EVENT_TUNING.noneChance { return nil }
  let palette = sectorAt(level).palette
  let pool = FLOOR_EVENTS
    .filter { $0.id != previousId }
    .map { (event: $0, w: ($0.weight ?? 1) * ($0.sectorWeight?[palette] ?? 1)) }
    .filter { $0.w > 0 }
  let total = pool.reduce(0) { $0 + $1.w }
  if pool.isEmpty || total <= 0 { return nil }
  var roll = random() * total
  for entry in pool {
    roll -= entry.w
    if roll < 0 { return entry.event }
  }
  return pool[pool.count - 1].event
}

/// Neutral-filled mods of an event (nil = all neutral).
func eventMods(_ event: FloorEvent?) -> RunMods {
  fillMods(event?.mods)
}

/// Look an event up by id (e.g. after loading a save).
func floorEventById(_ id: String?) -> FloorEvent? {
  FLOOR_EVENTS.first { $0.id == id }
}

struct EventDescription {
  let title: String
  let line: String
  let chips: [String]
}

/// Strings for the floor-start announcement and the HUD/map.
func describeEvent(_ event: FloorEvent?) -> EventDescription {
  guard let event else { return EventDescription(title: NO_EVENT.title, line: NO_EVENT.line, chips: []) }
  return EventDescription(title: "EVENTO · " + event.name.uppercased(), line: event.line, chips: event.chips)
}

/// Combine two filled mod sets: multipliers multiply, deltas add, booleans OR.
func combineMods(_ a: RunMods, _ b: RunMods) -> RunMods {
  var out = NEUTRAL_MODS
  for key in RunModsKey.allCases {
    switch MOD_KIND[key]! {
    case .mul:
      let path = RunMods.numberKeys[key]!
      out[keyPath: path] = a[keyPath: path] * b[keyPath: path]
    case .add:
      let path = RunMods.numberKeys[key]!
      out[keyPath: path] = a[keyPath: path] + b[keyPath: path]
    case .or:
      let path = RunMods.flagKeys[key]!
      out[keyPath: path] = a[keyPath: path] || b[keyPath: path]
    }
  }
  return out
}

import Foundation

// Port of src/data/floorEvents.ts
// Prompt 37 · Floor events and the shared run-modifier vocabulary.
// One random event per floor (from floor 2 on), each a small twist with a clear upside and downside.
// Everything here is plain data: the sim only reads numbers and booleans from `RunMods`.
//
// Swift note: in TS every key is optional and `Required<RunMods>` is the neutral-filled form.
// Here every field defaults to its neutral value (NEUTRAL_MODS), so `RunMods` is already the
// "Required" shape: a key the TS data leaves out is simply neutral. Combining (multiply / add / OR)
// with a neutral value is a no-op, so the TS semantics are preserved exactly.

/// The full set of knobs the sim understands. Floor events use a subset (FloorEventMods); endless
/// modifiers use all of them. Missing = neutral (see NEUTRAL_MODS).
struct RunMods: Equatable, Codable {
  /// Ripperdoc prices (stock, Mk upgrades, reroll, stash, backup). Multiplier.
  var shopPrice: Double = 1
  /// Credits dropped per kill. Multiplier.
  var creditGain: Double = 1
  /// Mobs per normal combat room (still capped by MAX_ROOM_MOBS). Multiplier on scaleGroup's `extra`.
  var mobCount: Double = 1
  /// HP of non-boss enemies. Multiplier.
  var enemyHp: Double = 1
  /// Base movement speed of non-boss enemies. Multiplier.
  var enemySpeed: Double = 1
  /// Heat gained per kill. Multiplier.
  var heatGain: Double = 1
  /// Passive cooling (°C/s when idle). Multiplier.
  var coolingRate: Double = 1
  /// Fragments from rooms, chests and bosses. Multiplier (rounded, never below the base when ≥ 1).
  var fragmentGain: Double = 1
  /// Chance that a normal kill drops an orb. Multiplier.
  var orbChance: Double = 1
  /// Force a vault room on the floor.
  var extraVault: Bool = false
  /// Every combat room uses the dark-room rule (player light radius, enemy shots always visible).
  var darkRooms: Bool = false
  /// First Ripperdoc reroll of the floor is free.
  var freeReroll: Bool = false
  /// A random power-up at floor start (credits if the slot is full).
  var startPowerup: Bool = false
  /// HP of the floor boss. Multiplier.
  var bossHp: Double = 1
  // ── endless-only ──
  /// Max hearts, applied once when the modifier is picked (never below 1). Additive.
  var maxHpDelta: Double = 0
  /// The floor has no Ripperdoc clinic (it becomes a common-chest room).
  var noClinic: Bool = false
  /// Normal kills never drop orbs (bosses still drop their vital orb).
  var noOrbs: Bool = false
  /// PEM charges at floor start (base 2, never below 0). Additive.
  var empDelta: Double = 0
}

enum EndlessOnlyKey: String, CaseIterable, Codable {
  case maxHpDelta, noClinic, noOrbs, empDelta
}
/// Omit<RunMods, EndlessOnlyKey>: same struct, endless-only keys left neutral.
typealias FloorEventMods = RunMods

let NEUTRAL_MODS = RunMods()

/// keyof RunMods.
enum RunModsKey: String, CaseIterable, Codable {
  case shopPrice, creditGain, mobCount, enemyHp, enemySpeed
  case heatGain, coolingRate, fragmentGain, orbChance
  case extraVault, darkRooms, freeReroll, startPowerup
  case bossHp
  case maxHpDelta, noClinic, noOrbs, empDelta
}

/// "mul" | "add" | "or"
enum ModKind: String, CaseIterable, Codable {
  case mul, add, or
}

/// How each key combines: multiplicative, additive, or boolean OR.
let MOD_KIND: [RunModsKey: ModKind] = [
  .shopPrice: .mul, .creditGain: .mul, .mobCount: .mul, .enemyHp: .mul, .enemySpeed: .mul,
  .heatGain: .mul, .coolingRate: .mul, .fragmentGain: .mul, .orbChance: .mul,
  .extraVault: .or, .darkRooms: .or, .freeReroll: .or, .startPowerup: .or,
  .bossHp: .mul,
  .maxHpDelta: .add, .noClinic: .or, .noOrbs: .or, .empDelta: .add,
]

extension RunMods {
  /// Numeric fields (mul / add keys).
  static let numberKeys: [RunModsKey: WritableKeyPath<RunMods, Double>] = [
    .shopPrice: \.shopPrice, .creditGain: \.creditGain, .mobCount: \.mobCount, .enemyHp: \.enemyHp,
    .enemySpeed: \.enemySpeed, .heatGain: \.heatGain, .coolingRate: \.coolingRate,
    .fragmentGain: \.fragmentGain, .orbChance: \.orbChance, .bossHp: \.bossHp,
    .maxHpDelta: \.maxHpDelta, .empDelta: \.empDelta,
  ]
  /// Boolean fields (or keys).
  static let flagKeys: [RunModsKey: WritableKeyPath<RunMods, Bool>] = [
    .extraVault: \.extraVault, .darkRooms: \.darkRooms, .freeReroll: \.freeReroll,
    .startPowerup: \.startPowerup, .noClinic: \.noClinic, .noOrbs: \.noOrbs,
  ]
}

// `SectorPalette` ("cyan" | "lime" | "amber" | "pink") lives in Engine/Data/Catalog.swift.

struct FloorEvent: Identifiable, Equatable {
  let id: String
  let name: String
  /// One sentence for the player (announcement + map/HUD tooltip).
  let line: String
  /// Short "+ / −" summary chips for the HUD/map, already in Spanish.
  let chips: [String]
  let mods: FloorEventMods
  /// Base weight (default 1).
  var weight: Double? = nil
  /// Per-sector weight multiplier (default 1). 0 = never in that sector.
  var sectorWeight: [SectorPalette: Double]? = nil
}

struct FloorEventTuning {
  /// First floor that can have an event.
  let firstFloor: Int
  /// Chance that a floor has no event ("sin evento").
  let noneChance: Double
}

let FLOOR_EVENT_TUNING = FloorEventTuning(firstFloor: 2, noneChance: 0.35)

let FLOOR_EVENTS: [FloorEvent] = [
  FloorEvent(
    id: "rebajas",
    name: "Rebajas en la clínica",
    line: "la ripperdoc liquida inventario a mitad de precio, pero el ruido atrajo más hostiles.",
    chips: ["clínica −50 %", "enemigos +20 %"],
    mods: RunMods(shopPrice: 0.5, mobCount: 1.2)
  ),
  FloorEvent(
    id: "mercado-negro",
    name: "Mercado negro",
    line: "cada baja paga el doble; los hostiles vienen blindados para proteger la mercancía.",
    chips: ["créditos ×2", "vida enemiga +25 %"],
    mods: RunMods(creditGain: 2, enemyHp: 1.25)
  ),
  FloorEvent(
    id: "apagon",
    name: "Apagón",
    line: "se cayó la red eléctrica: todas las salas de combate están a oscuras, y los fragmentos brillan más.",
    chips: ["salas oscuras", "fragmentos ×1.5"],
    mods: RunMods(fragmentGain: 1.5, darkRooms: true),
    // Sector 4 already has dark rooms; the twist is weaker there.
    sectorWeight: [.pink: 0.4]
  ),
  FloorEvent(
    id: "ola-de-calor",
    name: "Ola de calor",
    line: "el aire quema: cada baja calienta más y te enfrías lento, pero el calor paga.",
    chips: ["calor por baja +50 %", "enfriamiento −40 %", "créditos +25 %"],
    mods: RunMods(creditGain: 1.25, heatGain: 1.5, coolingRate: 0.6),
    sectorWeight: [.amber: 1.6]
  ),
  FloorEvent(
    id: "frente-frio",
    name: "Frente frío",
    line: "el sistema de refrigeración va al máximo: te enfrías rápido, pero los hostiles se mueven más ágiles.",
    chips: ["enfriamiento +60 %", "calor por baja −25 %", "enemigos +15 % velocidad"],
    mods: RunMods(enemySpeed: 1.15, heatGain: 0.75, coolingRate: 1.6),
    sectorWeight: [.lime: 1.5]
  ),
  FloorEvent(
    id: "enjambre",
    name: "Enjambre",
    line: "una réplica masiva inunda el piso: muchos más enemigos, todos más frágiles.",
    chips: ["enemigos +40 %", "vida enemiga −25 %"],
    mods: RunMods(mobCount: 1.4, enemyHp: 0.75)
  ),
  FloorEvent(
    id: "boveda-abierta",
    name: "Bóveda abierta",
    line: "alguien dejó una bóveda sin sellar en este piso; el jefe la custodia con más blindaje.",
    chips: ["bóveda garantizada", "vida del jefe +15 %"],
    mods: RunMods(extraVault: true, bossHp: 1.15),
    weight: 0.8
  ),
  FloorEvent(
    id: "latencia",
    name: "Latencia",
    line: "la red va con lag: los hostiles se arrastran, pero los orbes casi no cargan.",
    chips: ["enemigos −15 % velocidad", "orbes −50 %"],
    mods: RunMods(enemySpeed: 0.85, orbChance: 0.5)
  ),
  FloorEvent(
    id: "banco-de-sangre",
    name: "Banco de sangre",
    line: "un depósito de bio-gel reventó: el doble de orbes, y los hostiles también se regeneraron.",
    chips: ["orbes ×2", "vida enemiga +15 %"],
    mods: RunMods(enemyHp: 1.15, orbChance: 2)
  ),
  FloorEvent(
    id: "paquete-sin-firma",
    name: "Paquete sin firma",
    line: "te llega un power-up y un reroll gratis; la ripperdoc sube la tarifa por no hacer preguntas.",
    chips: ["power-up al entrar", "reroll gratis", "clínica +25 %"],
    mods: RunMods(shopPrice: 1.25, freeReroll: true, startPowerup: true)
  ),
]

struct NoEventText {
  let title: String
  let line: String
}

let NO_EVENT = NoEventText(title: "SIN EVENTO", line: "piso estable. nada fuera de lo normal.")

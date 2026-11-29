import Foundation

// Port of src/data/endless.ts
// Prompt 37 · Endless-mode modifiers. After ROOT // KERNEL (floor 8) the player picks 1 of 3 before
// each endless floor; picks stack for the rest of the run and each one raises the score multiplier.
// Plain data: the sim reads the combined RunMods (see EndlessMode.swift).

struct EndlessModifier: Identifiable, Equatable {
  let id: String
  let name: String
  /// One sentence for the player.
  let line: String
  /// Added to the endless score multiplier per stack (1 + Σ bonus × stacks).
  let scoreBonus: Double
  let maxStacks: Int
  /// Applied once per stack. Multipliers compound, deltas add, booleans OR.
  let mods: RunMods
  /// Offer weight (default 1).
  var weight: Double? = nil
  /// Not offered while any of these is picked (they would make it pointless or contradictory).
  var excludes: [String]? = nil
}

struct EndlessTuning {
  let offerCount: Int
  /// Base PEM charges per floor (sim.ts next(): `this.emp = 2`).
  let baseEmp: Int
  /// maxHpDelta never takes max hearts below this.
  let minMaxHp: Int
  /// A −heart modifier is not offered when max hearts are at or below this.
  let heartCurseMinMaxHp: Int
}

let ENDLESS_TUNING = EndlessTuning(offerCount: 3, baseEmp: 2, minMaxHp: 1, heartCurseMinMaxHp: 2)

let ENDLESS_MODIFIERS: [EndlessModifier] = [
  EndlessModifier(
    id: "blindaje-ice",
    name: "Blindaje ICE",
    line: "los hostiles reciben una capa extra de hielo: +20 % de vida.",
    scoreBonus: 0.25, maxStacks: 99,
    mods: RunMods(enemyHp: 1.2)
  ),
  EndlessModifier(
    id: "jefes-reforzados",
    name: "Jefes reforzados",
    line: "cada núcleo del piso viene con +25 % de vida.",
    scoreBonus: 0.25, maxStacks: 99,
    mods: RunMods(bossHp: 1.25)
  ),
  EndlessModifier(
    id: "horda",
    name: "Horda",
    line: "las salas de combate llaman refuerzos: +25 % de enemigos.",
    scoreBonus: 0.3, maxStacks: 3,
    mods: RunMods(mobCount: 1.25)
  ),
  EndlessModifier(
    id: "overclock-hostil",
    name: "Overclock hostil",
    line: "los enemigos corren con el reloj forzado: +10 % de velocidad.",
    scoreBonus: 0.3, maxStacks: 3,
    mods: RunMods(enemySpeed: 1.1)
  ),
  EndlessModifier(
    id: "corazon-de-cristal",
    name: "Corazón de cristal",
    line: "pierdes un corazón máximo para siempre.",
    scoreBonus: 0.5, maxStacks: 2,
    mods: RunMods(maxHpDelta: -1),
    weight: 0.8
  ),
  EndlessModifier(
    id: "sin-ripperdoc",
    name: "Ripperdoc desaparecida",
    line: "la clínica cerró: los pisos ya no tienen ripperdoc.",
    scoreBonus: 0.5, maxStacks: 1,
    mods: RunMods(noClinic: true),
    weight: 0.7
  ),
  EndlessModifier(
    id: "sin-orbes",
    name: "Sangre seca",
    line: "las bajas normales ya no sueltan orbes; solo los jefes.",
    scoreBonus: 0.4, maxStacks: 1,
    mods: RunMods(noOrbs: true),
    weight: 0.8
  ),
  EndlessModifier(
    id: "inflacion",
    name: "Inflación",
    line: "la ripperdoc sube todas sus tarifas un 30 %.",
    scoreBonus: 0.2, maxStacks: 3,
    mods: RunMods(shopPrice: 1.3),
    excludes: ["sin-ripperdoc"]
  ),
  EndlessModifier(
    id: "austeridad",
    name: "Austeridad",
    line: "cada baja suelta 25 % menos créditos.",
    scoreBonus: 0.2, maxStacks: 2,
    mods: RunMods(creditGain: 0.75),
    excludes: ["sin-ripperdoc"]
  ),
  EndlessModifier(
    id: "bateria-vacia",
    name: "Batería vacía",
    line: "empiezas cada piso con una carga de PEM menos.",
    scoreBonus: 0.25, maxStacks: 2,
    mods: RunMods(empDelta: -1)
  ),
  EndlessModifier(
    id: "fiebre",
    name: "Fiebre",
    line: "cada baja calienta un 25 % más y te enfrías un 20 % más lento.",
    scoreBonus: 0.25, maxStacks: 2,
    mods: RunMods(heatGain: 1.25, coolingRate: 0.8)
  ),
  EndlessModifier(
    id: "apagon-total",
    name: "Apagón total",
    line: "todas las salas de combate quedan a oscuras para el resto de la partida.",
    scoreBonus: 0.35, maxStacks: 1,
    mods: RunMods(darkRooms: true)
  ),
]

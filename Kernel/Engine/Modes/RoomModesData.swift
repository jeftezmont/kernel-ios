import Foundation

// Port of src/data/roomModes.ts
// Prompt 36 · Room objectives tuning. Every number the room modes use lives here.

struct RoomModeLabel {
  let title: String
  let notice: String
  let color: String
}

let ROOM_MODE_LABELS: [RoomMode: RoomModeLabel] = [
  .waves: RoomModeLabel(title: "OLEADAS", notice: "OLEADAS · AGUANTA 3", color: "#53f8ed"),
  .survive: RoomModeLabel(title: "SOBREVIVE", notice: "SOBREVIVE · AGUANTA 30 s", color: "#a8ff35"),
  .core: RoomModeLabel(title: "NÚCLEO", notice: "NÚCLEO · DESTRUYE EL NODO", color: "#ff347b"),
  .elite: RoomModeLabel(title: "ÉLITE", notice: "ÉLITE · ABÁTELO PARA LA LLAVE", color: "#ffc548"),
  .cold: RoomModeLabel(title: "SALA FRÍA", notice: "SALA FRÍA · EL CALOR SE ESCAPA", color: "#96ecff"),
  .miniboss: RoomModeLabel(title: "MINI-JEFE", notice: "MINI-JEFE · CAMPEÓN DEL SECTOR", color: "#ff347b"),
]

struct RoomModesTuning {
  struct Waves {
    let count: Int
    /// Next wave arrives this long after the previous one is wiped…
    let gap: Double
    /// …or after this long anyway.
    let maxDelay: Double
  }
  struct Survive {
    let duration: Double
    /// Mobs at once: room group size, capped.
    let cap: Int
    let firstBatch: Int
    let batch: Int
    let interval: Double
    /// Respawns appear at least this far from the player.
    let minDistance: Double
  }
  struct Core {
    /// Core HP = node HP (floor + difficulty scaled) × this.
    let hpMultiplier: Double
    let radius: Double
    /// Damage taken while other hostiles are alive ("shielded"); never 0 so it cannot softlock.
    let shieldedDamage: Double
    let firstBatch: Int
    let reinforceInterval: Double
    let reinforceBatch: Int
    let cap: Int
  }
  struct Elite {
    let hpMultiplier: Double
    let radius: Double
    let escorts: [Int]
    let contactPadding: Double
  }
  struct Cold {
    /// °C per second drained while the room is not clear.
    let drain: Double
  }
  struct Miniboss {
    /// Fraction of that floor's boss HP.
    let bossHpFraction: Double
    let radius: Double
    let escorts: Int
    let speed: Double
    let keepDistance: Double
    let move: Double
    let warning: Double
    let ringCount: [Int]
    let ringSpeed: Double
    let fanCount: [Int]
    let fanSpread: Double
    let fanSpeed: Double
    let fanVolleys: Int
    let fanVolleyGap: Double
    /// Below this HP fraction the patterns get denser.
    let enrageAt: Double
    let fragments: Int
  }
  let waves: Waves
  let survive: Survive
  let core: Core
  let elite: Elite
  let cold: Cold
  let miniboss: Miniboss
}

let ROOM_MODES = RoomModesTuning(
  waves: .init(count: 3, gap: 1.1, maxDelay: 14),
  survive: .init(duration: 30, cap: 8, firstBatch: 4, batch: 2, interval: 3.2, minDistance: 220),
  core: .init(hpMultiplier: 7, radius: 30, shieldedDamage: 0.35, firstBatch: 3, reinforceInterval: 5, reinforceBatch: 2, cap: 7),
  elite: .init(hpMultiplier: 5, radius: 28, escorts: [2, 3], contactPadding: 6),
  cold: .init(drain: 6),
  miniboss: .init(
    bossHpFraction: 0.4, radius: 30, escorts: 2, speed: 55, keepDistance: 230, move: 1.5, warning: 0.8,
    ringCount: [16, 22], ringSpeed: 150, fanCount: [5, 7], fanSpread: 0.2, fanSpeed: 215,
    fanVolleys: 3, fanVolleyGap: 0.2, enrageAt: 0.5, fragments: 3
  )
)

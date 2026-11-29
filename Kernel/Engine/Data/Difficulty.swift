import Foundation

// Port of src/data/difficulty.ts.

enum Difficulty: String, CaseIterable, Codable {
  case facil, medio, dificil
}

struct DifficultyInfo {
  let label: String
  let mobs: Double
  let hp: Double
  let score: Double
  let note: String
}

struct DifficultyTable {
  // Prompt 35: more mobs in every mode (rooms looked empty), and more again with aim assist on.
  let facil = DifficultyInfo(label: "Fácil", mobs: 0.9, hp: 0.85, score: 0.75, note: "menos enemigos por sala, −15 % vida, puntos ×0.75")
  let medio = DifficultyInfo(label: "Medio", mobs: 1.35, hp: 1, score: 1, note: "salas llenas, vida normal")
  let dificil = DifficultyInfo(label: "Difícil", mobs: 2, hp: 1.15, score: 1.5, note: "el doble de enemigos por sala, +15 % vida, puntos ×1.5")
  subscript(d: Difficulty) -> DifficultyInfo {
    switch d {
    case .facil: return facil
    case .medio: return medio
    case .dificil: return dificil
    }
  }
}
let DIFFICULTY = DifficultyTable()

/// Never more than this many mobs at once in a normal combat room.
/// iOS: 19 instead of the web's 16, since rooms are ROOM_SCALE bigger (balance probe: 21 made Difícil
/// rooms about twice as lethal as the web game's).
let MAX_ROOM_MOBS = 19
/// iOS rooms are ROOM_SCALE bigger, so normal combat rooms get this many more mobs to fill the floor.
/// Tuned with KernelTests/BalanceProbeTests (1.3 cost ~+20 % damage per room vs the web game's size).
let ROOM_MOB_SCALE: Double = 1.15
/// With aim assist (touch or desktop) or auto-fire on, rooms get this many more mobs.
let ASSIST_MOBS: Double = 1.3

private let DIFFICULTY_KEY = "kernel-difficulty"
func readDifficulty() -> Difficulty {
  if let v = UserDefaults.standard.string(forKey: DIFFICULTY_KEY), let d = Difficulty(rawValue: v) { return d }
  return .medio
}
func writeDifficulty(_ d: Difficulty) {
  UserDefaults.standard.set(d.rawValue, forKey: DIFFICULTY_KEY)
}

/// Scale a spawn list: fewer by trimming, more by repeating the room's own mix.
func scaleGroup<T>(_ group: [T], _ d: Difficulty, _ extra: Double = 1) -> [T] {
  if group.isEmpty { return group }
  let target = max(1, min(MAX_ROOM_MOBS, jsRound(Double(group.count) * DIFFICULTY[d].mobs * extra * ROOM_MOB_SCALE)))
  if target <= group.count { return Array(group.prefix(target)) }
  var out = group
  var i = 0
  while out.count < target { out.append(group[i % group.count]); i += 1 }
  return out
}

/// JS `Math.round` (rounds .5 towards +∞).
@inline(__always) func jsRound(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
/// JS `Math.round` returning a Double.
@inline(__always) func jsRoundD(_ v: Double) -> Double { (v + 0.5).rounded(.down) }

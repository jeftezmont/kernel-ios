import Foundation

// Port of src/data/powerups.ts. Prompt 24 · a single consumable slot, all tied to heat.

enum PowerUpId: String, CaseIterable, Codable {
  case purga, sobrecarga, escudo, dron
}

struct PowerUpInfo {
  let name: String
  let short: String
  let desc: String
  let color: String
}

struct PowerUpTable {
  let purga = PowerUpInfo(name: "Purga térmica", short: "Purga", desc: "−40 °C al instante", color: "#79dfff")
  let sobrecarga = PowerUpInfo(name: "Sobrecarga", short: "Sobrecarga", desc: "Overclock 6 s aunque estés frío", color: "#ff537f")
  let escudo = PowerUpInfo(name: "Escudo de datos", short: "Escudo", desc: "absorbe el siguiente golpe", color: "#53f8ed")
  let dron = PowerUpInfo(name: "Dron centinela", short: "Dron", desc: "dispara 8 s al enemigo más cercano", color: "#a8ff35")
  subscript(id: PowerUpId) -> PowerUpInfo {
    switch id {
    case .purga: return purga
    case .sobrecarga: return sobrecarga
    case .escudo: return escudo
    case .dron: return dron
    }
  }
}
let POWERUPS = PowerUpTable()

let POWERUP_IDS: [PowerUpId] = PowerUpId.allCases

struct PowerUpTuning {
  let purge: Double = 40            // °C removed by Purga térmica
  let overdrive: Double = 6         // s of forced Overclock from Sobrecarga
  let shieldCap = 3                 // max armor after Escudo de datos
  let drone: Double = 8             // s the Dron centinela lasts
  let droneRate: Double = 0.35      // s between drone shots
  let droneRange: Double = 560
  let droneSpeed: Double = 820
  let droneOrbit: Double = 26
  let commonChestChance: Double = 0.4 // common chest gives a power-up instead of its usual loot (slot empty)
  let rareChestChance: Double = 0.25  // rare chest also gives a power-up
  let duplicateCredits = 10           // slot already full: credits instead
}
let POWERUP_TUNING = PowerUpTuning()

func randomPowerup() -> PowerUpId { POWERUP_IDS[Int(rnd() * Double(POWERUP_IDS.count))] }

import SwiftUI

// Every place the UI reads Engine data with a shape that might differ from the TS lives here,
// so aligning with the Engine's actual Swift types touches one file.

enum UIBridge {
  // MARK: difficulty.ts
  static let difficulties: [Difficulty] = [.facil, .medio, .dificil]
  static func label(_ d: Difficulty) -> String { DIFFICULTY[d].label }
  static func note(_ d: Difficulty) -> String { DIFFICULTY[d].note }
  static func difficulty(raw: String) -> Difficulty { Difficulty(rawValue: raw) ?? .medio }
  static func raw(_ d: Difficulty) -> String { d.rawValue }

  // MARK: powerups.ts
  static func powerupShort(_ id: PowerUpId) -> String { POWERUPS[id].short }
  static func powerupName(_ id: PowerUpId) -> String { POWERUPS[id].name }
  static func powerupDesc(_ id: PowerUpId) -> String { POWERUPS[id].desc }
  static func powerupColor(_ id: PowerUpId) -> Color { Color(hex: POWERUPS[id].color) }

  // MARK: catalog.ts
  static func roomName(_ g: Game) -> String { roomNames[g.room.type] }

  /// weaponUpgradePips name: "Mk II · Doble disco"
  static func markLabel(_ g: Game, _ weapon: Int? = nil) -> (level: Int, modName: String?, modIcon: String?) {
    let up = g.weaponUpgrade(weapon ?? g.weapon)
    let mod = up.mod.map { WEAPON_MODS[$0] }
    return (up.level, mod?.name, mod?.icon)
  }

  // MARK: game state
  static func isPlaying(_ g: Game) -> Bool { g.state == .play }
  static func appMode(for g: Game) -> AppMode {
    switch g.state {
    case .dead: return .dead
    case .clear: return .clear
    case .victory: return .victory
    default: return .play
    }
  }

  // MARK: floorEvents / endless
  static func runEvent(_ g: Game) -> (title: String, line: String)? {
    guard let e = g.floorEvent else { return nil }
    let d = describeEvent(e)
    return (d.title, d.line)
  }
  static func activeEndless(_ g: Game) -> String? {
    let active = activeModifiers(g.endlessState)
    if active.isEmpty { return nil }
    return active.map { $0.modifier.name + ($0.stacks > 1 ? " ×\($0.stacks)" : "") }.joined(separator: " · ")
  }
  static func endlessMultiplier(_ g: Game) -> Double { endlessScoreMultiplier(g.endlessState) }

  // MARK: interact result ("shop" | LoreLog | void)
  enum Interaction { case shop, lore(LoreLog) }
  static func interact(_ g: Game, _ desktop: Bool) -> Interaction? {
    switch g.interact(desktop) {
    case .shop: return .shop
    case .lore(let log): return .lore(log)
    default: return nil
    }
  }

  /// `game.shots.some((shot) => shot.type === "disc")`
  static func discInFlight(_ g: Game) -> Bool { g.shots.contains { $0.type == "disc" } }

  // MARK: shop
  static func shopState(_ g: Game) -> ShopState { g.shopState }
}

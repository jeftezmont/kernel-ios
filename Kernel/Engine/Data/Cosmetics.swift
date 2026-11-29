import Foundation

// Port of src/data/cosmetics.ts. The save-shaped arguments (CosmeticSave / CosmeticProgress)
// are the Save itself, mutated in place.

enum BodyLayer: String, CaseIterable, Codable {
  case casco, chamarra, modulo
}
enum CosmeticLayer: String, CaseIterable, Codable {
  case casco, chamarra, modulo, color, skin
}
extension BodyLayer {
  var layer: CosmeticLayer { CosmeticLayer(rawValue: rawValue)! }
}
enum CosmeticRarity: String, CaseIterable, Codable {
  case gratis, común, rara, legendaria
}

struct Cosmetic: Equatable {
  var id: String
  var layer: CosmeticLayer
  var name: String
  var rarity: CosmeticRarity
  var source: String
  var price: Int? = nil
  var hex: String? = nil
  var weapon: Int? = nil
}

/// TS `CosmeticSave` / `CosmeticProgress`: the persistent save (a shared reference, as in TS) carries every field.
typealias CosmeticSave = Save

private func piece(_ id: String, _ name: String, _ layer: BodyLayer, _ rarity: CosmeticRarity, _ achievement: String? = nil) -> Cosmetic {
  Cosmetic(
    id: id, layer: layer.layer, name: name, rarity: rarity,
    source: achievement ?? (rarity == .gratis ? "Disponible desde el inicio" : "Vestidor, cofres raros o bóvedas"),
    price: rarity == .gratis ? 0 : rarity == .común ? COSMETIC_TUNING.commonPrice : rarity == .rara ? COSMETIC_TUNING.rarePrice : nil)
}

let WEAPON_SKINS: [String] = ["disco-prisma", "filo-espectro", "carga-iris", "riel-aurora"]

let NEON_COLORS: [Cosmetic] = [
  ("cian", "Cian", cyan), ("rosa", "Rosa", pink), ("lima", "Lima", lime),
  ("violeta", "Violeta", "#bc72ff"), ("ambar", "Ámbar", "#ffc456"),
  ("hielo", "Hielo", "#9aefff"), ("naranja", "Naranja", "#ff714d"),
  ("magenta", "Magenta", "#ff2bd6"),
].enumerated().map { index, entry in
  Cosmetic(
    id: entry.0, layer: .color, name: entry.1, rarity: index == 0 ? .gratis : .común,
    source: index == 0 ? "Disponible desde el inicio" : "Disponible en el Vestidor",
    price: index == 0 ? 0 : COSMETIC_TUNING.colorPrice, hex: entry.2)
}

let COSMETICS: [Cosmetic] = [
  piece("visor-estandar", "Visor Estándar", .casco, .gratis),
  piece("halo-tactico", "Halo Táctico", .casco, .común),
  piece("craneo-glitch", "Cráneo Glitch", .casco, .rara),
  piece("corona-root", "Corona ROOT", .casco, .legendaria, "Vence a ROOT"),
  piece("basica", "Básica", .chamarra, .gratis),
  piece("gabardina-datos", "Gabardina de datos", .chamarra, .común),
  piece("capa-termica", "Capa Térmica", .chamarra, .rara),
  piece("firewall", "Firewall", .chamarra, .legendaria, "Vence a ROOT sin morir"),
  piece("ninguno", "Sin módulo", .modulo, .gratis),
  piece("antena", "Antena", .modulo, .común),
  piece("aletas", "Aletas de disipación", .modulo, .común),
  piece("tanque-coolant", "Tanque de coolant", .modulo, .rara),
  piece("ala-nullwall", "Ala NULLWALL", .modulo, .legendaria, "Abre \(COSMETIC_TUNING.nullwallBreaches) brechas NULLWALL en una partida"),
] + NEON_COLORS + ["Disco Prisma", "Filo Espectro", "Carga Iris", "Riel Aurora"].enumerated().map { weapon, name in
  Cosmetic(
    id: WEAPON_SKINS[weapon], layer: .skin, name: name, rarity: .legendaria,
    source: "Gana con \(weapons[weapon])\(weapon == 0 ? " o encuéntralo en una bóveda" : "")", weapon: weapon)
}

let COSMETIC_BY_ID: [String: Cosmetic] = Dictionary(COSMETICS.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

struct DefaultCosmetics {
  let casco = "visor-estandar"
  let chamarra = "basica"
  let modulo = "ninguno"
  let color = "cian"
}
let DEFAULT_COSMETICS = DefaultCosmetics()
let COSMETIC_TOAST = "COSMÉTICO DESBLOQUEADO"

func ownedCosmetic(_ save: CosmeticSave?, _ item: Cosmetic) -> Bool {
  item.price == 0 || (save?.cosmetics.contains(item.id) ?? false)
}

@discardableResult
func awardCosmetic(_ save: CosmeticSave, _ id: String) -> Cosmetic? {
  guard let item = COSMETIC_BY_ID[id], !ownedCosmetic(save, item) else { return nil }
  save.cosmetics.append(id)
  return item
}

func buyCosmetic(_ save: CosmeticSave, _ item: Cosmetic) -> Bool {
  guard let price = item.price, price != 0, save.fragments >= price else { return false }
  if awardCosmetic(save, item.id) == nil { return false }
  save.fragments -= price
  return true
}

func equipCosmetic(_ save: CosmeticSave, _ item: Cosmetic) -> Bool {
  if !ownedCosmetic(save, item) { return false }
  if item.layer == .skin && save.equipped["skin"] == item.id { save.equipped.removeValue(forKey: "skin") }
  else { save.equipped[item.layer.rawValue] = item.id }
  return true
}

func equippedCosmetic(_ save: CosmeticSave?, _ layer: CosmeticLayer) -> String? {
  guard let item = COSMETIC_BY_ID[save?.equipped[layer.rawValue] ?? ""] else { return nil }
  return item.layer == layer && ownedCosmetic(save, item) ? item.id : nil
}

struct CosmeticLoadout: Equatable {
  var casco: String
  var chamarra: String
  var modulo: String
  var color: String
  var skin: String?
}

func cosmeticLoadout(_ save: CosmeticSave? = nil) -> CosmeticLoadout {
  CosmeticLoadout(
    casco: equippedCosmetic(save, .casco) ?? DEFAULT_COSMETICS.casco,
    chamarra: equippedCosmetic(save, .chamarra) ?? DEFAULT_COSMETICS.chamarra,
    modulo: equippedCosmetic(save, .modulo) ?? DEFAULT_COSMETICS.modulo,
    color: equippedCosmetic(save, .color) ?? DEFAULT_COSMETICS.color,
    skin: equippedCosmetic(save, .skin))
}

/// TS `"rare" | "vault"` argument of dropCosmetic.
enum CosmeticDropTier: String, CaseIterable, Codable {
  case rare, vault
}

func dropCosmetic(_ save: CosmeticSave, _ tier: CosmeticDropTier, _ legendaryOnly: Bool = false) -> Cosmetic? {
  let candidates = COSMETICS.filter { item in
    !ownedCosmetic(save, item) && (
      (tier == .vault && item.id == "disco-prisma") ||
      (!legendaryOnly && item.layer != .color && (item.rarity == .común || item.rarity == .rara)))
  }
  if candidates.isEmpty { _ = rnd(); return nil }
  let item = candidates[Int(rnd() * Double(candidates.count))]
  return awardCosmetic(save, item.id)
}

func unlockVictoryCosmetics(_ save: CosmeticSave, _ weapon: Int, _ runDeaths: Int) -> [Cosmetic] {
  save.stats.wins += 1
  if weapon >= 0 && weapon < WEAPON_SKINS.count {
    while save.stats.weaponWins.count <= weapon { save.stats.weaponWins.append(0) }
    save.stats.weaponWins[weapon] += 1
  }
  var rewards: [Cosmetic?] = [awardCosmetic(save, "corona-root")]
  rewards.append(weapon >= 0 && weapon < WEAPON_SKINS.count ? awardCosmetic(save, WEAPON_SKINS[weapon]) : nil)
  if runDeaths == 0 { rewards.append(awardCosmetic(save, "firewall")) }
  return rewards.compactMap { $0 }
}

func unlockBreachCosmetic(_ save: CosmeticSave, _ breaches: Int) -> Cosmetic? {
  save.stats.breaches += 1
  if breaches >= COSMETIC_TUNING.nullwallBreaches { return awardCosmetic(save, "ala-nullwall") }
  return nil
}

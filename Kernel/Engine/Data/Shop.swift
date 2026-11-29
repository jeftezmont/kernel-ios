import Foundation

// Port of src/data/shop.ts.

/// TS `ShopId = \`stock:${number}\` | "stash" | "backup" | "upgrade"`.
enum ShopId: Hashable {
  case stock(Int)
  case stash
  case backup
  case upgrade

  var rawValue: String {
    switch self {
    case .stock(let i): return "stock:\(i)"
    case .stash: return "stash"
    case .backup: return "backup"
    case .upgrade: return "upgrade"
    }
  }
  init?(rawValue: String) {
    switch rawValue {
    case "stash": self = .stash
    case "backup": self = .backup
    case "upgrade": self = .upgrade
    default:
      guard rawValue.hasPrefix("stock:"), let i = Int(rawValue.dropFirst(6)) else { return nil }
      self = .stock(i)
    }
  }
}

struct ShopState {
  var level: Int
  var credits: Int
  var hp: Int
  var maxHp: Int
  var heat: Double
  var weapon: Int
  var mk: WeaponLevel
  var mods: Set<Int>
  var inventory: [Int]
  var stock: [String]
  var sold: Set<Int>
  var hasBackup: Bool
  var freeReroll: Bool
  var stashCapacity: Int
  var emp: Int
}

enum Rarity: String, CaseIterable, Codable {
  case común, raro, legendario
}

struct Comparison {
  let label: String
  let before: Double
  let after: Double
  let unit: String
  let better: Bool
}

struct ItemStats {
  var stats: [String]
  var comparisons: [Comparison]? = nil
}

struct ShopOffer {
  enum Status: String, CaseIterable, Codable {
    case INSTALADO, AGOTADO
  }
  var id: ShopId
  var name: String
  var icon: String
  var rarity: Rarity
  var price: Int
  var flavor: String
  var status: Status? = nil
  var stats: [String]
  var comparisons: [Comparison]? = nil
}

let RIPPERDOC_COUNTER = Box(
  x: (W - SHOP_TUNING.counterWidth) / 2,
  y: SHOP_TUNING.counterY,
  w: SHOP_TUNING.counterWidth,
  h: SHOP_TUNING.counterHeight
)
let RIPPERDOC_INTERCOM = Point(x: W / 2, y: (SHOP_TUNING.npcY + H / 2) / 2)

func nearRipperdoc(_ game: Game) -> Bool {
  nearRipperdoc(roomType: game.room.type, p: game.p.point)
}
func nearRipperdoc(roomType: RoomType, p: Point) -> Bool {
  roomType == .clinic
    && p.y >= RIPPERDOC_COUNTER.y + RIPPERDOC_COUNTER.h
    && hypot(p.x - RIPPERDOC_INTERCOM.x, p.y - RIPPERDOC_INTERCOM.y) < SHOP_TUNING.interactionRadius
}

struct ShopNames {
  let repair = "Reparación de escudo"
  let emp = "Carga de PEM"
  let stash = "Ampliar baúl"
  let backup = "Backup de conciencia"
}
let shopNames = ShopNames()

// Prompt 36: floor events and endless modifiers scale every clinic price (set by the Game).
private var priceScale: Double = 1
func setShopPriceScale(_ scale: Double) { priceScale = scale > 0 ? scale : 1 }
private func scaled(_ price: Int) -> Int { price <= 0 ? 0 : max(1, jsRound(Double(price) * priceScale)) }
func shopBackupPrice(_ floor: Int) -> Int { scaled(RIPPERDOC_PRICES.price(.backup, floor)) }
func shopStashPrice() -> Int { scaled(SHOP_TUNING.stashPrice) }
func shopStockPrice(_ item: String, _ floor: Int) -> Int {
  if item == shopNames.repair { return scaled(RIPPERDOC_PRICES.price(.heal, floor)) }
  if implants.contains(item) { return scaled(RIPPERDOC_PRICES.price(.implant, floor)) }
  return scaled(SHOP_TUNING.stockPrice)
}
func shopUpgradePrice(_ next: Int, _ floor: Int) -> Int {
  scaled(RIPPERDOC_PRICES.price(next == 2 ? .mk2 : .mk3, floor))
}
func shopRerollPrice(freeReroll: Bool, level: Int) -> Int {
  freeReroll ? 0 : scaled(RIPPERDOC_PRICES.price(.reroll, level))
}
func shopRerollPrice(_ state: ShopState) -> Int { shopRerollPrice(freeReroll: state.freeReroll, level: state.level) }
func shopRerollPrice(_ game: Game) -> Int { shopRerollPrice(freeReroll: game.freeReroll, level: game.level) }

func markName(_ mk: WeaponLevel) -> String { ["Mk I", "Mk II", "Mk III"][mk - 1] }
func statNumber(_ value: Double) -> String {
  jsNumber(jsRoundD(value * 100) / 100).replacingOccurrences(of: "-", with: "−")
}

private func percent(_ value: Double) -> String { statNumber((value - 1) * 100) }
private func comparison(_ label: String, _ before: Double, _ after: Double, _ unit: String = "", _ lowerIsBetter: Bool = false) -> Comparison {
  Comparison(label: label, before: before, after: after, unit: unit, better: lowerIsBetter ? after < before : after > before)
}
private func n(_ v: Double) -> String { jsNumber(v) }

private let implantNames: [(Rarity, String)] = [
  (.común, "Un circuito de grado industrial mantiene limpio el núcleo."),
  (.común, "Servos de arrastre adaptados para pisar el acelerador."),
  (.raro, "La trayectoria se dobla y el impacto vuelve multiplicado."),
  (.común, "Un latido de reserva cuando todo lo demás falla."),
  (.común, "El metal suelto acaba en tus bolsillos."),
  (.raro, "Tu ojo lee el siguiente fotograma antes que el enemigo."),
  (.raro, "Un intercambiador que se alimenta del último impacto."),
  (.raro, "Los límites térmicos son una sugerencia del fabricante."),
  (.raro, "Tu firma desaparece entre un salto y el siguiente."),
  (.legendario, "Un protocolo sin firma abre una brecha en el sistema."),
]

func implantStats(_ index: Int, _ state: ShopState, _ installed: Bool = false) -> ItemStats {
  let t = IMPLANT_TUNING
  let values = WEAPON_TUNING[state.weapon]
  let weaponDamage = values.damage * weaponDamageMultiplier(state.mk)
  func row(_ label: String, _ before: Double, _ after: Double, _ unit: String = "", _ inverse: Bool = false) -> Comparison {
    comparison(label, installed ? after : before, after, unit, inverse)
  }
  switch index {
  case IMPLANT.coolant:
    return ItemStats(
      stats: [
        "\(n(t.coolant.passiveCooling)) °C/s de enfriamiento pasivo después de \(n(t.coolant.passiveDelay)) s sin bajas",
        "Ventilación de \(n(t.coolant.ventDuration)) s a \(n(t.coolant.ventCooling)) °C/s",
      ],
      comparisons: [
        row("Enfriamiento pasivo", t.heat.passiveCooling, t.coolant.passiveCooling, " °C/s"),
        row("Inicio del enfriamiento", t.heat.passiveDelay, t.coolant.passiveDelay, " s", true),
        row("Tiempo de ventilación", t.heat.ventDuration, t.coolant.ventDuration, " s", true),
        row("Enfriamiento al ventilar", t.heat.ventCooling, t.coolant.ventCooling, " °C/s"),
      ])
  case IMPLANT.hydraulics:
    return ItemStats(
      stats: ["+\(percent(t.hydraulics.speedMultiplier))% de velocidad", "Salto cada \(n(t.hydraulics.blinkCooldown)) s"],
      comparisons: [
        row("Velocidad de movimiento", 100, t.hydraulics.speedMultiplier * 100, "%"),
        row("Recarga de salto", PLAYER_TUNING.baseBlinkCooldown, t.hydraulics.blinkCooldown, " s", true),
      ])
  case IMPLANT.ricochet:
    let disc = Double(WEAPON_TUNING[0].bounces)
    let rail = Double(WEAPON_TUNING[3].bounces)
    let extra = Double(t.ricochet.extraBounces)
    var rows = [
      row("Rebotes del disco", disc, disc + extra),
      row("Rebotes base del riel", rail, rail + extra),
    ]
    if values.bounces != 0 { rows.append(row("Daño base tras un rebote", weaponDamage, weaponDamage * t.ricochet.damageMultiplier)) }
    return ItemStats(
      stats: [
        "+\(t.ricochet.extraBounces) rebotes con disco y riel",
        "+\(percent(t.ricochet.damageMultiplier))% de daño tras un rebote",
      ],
      comparisons: rows)
  case IMPLANT.shield:
    let extra = installed ? 0 : t.shield.extraHearts
    return ItemStats(
      stats: ["+\(t.shield.extraHearts) corazón máximo y actual"],
      comparisons: [
        comparison("Corazones máximos", Double(state.maxHp), Double(state.maxHp + extra)),
        comparison("Corazones actuales", Double(state.hp), Double(state.hp + extra)),
      ])
  case IMPLANT.magnet:
    return ItemStats(
      stats: ["+\(percent(t.magnet.creditMultiplier))% de créditos por baja", "Atracción a \(n(t.magnet.radius)) px"],
      comparisons: [
        row("Multiplicador de créditos", 100, t.magnet.creditMultiplier * 100, "%"),
        row("Radio de atracción", PLAYER_TUNING.baseCreditRadius, t.magnet.radius, " px"),
      ])
  case IMPLANT.cornea:
    return ItemStats(
      stats: ["−\(statNumber((1 - t.cornea.timeScale) * 100))% de velocidad del entorno durante \(n(t.cornea.duration)) s al saltar", "Revela ilusiones y enemigos ocultos"],
      comparisons: [row("Velocidad del entorno al saltar", 100, t.cornea.timeScale * 100, "%", true)])
  case IMPLANT.siphon:
    return ItemStats(
      stats: ["−\(n(t.siphon.coolingPerKill)) °C por baja desde \(n(t.siphon.minHeat)) °C"],
      comparisons: [row("Calor disipado por baja", 0, t.siphon.coolingPerKill, " °C")])
  case IMPLANT.redline:
    return ItemStats(
      stats: [
        "+\(percent(t.redline.damageMultiplier))% de daño desde \(n(t.redline.minHeat)) °C",
        "Pierdes \(t.redline.overheatDamage) corazón al sobrecalentarte",
      ],
      comparisons: [
        row("Daño en Redline", weaponDamage * t.heat.overclockDamage, weaponDamage * t.heat.overclockDamage * t.redline.damageMultiplier),
        row("Daño recibido al sobrecalentarte", 0, Double(t.redline.overheatDamage), " ♥", true),
      ])
  case IMPLANT.ghost:
    return ItemStats(
      stats: ["Los enemigos pierden tu rastro durante \(n(t.ghost.duration)) s después de saltar"],
      comparisons: [row("Duración del sigilo", 0, t.ghost.duration, " s")])
  case IMPLANT.nullwall:
    return ItemStats(
      stats: [
        "Brecha de \(n(t.nullwall.duration)) s al sobrecalentarte: daño ×\(n(t.nullwall.damageMultiplier)), tiempo enemigo al \(n(t.nullwall.enemyTimeScale * 100))%",
        "−\(t.nullwall.maxHeartCost) corazón máximo y +\(t.nullwall.hunters) Hunter por brecha",
        "Vuelves a \(n(t.nullwall.recoveryHeat)) °C al cerrar la brecha",
      ],
      comparisons: [
        row("Daño en brecha", weaponDamage, weaponDamage * t.heat.overclockDamage * t.nullwall.damageMultiplier),
        comparison("Corazones máximos al abrir brecha", Double(state.maxHp), Double(max(t.nullwall.minMaxHp, state.maxHp - t.nullwall.maxHeartCost))),
      ])
  default:
    return ItemStats(stats: [])
  }
}

private let weaponFlavor = [
  "Siempre encuentra el camino de regreso.",
  "Una hoja de fundición convertida en filo de pulso.",
  "Cinco bocas de compresor en un solo cañón.",
  "Rieles de un tren orbital reducidos a un arma.",
]

private func weaponStats(_ index: Int) -> [String] {
  let weapon = WEAPON_TUNING[index]
  if index == 1 {
    let blade = WEAPON_TUNING[1]
    return [
      "\(n(blade.damage)) de daño de corte · \(n(KATANA_TUNING.waveDamage)) de daño de haz",
      "Haz de \(n(KATANA_TUNING.waveRange)) px · \(n(KATANA_TUNING.waveRangeOverclock)) px en sobrecarga",
      "\(n(blade.reflectedDamage)) de daño por proyectil reflejado · \(n(blade.cooldown)) s de recarga",
    ]
  }
  if index == 2 {
    let shotgun = WEAPON_TUNING[2]
    return [
      "\(shotgun.projectiles) perdigones de \(n(shotgun.damage)) de daño",
      "−\(n(shotgun.closeCooling)) °C al acertar a menos de \(n(shotgun.closeRange)) px",
      "\(n(shotgun.hitStun)) s de aturdimiento · \(n(shotgun.cooldown)) s de recarga",
    ]
  }
  return [
    "\(n(weapon.damage)) de daño por impacto",
    "\(weapon.bounces) \(weapon.bounces == 1 ? "rebote" : "rebotes")",
    "\(n(weapon.cooldown)) s de recarga",
  ]
}

func shopOffers(_ state: ShopState) -> [ShopOffer] {
  let stock: [ShopOffer] = state.stock.enumerated().map { index, name in
    let id = ShopId.stock(index)
    let weapon = weapons.firstIndex(of: name) ?? -1
    let implant = implants.firstIndex(of: name) ?? -1
    let owned = implant >= 0 ? state.mods.contains(implant) : state.inventory.contains(weapon)
    let status: ShopOffer.Status? = owned ? .INSTALADO : state.sold.contains(index) ? .AGOTADO : nil
    let price = shopStockPrice(name, state.level)
    if implant >= 0 {
      let (rarity, flavor) = implantNames[implant]
      let s = implantStats(implant, state, owned)
      return ShopOffer(id: id, name: name, icon: name, rarity: rarity, price: price, flavor: flavor, status: status,
                       stats: s.stats, comparisons: s.comparisons)
    }
    if weapon >= 0 {
      return ShopOffer(id: id, name: name, icon: name, rarity: .común, price: price, flavor: weaponFlavor[weapon],
                       status: status, stats: weaponStats(weapon))
    }
    if name == shopNames.emp {
      return ShopOffer(id: id, name: name, icon: name, rarity: .común, price: price, flavor: "Una descarga para ganar espacio.",
                       status: status, stats: ["+\(SHOP_TUNING.empCharges) carga de PEM"],
                       comparisons: [comparison("Cargas de PEM", Double(state.emp), Double(state.emp + SHOP_TUNING.empCharges))])
    }
    return ShopOffer(id: id, name: name, icon: name, rarity: .común, price: price,
                     flavor: "Sella la fuga y devuelve un latido al circuito.", status: status,
                     stats: ["Recupera \(SHOP_TUNING.repairHearts) corazón hasta el máximo"],
                     comparisons: [comparison("Corazones actuales", Double(state.hp), Double(min(state.maxHp, state.hp + SHOP_TUNING.repairHearts)))])
  }
  var offers: [ShopOffer] = stock
  offers.append(ShopOffer(
    id: .stash, name: shopNames.stash, icon: shopNames.stash, rarity: .común, price: shopStashPrice(),
    flavor: "Un bolsillo más para piezas de repuesto.",
    stats: ["+\(SHOP_TUNING.stashSlots) espacio de almacenamiento"],
    comparisons: [comparison("Espacios de baúl", Double(state.stashCapacity), Double(state.stashCapacity + SHOP_TUNING.stashSlots))]))
  offers.append(ShopOffer(
    id: .backup, name: shopNames.backup, icon: shopNames.backup, rarity: .raro, price: shopBackupPrice(state.level),
    flavor: "Por si tu próximo latido se pierde en la red.",
    status: state.hasBackup ? .INSTALADO : nil,
    stats: [
      "Revive en el sitio con \(PROGRESSION.reviveHearts) corazones y \(n(SHOP_TUNING.backupHeat)) °C",
      "\(n(PROGRESSION.reviveInvulnerability)) s de invulnerabilidad · limpia proyectiles enemigos",
      "Una copia de reserva a la vez",
    ]))
  if state.mk == 3 { return offers }
  let next = state.mk == 1 ? 2 : 3
  let upgrade = next == 2 ? WEAPON_UPGRADES.mk2 : WEAPON_UPGRADES.mk3
  let base = WEAPON_TUNING[state.weapon].damage
  let current = weaponDamageMultiplier(state.mk)
  let upgraded = weaponDamageMultiplier(next)
  var comparisons = [
    comparison(["Daño por impacto", "Daño de corte", "Daño por perdigón", "Daño por impacto"][state.weapon], base * current, base * upgraded),
  ]
  if state.weapon == 1 {
    comparisons.append(comparison("Daño del haz", KATANA_TUNING.waveDamage * current, KATANA_TUNING.waveDamage * upgraded))
  }
  offers.append(ShopOffer(
    id: .upgrade, name: "\(weapons[state.weapon]) · \(markName(next))", icon: weapons[state.weapon],
    rarity: next == 2 ? .raro : .legendario, price: shopUpgradePrice(next, state.level),
    flavor: "Un ajuste al emisor exprime más potencia de cada impacto.",
    stats: ["+\(percent(upgrade.damageMultiplier))% de daño · ×\(statNumber(upgraded)) vs. Mk I"] + (next == 3 ? ["Elige un mod para el arma"] : []),
    comparisons: comparisons))
  return offers
}

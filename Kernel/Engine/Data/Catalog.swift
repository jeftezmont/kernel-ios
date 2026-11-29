import Foundation

// Port of src/data/catalog.ts. Plain object constants become structs with default-valued
// `let`s (so `let botnet = SECTOR_2_BOSSES.botnet` works like the TS), keyed records become
// small tables with a subscript. Numbers are Double unless they are clearly integral counts.

let STEP: Double = 1.0 / 60

let weapons: [String] = [
  "Disco de plasma",
  "Katana térmica",
  "Escopeta de distorsión",
  "Cañón de riel de rebote",
]

struct WeaponTuning {
  var damage: Double = 0
  var cooldown: Double = 0
  var bounces: Int = 0
  var projectiles: Int = 1
  var speed: Double = 0
  var life: Double = 0
  var reflectedDamage: Double = 0
  var spread: Double = 0
  var closeRange: Double = 0
  var closeCooling: Double = 0
  var hitStun: Double = 0
  var pierceTargets: Int = 0
}

let WEAPON_TUNING: [WeaponTuning] = [
  // Disc speed scales with the room (ROOM_SCALE): with aim assist a new throw waits for the last disc
  // to bounce off a wall, so at 620 the wider room cut its fire rate (and DPS) by ~25 %.
  WeaponTuning(damage: 32, cooldown: 0.2, bounces: 3, projectiles: 1, speed: rs(620), life: 1.65),
  WeaponTuning(damage: 39, cooldown: 0.31, bounces: 0, projectiles: 1, reflectedDamage: 34),
  WeaponTuning(damage: 11, cooldown: 0.58, bounces: 0, projectiles: 5, speed: 660, life: 0.38,
               spread: 0.073, closeRange: 125, closeCooling: 15, hitStun: 0.25),
  WeaponTuning(damage: 54, cooldown: 0.65, bounces: 1, projectiles: 1, speed: 1180, life: 1.35, pierceTargets: 2),
]

struct WeaponUpgradesTuning {
  struct Mk { let damageMultiplier: Double }
  let mk2 = Mk(damageMultiplier: 1.2)
  let mk3 = Mk(damageMultiplier: 1.2)
  struct DoubleDisc { let limit = 2 }
  let doubleDisc = DoubleDisc()
  struct MagnetDisc { let range: Double = 250; let returnLife: Double = 3; let catchRadius: Double = 18 }
  let magnetDisc = MagnetDisc()
  struct DoubleWave { let angle: Double = 0.35 }
  let doubleWave = DoubleWave()
  struct Parry { let damageMultiplier: Double = 2; let heat: Double = 5 }
  let parry = Parry()
  struct SevenPellets { let count = 7 }
  let sevenPellets = SevenPellets()
  struct RicochetPellets { let bounces = 1 }
  let ricochetPellets = RicochetPellets()
  struct ChargedRail { let duration: Double = 0.8; let damageMultiplier: Double = 1.60; let extraBounces = 1 }
  let chargedRail = ChargedRail()
  struct Prisma {
    let redDamageMultiplier: Double = 1.25
    let blueSpeedMultiplier: Double = 0.60
    let blueDuration: Double = 1
    let yellowHeat: Double = 3
    let colors: [String] = ["#ff3b3b", "#3b8bff", "#ffd23b"]
    let bounceLife: Double = 0.28
  }
  let prisma = Prisma()
}
let WEAPON_UPGRADES = WeaponUpgradesTuning()

/// TS `WeaponLevel = 1 | 2 | 3`.
typealias WeaponLevel = Int

func weaponDamageMultiplier(_ level: WeaponLevel) -> Double {
  (level >= 2 ? WEAPON_UPGRADES.mk2.damageMultiplier : 1) *
    (level >= 3 ? WEAPON_UPGRADES.mk3.damageMultiplier : 1)
}

private func modPercent(_ multiplier: Double) -> Int { Int((abs(1 - multiplier) * 100).rounded()) }
/// JS `String(number)` for the values used in the catalog strings (no trailing ".0").
func jsNumber(_ v: Double) -> String {
  if v.isFinite && v == v.rounded() && abs(v) < 1e15 { return String(Int(v)) }
  return String(v)
}

enum WeaponModId: String, CaseIterable, Codable {
  case doubleDisc, magnetDisc, doubleWave, parry, sevenPellets, ricochetPellets, piercingRail, chargedRail, prisma
}

struct WeaponModInfo {
  let name: String
  let icon: String
  let stats: [String]
}

struct WeaponMod {
  let id: WeaponModId
  let name: String
  let icon: String
  let stats: [String]
}

struct WeaponModTable {
  subscript(id: WeaponModId) -> WeaponModInfo {
    let u = WEAPON_UPGRADES
    switch id {
    case .doubleDisc:
      return WeaponModInfo(name: "Doble disco", icon: "◉", stats: ["\(u.doubleDisc.limit) discos simultáneos"])
    case .magnetDisc:
      return WeaponModInfo(name: "Disco imán", icon: "⊂", stats: ["En el retorno busca enemigos a \(jsNumber(u.magnetDisc.range)) px"])
    case .doubleWave:
      return WeaponModInfo(name: "Haz doble", icon: "⋔", stats: ["2 ondas de daño completo a ±\(jsNumber(u.doubleWave.angle)) rad"])
    case .parry:
      let reflected = WEAPON_TUNING[1].reflectedDamage * u.parry.damageMultiplier
      return WeaponModInfo(name: "Parry", icon: "⟲", stats: ["\(jsNumber(reflected)) de daño y +\(jsNumber(u.parry.heat)) °C por proyectil reflejado"])
    case .sevenPellets:
      return WeaponModInfo(name: "7 perdigones", icon: "⠿", stats: ["\(u.sevenPellets.count) perdigones por disparo"])
    case .ricochetPellets:
      return WeaponModInfo(name: "Rebote", icon: "↪", stats: ["+\(u.ricochetPellets.bounces) rebote por perdigón"])
    case .piercingRail:
      return WeaponModInfo(name: "Perforante", icon: "⇥", stats: ["Atraviesa a todos los enemigos en su trayectoria"])
    case .chargedRail:
      return WeaponModInfo(name: "Carga", icon: "ϟ", stats: [
        "Mantén disparo \(jsNumber(u.chargedRail.duration)) s",
        "+\(modPercent(u.chargedRail.damageMultiplier))% daño y +\(u.chargedRail.extraBounces) rebote con carga completa",
      ])
    case .prisma:
      return WeaponModInfo(name: "Prisma", icon: "◇", stats: [
        "Rojo: +\(modPercent(u.prisma.redDamageMultiplier))% daño",
        "Azul: −\(modPercent(u.prisma.blueSpeedMultiplier))% velocidad durante \(jsNumber(u.prisma.blueDuration)) s",
        "Amarillo: +\(jsNumber(u.prisma.yellowHeat)) °C al acertar",
      ])
    }
  }
}
let WEAPON_MODS = WeaponModTable()

let WEAPON_MOD_OPTIONS: [[WeaponModId]] = [
  [.doubleDisc, .magnetDisc], [.doubleWave, .parry],
  [.sevenPellets, .ricochetPellets], [.piercingRail, .chargedRail],
]

struct KatanaTuning {
  let waveDamage: Double = 18
  let waveSpeed: Double = 700
  let waveRange: Double = 240
  let waveRangeOverclock: Double = 320
  let waveWidthScaleOverclock: Double = 1.5
  let waveHalfWidth: Double = 27
}
let KATANA_TUNING = KatanaTuning()

struct Tone {
  let from: Double
  let to: Double
  let duration: Double
  let wave: String
}

struct VfxTuning {
  let muzzleLife: Double = 0.06
  let muzzleOffset: [Double] = [22, 50, 30, 44]
  let cameraKick: [Double] = [1.5, 2, 4.5, 3.5]
  let muzzleWidth: [Double] = [1, 0.7, 1.55, 1]
  let hitKnockback: Double = 3
  let discTrail: Double = 10, pelletTrail: Double = 6, defaultTrail: Double = 7, trailOverclock: Double = 1.5
  let particleCap = 600
  let mobileCountScale: Double = 0.5, mobileShadowScale: Double = 0, particleOverclock: Double = 1.5
  let hitSparks = 8, killSparks = 16, bounceKillSparks = 20, bounceSparks = 10
  let emberCount = 6, shatterCount = 8
  let particleSpeed: Double = 140, particleSpeedSpread: Double = 220
  let particleLife: Double = 0.18, particleLifeSpread: Double = 0.2, sparkFan: Double = 0.68
  let blinkLife: Double = 0.18, killRingLife: Double = 0.25, bounceRingScale: Double = 0.72, bounceFlareLife: Double = 0.12
  let slashLife: Double = 0.12, hitstop: Double = 0.04, recoilShotgunPx: Double = 6
  let railBeamLife: Double = 0.12, railChargeLife: Double = 0.15, railVisualRange: Double = 1180 * 1.35
  let rgbSplit: Double = 1.6, pelletGlitchFrames = 8, pitchOverclock: Double = 1.10
  let colors: [String] = ["#00f0ff", "#ffb800", "#ffba45", "#00f0ff"]
  let tones: [String: Tone] = [
    "throw": Tone(from: 820, to: 235, duration: 0.15, wave: "triangle"),
    "ricochet": Tone(from: 1320, to: 2090, duration: 0.055, wave: "sine"),
    "slash": Tone(from: 890, to: 105, duration: 0.12, wave: "sawtooth"),
    "shot": Tone(from: 160, to: 37, duration: 0.15, wave: "square"),
    "rail": Tone(from: 1350, to: 145, duration: 0.22, wave: "sawtooth"),
    "charge": Tone(from: 220, to: 980, duration: 0.15, wave: "triangle"),
    "hit": Tone(from: 540, to: 155, duration: 0.045, wave: "triangle"),
    "kill": Tone(from: 112, to: 37, duration: 0.17, wave: "sine"),
  ]
}
let VFX_TUNING = VfxTuning()

let implants: [String] = [
  "Refrigeración líquida",
  "Piernas hidráulicas",
  "Amplificador de rebotes",
  "Escudo de emergencia",
  "Imán de créditos",
  "Córnea táctica",
  "Sifón térmico",
  "Núcleo Redline",
  "Protocolo fantasma",
  "NULLWALL",
]

enum IMPLANT {
  static let coolant = 0, hydraulics = 1, ricochet = 2, shield = 3, magnet = 4
  static let cornea = 5, siphon = 6, redline = 7, ghost = 8, nullwall = 9
}

struct ImplantTuning {
  struct Heat {
    let overclockAt: Double = 50, overclockDamage: Double = 1.35, overheatAt: Double = 100, ventFloor: Double = 54
    let ventDuration: Double = 3, ventCooling: Double = 16, passiveDelay: Double = 2, passiveCooling: Double = 4
  }
  let heat = Heat()
  struct Coolant { let passiveDelay: Double = 1, passiveCooling: Double = 8, ventDuration: Double = 1.8, ventCooling: Double = 26 }
  let coolant = Coolant()
  struct Hydraulics { let blinkCooldown: Double = 0.58, speedMultiplier: Double = 1.2 }
  let hydraulics = Hydraulics()
  struct Ricochet { let extraBounces = 2; let damageMultiplier: Double = 1.25 }
  let ricochet = Ricochet()
  struct Shield { let extraHearts = 1 }
  let shield = Shield()
  struct Magnet { let creditMultiplier: Double = 1.25, radius: Double = 205 }
  let magnet = Magnet()
  struct Cornea { let duration: Double = 0.6, timeScale: Double = 0.30 }
  let cornea = Cornea()
  struct Siphon { let minHeat: Double = 70, coolingPerKill: Double = 8 }
  let siphon = Siphon()
  struct Redline { let minHeat: Double = 80, damageMultiplier: Double = 1.30; let overheatDamage = 1 }
  let redline = Redline()
  struct Ghost { let duration: Double = 1.2 }
  let ghost = Ghost()
  struct Nullwall {
    let duration: Double = 5, damageMultiplier: Double = 2, enemyTimeScale: Double = 0.50
    let recoveryHeat: Double = 54
    let maxHeartCost = 1, minMaxHp = 1, hunters = 1
    let implantRollChance: Double = 0.10
    let stableBreach = 3
  }
  let nullwall = Nullwall()
}
let IMPLANT_TUNING = ImplantTuning()

let FLOOR_HP_SCALE: Double = 0.20

struct ProxyTuning {
  let hp: Double = 900
  let nodeX: [Double] = [0.25, 0.75], nodeY: [Double] = [0.30, 0.70]
  let teleport: [Double] = [3, 2], telegraph: Double = 0.4
  let decoys = 2
  let decoyHp: Double = 1, decoySpeedFactor: Double = 0.7
  struct Attacks { let count = 3; let spread: Double = 0.25, speed: Double = 160, period: Double = 1.2 }
  let attacks = Attacks()
  /// The cross laser spans the room, so its width scales with it (area coverage, like trap lanes).
  struct Laser { let period: Double = 6, warning: Double = 0.8, active: Double = 0.3, width: Double = rs(11); let damage = 1 }
  let laser = Laser()
  let radius: Double = 36, outline: Double = 1, phaseAt: Double = 0.5
  let glitchPixels = 16
  let glitchLife: Double = 0.35
}
let PROXY_TUNING = ProxyTuning()

struct EnemyProfile {
  let hp: Double
  let speed: Double
  let color: String
}

struct EnemyTuning {
  let sentry = EnemyProfile(hp: 40, speed: 65, color: "#ff488d")
  let aegis = EnemyProfile(hp: 90, speed: 47, color: "#ffc548")
  let node = EnemyProfile(hp: 80, speed: 0, color: "#bc72ff")
  let hunter = EnemyProfile(hp: 70, speed: 48, color: "#ff714d")
  let boss = EnemyProfile(hp: 900, speed: 0, color: "#ff347b")
  let earlySentryHp: Double = 32
  let firstBossHp: Double = 700
}
let ENEMY_TUNING = EnemyTuning()

struct Sector2Enemies {
  let leech = EnemyProfile(hp: 30, speed: 120, color: "#a8ff35")
  let drone = EnemyProfile(hp: 60, speed: 0, color: "#a8ff35")
}
let SECTOR_2_ENEMIES = Sector2Enemies()

struct LeechTuning {
  let encounterCount: [Int] = [1, 2]
  let heatDrain: Double = 5
  let attachDistance: Double = 23
  let attachedLimit = 2
  let orbitRadius: Double = 25
  let orbitSpeed: Double = 5
  let detachGrace: Double = 0.6
  let lungeRange: Double = 150
  let lungeDuration: Double = 0.26
  let lungeDelay: Double = 0.38
  let radius: Double = 11
}
let LEECH_TUNING = LeechTuning()

struct Sector2Bosses {
  struct Botnet {
    let hp: Double = 900
    let phaseThreshold: Double = 0.5
    let droneCount: [Int] = [6, 8]
    /// Drone ring around the core: widened by √ROOM_SCALE for the bigger room (balance probe: ×1 made
    /// the fight ~30 % softer, ×ROOM_SCALE ~40 % harder); angular speed divided by it keeps their speed.
    let orbitRadius: Double = 140 * ROOM_SCALE.squareRoot()
    let orbitSpeed: [Double] = [0.9 / ROOM_SCALE.squareRoot(), 1.3 / ROOM_SCALE.squareRoot()]
    let droneShotSpeed: Double = 180
    let droneShotInterval: Double = 2
    let droneRadius: Double = 14
    let exposedDuration: [Double] = [6, 5]
    let ringCount = 16
    let ringSpeed: Double = 155
  }
  let botnet = Botnet()
  struct Ice {
    let hp: Double = 900
    let phaseThreshold: Double = 0.5
    let zoneCount: [Int] = [3, 4]
    let zoneRadius: Double = 90
    let zoneCooling: Double = 10
    let passiveCooling: Double = 3
    let vulnerableDamage: Double = 1.5
    let zoneCenters: [[Double]] = [[0.24, 0.31], [0.72, 0.3], [0.45, 0.7], [0.79, 0.71]]
    let zoneDrift: [Double] = [34, 24]
    let zoneDriftSpeed: Double = 0.46
    /// 18 in the web game; ×√ROOM_SCALE (21) so the rings press as hard in the bigger room (probe).
    let ringCount = jsRound(18 * ROOM_SCALE.squareRoot())
    let ringSpeed: Double = 120
    let ringInterval: Double = 2.5
    let lineInterval: Double = 5
    let lineWarning: Double = 0.6
    let lineActive: Double = 0.18
    let lineHalfWidth: Double = 12
  }
  let ice = Ice()
}
let SECTOR_2_BOSSES = Sector2Bosses()

struct Sector3Enemies {
  let bomber = EnemyProfile(hp: 50, speed: 40, color: "#ffc548")
  let forkCopy = EnemyProfile(hp: 900, speed: 58, color: "#ff9d42")
}
let SECTOR_3_ENEMIES = Sector3Enemies()

struct BomberTuning {
  let radius: Double = 16
  let contactDistance: Double = 25
  let armTime: Double = 0.6
  let shotCount = 12
  let shotSpeed: Double = 150
  let warningRadius: Double = 29
  let warningFrequency: Double = 9
}
let BOMBER_TUNING = BomberTuning()

struct Sector3Bosses {
  struct Fork {
    let hp: Double = 900
    let splitAt: [Double] = [0.66, 0.33]
    let splitDuration: Double = 0.5
    let sizeByPhase: [Double] = [1, 0.7, 0.5]
    let radius: Double = 36
    /// Orbit around the room centre: scaled with the room so the copies still spread across it.
    let orbitRadiusByPhase: [Double] = [rs(62), rs(150), rs(180)]
    /// rad/s; divided by ROOM_SCALE so the copies keep the web game's speed along the wider orbit.
    let orbitSpeed: Double = 0.22 / ROOM_SCALE
    let splitOffset: Double = 42
    let spawnSeparation: Double = 68
    let dartSpeed: Double = 170
    let shotCount = 6
    let cycle: Double = 2
    let spiralTwist: Double = 0.42
    let shotGap: Double = 0.075
    let staggerCopies: Double = 0.24
    let shockRadius: Double = 150
    let shockDistance: Double = 86
    let shockStep: Double = 8
    let splitShake: Double = 3
  }
  let fork = Fork()
  struct Watchdog {
    let hp: Double = 900
    let phaseAt: Double = 0.5
    let radius: Double = 33
    /// Cover, so it scales with the room like the cover templates.
    let pillarSize: Double = rs(60)
    let pillarColumns: [Double] = [0.33, 0.67]
    let pillarRows: [Double] = [0.28, 0.72]
    let warningTime: [Double] = [0.8, 0.6]
    let dashSpeed: Double = 900
    let dashCooldown: Double = 2.2
    let pillarStun: Double = 1.2
    let stunDamageMultiplier: Double = 1.25
    let burstDelay: Double = 0.55
    let burstInterval: Double = 1.15
    let burstCount = 3
    let burstGap: Double = 0.12
    let burstSpeed: Double = 190
    let hunterSpawns: [Double] = [0.18, 0.82]
    let playerContactRadius: Double = 12
    let pillarShake: Double = 5
  }
  let watchdog = Watchdog()
}
let SECTOR_3_BOSSES = Sector3Bosses()

struct Sector4Enemies {
  let rootkit = EnemyProfile(hp: 60, speed: 55, color: "#ff5494")
}
let SECTOR_4_ENEMIES = Sector4Enemies()

struct RootkitTuning {
  let revealRange: Double = 180, revealAfterShot: Double = 0.8, faintAlpha: Double = 0.06
  let shotCount = 3
  let shotSpeed: Double = 200, shotSpread: Double = 0.2, shotInterval: Double = 2.2
  let holdRange: Double = 115, radius: Double = 18, contactRadius: Double = 20
}
let ROOTKIT_TUNING = RootkitTuning()

struct Sector4Bosses {
  struct Ghost {
    let hp: Double = 900, radius: Double = 36, speed: Double = 97, orbitRange: Double = 205, contactRadius: Double = 42
    let revealOnHit: Double = 2, corneaAlpha: Double = 0.22, telegraph: Double = 0.7, footstepInterval: Double = 0.5
    let phaseTwoAt: Double = 0.5
    let phaseTwoAdds = 2
    let addDistance: Double = 135
    let ringCount = 8, phaseTwoRingCount = 12
    let ringSpeed: Double = 145
    let orbCount = 3
    let orbSpeed: Double = 90, orbLife: Double = 4, orbSpread: Double = 0.46, orbTurnRate: Double = 1.8
    let attackGap: Double = 1.5, phaseTwoAttackGap: Double = 1.2, openingDelay: Double = 0.65
  }
  let ghost = Ghost()
  struct Root {
    let hp: Double = 900, radius: Double = 36, contactRadius: Double = 42
    let phaseTwoAt: Double = 0.6, phaseThreeAt: Double = 0.25
    let openingDelay: Double = 0.9, ringInterval: Double = 2
    let ringCount = 28
    let ringSpeed: [Double] = [140, 175]
    let ringGapEvery = 9, ringGapSlots = 2
    let nodeX: [Double] = [0.25, 0.75], nodeY: [Double] = [0.3, 0.7], teleportInterval: Double = 3
    let teleportWarning: Double = 0.45, teleportClearance: Double = 65
    let droneCount = 4, droneShieldMin = 2
    // Drone ring scaled with the room like BOTNET's; angular speed ÷ROOM_SCALE keeps their speed.
    let droneRadius: Double = rs(140), droneHitRadius: Double = 14
    let droneOrbitSpeed: Double = 0.9 / ROOM_SCALE, droneFireInterval: Double = 2, droneBulletSpeed: Double = 180
    let zoneCount = 2
    let zoneRadius: Double = 90, zoneCooling: Double = 10, zoneDriftRadius: Double = 27, zoneDriftSpeed: Double = 0.44
    let heatFloor: Double = 50, arenaScale: Double = 0.7, shrinkDuration: Double = 3
    let spiralArms = 6
    let spiralCadence: Double = 0.27, spiralSpeed: Double = 150, spiralRotation: Double = 0.55
    let spiralWobble: Double = 0.13, spiralOpening: Double = 0.85
    let spiralSafeSteps = 4
    let deathRings = 3
    let deathRingLife: Double = 0.7, deathShake: Double = 12
  }
  let root = Root()
}
let SECTOR_4_BOSSES = Sector4Bosses()

/// TS `Kind = keyof typeof enemies`.
enum Kind: String, CaseIterable, Codable {
  case sentry, aegis, node, hunter, boss, proxyDecoy, leech, drone, bomber, forkCopy, rootkit
}

struct EnemyTable {
  subscript(k: Kind) -> EnemyProfile {
    switch k {
    case .sentry: return ENEMY_TUNING.sentry
    case .aegis: return ENEMY_TUNING.aegis
    case .node: return ENEMY_TUNING.node
    case .hunter: return ENEMY_TUNING.hunter
    case .boss: return ENEMY_TUNING.boss
    case .proxyDecoy: return EnemyProfile(hp: PROXY_TUNING.decoyHp, speed: 0, color: "#ff347b")
    case .leech: return SECTOR_2_ENEMIES.leech
    case .drone: return SECTOR_2_ENEMIES.drone
    case .bomber: return SECTOR_3_ENEMIES.bomber
    case .forkCopy: return SECTOR_3_ENEMIES.forkCopy
    case .rootkit: return SECTOR_4_ENEMIES.rootkit
    }
  }
}
let enemies = EnemyTable()

enum BossId: String, CaseIterable, Codable {
  case firewall, proxy, botnet, ice, fork, watchdog, ghost, root
}

struct BossHp { let hp: Double }

struct BossTuningTable {
  let firewall = BossHp(hp: ENEMY_TUNING.boss.hp)
  let proxy = PROXY_TUNING
  let botnet = SECTOR_2_BOSSES.botnet
  let ice = SECTOR_2_BOSSES.ice
  let fork = SECTOR_3_BOSSES.fork
  let watchdog = SECTOR_3_BOSSES.watchdog
  let ghost = SECTOR_4_BOSSES.ghost
  let root = SECTOR_4_BOSSES.root
  subscript(id: BossId) -> BossHp {
    switch id {
    case .firewall: return firewall
    case .proxy: return BossHp(hp: proxy.hp)
    case .botnet: return BossHp(hp: botnet.hp)
    case .ice: return BossHp(hp: ice.hp)
    case .fork: return BossHp(hp: fork.hp)
    case .watchdog: return BossHp(hp: watchdog.hp)
    case .ghost: return BossHp(hp: ghost.hp)
    case .root: return BossHp(hp: root.hp)
    }
  }
}
let BOSS_TUNING = BossTuningTable()

struct AegisShieldTuning {
  let shieldHp: Double = 45, katanaMult: Double = 1.5, breakStagger: Double = 1, radius: Double = 27, halfArc: Double = 1
  let segments = 3
  let gap: Double = 4, ghostAlpha: Double = 0.15, flashTime: Double = 0.06, blinkHz: Double = 4
  let hitSparks = 8, fragments = 10
  let fragmentLife: Double = 0.4, shake: Double = 2, shakeTime: Double = 0.12
}
let AEGIS_SHIELD = AegisShieldTuning()

/// Keys of SECTOR_PALETTES (TS `SectorPalette`, also used by data/floorEvents.ts).
enum SectorPalette: String, CaseIterable, Codable {
  case cyan, lime, amber, pink
}

struct PaletteColors {
  let grid: String
  let wall: String
  let dot: String
  let accent: String
}

struct SectorPalettesTable {
  let cyan = PaletteColors(grid: "#172835", wall: "#356573", dot: "#31515b", accent: "#00f0ff")
  let lime = PaletteColors(grid: "#222d19", wall: "#56723a", dot: "#4b5d2b", accent: "#a8ff35")
  let amber = PaletteColors(grid: "#332719", wall: "#765330", dot: "#655037", accent: "#ffb840")
  let pink = PaletteColors(grid: "#361e32", wall: "#784157", dot: "#67384a", accent: "#ff347b")
  subscript(p: SectorPalette) -> PaletteColors {
    switch p {
    case .cyan: return cyan
    case .lime: return lime
    case .amber: return amber
    case .pink: return pink
    }
  }
}
let SECTOR_PALETTES = SectorPalettesTable()

struct Sector: Equatable {
  let floors: [Int]
  let palette: SectorPalette
  let bossByFloor: [Int: BossId]
  let newEnemy: Kind?
}

let SECTORS: [Sector] = [
  Sector(floors: [1, 2], palette: .cyan, bossByFloor: [1: .firewall, 2: .proxy], newEnemy: nil),
  Sector(floors: [3, 4], palette: .lime, bossByFloor: [3: .botnet, 4: .ice], newEnemy: .leech),
  Sector(floors: [5, 6], palette: .amber, bossByFloor: [5: .fork, 6: .watchdog], newEnemy: .bomber),
  Sector(floors: [7, 8], palette: .pink, bossByFloor: [7: .ghost, 8: .root], newEnemy: .rootkit),
]

let BOSS_NAMES: [BossId: String] = [
  .firewall: "DAEMON-01 // FIREWALL", .proxy: "PROXY // MIRROR", .botnet: "BOTNET // SWARM",
  .ice: "ICE // COOLANT", .fork: "FORK // FORKBOMB", .watchdog: "WATCHDOG // SENTINEL",
  .ghost: "GHOST // ROOTKIT", .root: "ROOT // KERNEL",
]

struct PlayerTuning { let baseBlinkCooldown: Double = 0.85, baseCreditRadius: Double = 92 }
let PLAYER_TUNING = PlayerTuning()

struct ProgressionTuning {
  let finalFloor = 8
  let checkpointFloors: [Int] = [3, 5, 7]
  let checkpointCredits = 25
  let checkpointScore: Double = 0.5
  let roomFragments = 1, bossFragments = 10
  let weaponUnlock = 50, implantUnlock = 30
  let startingCredits = 10, startingCreditsCost = 40
  let rerollCost = 60, heartCost = 150, extraHeart = 1
  let playerHp = 4
  let hitInvulnerability: Double = 1.1
  let reviveCost = 20, reviveHearts = 2
  let reviveInvulnerability: Double = 2
  let cosmeticToastTime: Double = 3.5
  let victoryFragments = 48
  let victoryBurstTime: Double = 0.75, victoryShake: Double = 9
}
let PROGRESSION = ProgressionTuning()

struct ChestTuning {
  let combatRooms: [Int] = [4, 5]
  let vaultChance: Double = 0.30, combatDropChance: Double = 0.20
  let eliteKeyChance: Double = 0.08
  let vaultPrice = 30
  let interactRadius: Double = 100
  let commonCredits = 15
  let commonFragments: [Int] = [3, 5]
  let rareCosmeticChance: Double = 0.10
  let vaultCosmeticChance: Double = 0.25
}
let CHEST_TUNING = ChestTuning()

struct NullwallRoomTuning {
  let firstFloor = 2
  let chance: Double = 0.15
  let minHeat: Double = 80
  let wallInset: Double = 12
  let markHalfWidth: Double = 52
  let chest = Point(x: W / 2, y: H / 2)
  struct Fragments { let x: Double = W / 2 - rs(190), y: Double = H / 2; let amount = 5; let pickupRadius: Double = 25 }
  let fragments = Fragments()
  struct Terminal { let x: Double = W / 2 + rs(190), y: Double = H / 2, interactRadius: Double = 78 }
  let terminal = Terminal()
  struct Visual {
    let crack: [[Double]] = [[-1, 0], [-0.64, 0.24], [-0.27, 0.10], [0.04, 0.48], [0.34, 0.16], [0.61, 0.30], [1, 0]]
    let crackDepth: Double = 32, crackAlpha: Double = 0.54, glitchOffset: Double = 2, flickerHz: Double = 5
    let terminalWidth: Double = 80, terminalHeight: Double = 50, fragmentRadius: Double = 8, fragmentFloat: Double = 4
  }
  let visual = Visual()
}
let NULLWALL_ROOM = NullwallRoomTuning()

/// Keys of ROOM_TEMPLATES.cover (TS `GenericRoomTemplate`), in declaration order.
enum GenericRoomTemplate: String, CaseIterable, Codable {
  case open, pillars, corridor, lShape, ring, cross
}

/// Generic cover, written in the web game's 1080×600 coordinates and scaled to the iOS room
/// (uniformly, so the templates keep their proportions).
private func cv(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Box {
  Box(x: rs(x), y: rs(y), w: rs(w), h: rs(h))
}

struct RoomCoverTable {
  let open: [Box] = []
  let pillars: [Box] = [
    cv(252, 145, 66, 66), cv(762, 145, 66, 66),
    cv(252, 389, 66, 66), cv(762, 389, 66, 66),
  ]
  let corridor: [Box] = [cv(253, 146, 574, 40), cv(253, 414, 574, 40)]
  let lShape: [Box] = [cv(342, 386, 397, 47), cv(342, 166, 47, 267)]
  let ring: [Box] = [cv(398, 220, 284, 160)]
  let cross: [Box] = [
    cv(161, 100, 252, 105), cv(667, 100, 252, 105),
    cv(161, 395, 252, 105), cv(667, 395, 252, 105),
  ]
  subscript(t: GenericRoomTemplate) -> [Box] {
    switch t {
    case .open: return open
    case .pillars: return pillars
    case .corridor: return corridor
    case .lShape: return lShape
    case .ring: return ring
    case .cross: return cross
    }
  }
}

struct RoomTemplatesTuning {
  let cover = RoomCoverTable()
  let templatesPerHalf = 3
  let rewardClearance: Double = 36
  /// Distance from the centre (1080×600 value scaled with the room, so it still clears the ring).
  let rewardOffset: Double = rs(128)
}
let ROOM_TEMPLATES = RoomTemplatesTuning()

/// TS RoomTrapLayout["kind"] (laser | stream | vent | mines | glitch).
enum RoomTrapKind: String, CaseIterable, Codable {
  case laser, stream, vent, mines, glitch
}

struct TrapTuning {
  let spawnChance: Double = 0.5
  let regularFloor = 2
  let earlySafeRooms = 2
  let enemyDamage: Double = 30
  let playerDamage = 1
  let warning: Double = 0.6
  let horizontalChance: Double = 0.5
  let kindsBySector: [SectorPalette: [RoomTrapKind]] = [
    .cyan: [.laser], .lime: [.stream, .vent], .amber: [.mines], .pink: [.glitch],
  ]
  struct Anchors { let x: [Double] = [0.12, 0.30, 0.50, 0.70, 0.88]; let y: [Double] = [0.19, 0.33, 0.50, 0.67, 0.81]; let clearance: Double = 14 }
  let anchors = Anchors()
  // iOS rooms are ROOM_SCALE bigger: what is area coverage scales so a trapped room covers the same
  // share of the floor (beam/lane width ×ROOM_SCALE; glitch tiles, mines and vents by count, and a
  // little by size, so their total area grows with the room's ROOM_SCALE² — 4/3/2 instead of 3/2/1).
  struct Laser { let on: Double = 2, off: Double = 1.5, halfWidth: Double = rs(13); let positions: [Double] = [0.32, 0.68] }
  let laser = Laser()
  struct Stream { let speed: Double = 80, halfWidth: Double = rs(56); let positions: [Double] = [0.32, 0.68] }
  let stream = Stream()
  struct Vent { let interval: Double = 4, cooling: Double = 15, radius: Double = 60; let count = jsRound(ROOM_SCALE * ROOM_SCALE) }
  let vent = Vent()
  struct Mines { let count = jsRound(2 * ROOM_SCALE); let armDelay: Double = 1, warning: Double = 0.8, radius: Double = 70 * (1 + (ROOM_SCALE - 1) * 0.25) }
  let mines = Mines()
  struct Glitch { let count = jsRound(3 * ROOM_SCALE); let size: Double = 72 * ROOM_SCALE.squareRoot(), warning: Double = 0.8, resetTime: Double = 1.5, lightRadius: Double = 220 }
  let glitch = Glitch()
  struct Display {
    let aftermath: Double = 0.24
    let warningFrequency: Double = 20
    let dimAlpha: Double = 0.28
    let flashAlpha: Double = 0.7
    let warningAlpha: Double = 0.9
    let fillAlpha: Double = 0.12
    let glow: Double = 12
    let stroke: Double = 2
    let coreStroke: Double = 3
    let outlineDash: [Double] = [6, 5]
    let arrowSpacing: Double = 80
    let arrowSize: Double = 12
    let markerRadius: Double = 13
    let glowStart: Double = 0.64
  }
  let display = Display()
}
let TRAP_TUNING = TrapTuning()

struct ShopTuning {
  let stockSize = 3, stockPrice = 15, stashPrice = 15
  let backupHeat: Double = 0
  let repairHearts = 1, empCharges = 1, stashSlots = 1
  let interactionRadius: Double = 70
  // Positions and the counter's length scale with the room (ROOM_SCALE); its depth does not.
  let npcY: Double = H / 2 - rs(136), counterY: Double = H / 2 - rs(103), counterWidth: Double = rs(312), counterHeight: Double = 48
}
let SHOP_TUNING = ShopTuning()

/// TS `RipperdocPrice`.
enum RipperdocPrice: String, CaseIterable, Codable {
  case implant, heal, mk2, mk3, reroll, backup
}

struct RipperdocPrices {
  let base: [RipperdocPrice: Int] = [.implant: 15, .heal: 10, .mk2: 40, .mk3: 80, .reroll: 10, .backup: 60]
  let percentBase = 100
  let percentPerFloor = 15
  func price(_ item: RipperdocPrice, _ floor: Int) -> Int {
    let base = self.base[item] ?? 0
    if item == .backup { return base }
    let percent = percentBase + percentPerFloor * (floor - 1)
    return Int((Double(base * percent) / Double(percentBase)).rounded(.up))
  }
}
let RIPPERDOC_PRICES = RipperdocPrices()

struct CosmeticTuning { let colorPrice = 10, commonPrice = 15, rarePrice = 40, nullwallBreaches = 3 }
let COSMETIC_TUNING = CosmeticTuning()

func cycleFloor(_ level: Int) -> Int {
  (level - 1) % PROGRESSION.finalFloor + 1
}
func sectorAt(_ level: Int) -> Sector {
  let f = cycleFloor(level)
  return SECTORS.first { $0.floors.contains(f) }!
}
func bossAt(_ level: Int) -> BossId {
  sectorAt(level).bossByFloor[cycleFloor(level)] ?? .firewall
}
func floorHp(_ base: Double, _ level: Int) -> Double {
  (base * (1 + FLOOR_HP_SCALE * Double(level - 1))).rounded()
}

let firstFloorEncounters: [[Kind]] = [
  [.sentry],
  [.sentry, .sentry],
  [.sentry, .node],
  [.sentry, .hunter, .node],
  [.sentry, .aegis, .node],
]

let cyan = "#00f0ff", pink = "#ff347b", lime = "#a8ff35"

struct RoomNames {
  let start = "Entrada"
  let combat = "Combate"
  let chest = "Cofre"
  let vault = "Bóveda"
  let secret = "NULLWALL"
  let clinic = "Clínica"
  let rest = "Respiro"
  let boss = "Jefe"
  subscript(t: RoomType) -> String {
    switch t {
    case .start: return start
    case .combat: return combat
    case .chest: return chest
    case .vault: return vault
    case .secret: return secret
    case .clinic: return clinic
    case .rest: return rest
    case .boss: return boss
    }
  }
}
let roomNames = RoomNames()

struct WeaponFile {
  let skill: String
  let lore: String
}

let weaponFiles: [WeaponFile] = [
  WeaponFile(
    skill: "Atraviesa enemigos y rebota hasta tres veces. Salta mientras el disco está en vuelo para teletransportarte hasta él.",
    lore: "Los mensajeros del subsuelo usaban discos de retorno para cruzar puertas selladas. Alguien cambió el destino de retorno por las coordenadas del portador."),
  WeaponFile(
    skill: "Avanza con un corte que devuelve los proyectiles enemigos. La sobrecarga amplía el arco de la hoja.",
    lore: "Esta hoja cortaba cables en las fundiciones del piso cero. Su dueña grabó en la empuñadura los nombres de quienes salieron por aquella brecha."),
  WeaponFile(
    skill: "Lanza cinco perdigones que aturden. Un impacto cercano disipa 15 °C de calor.",
    lore: "Un técnico de refrigeración desvió la purga de sus compresores hacia cinco bocas. Cada disparo conserva el silbido de la vieja fábrica."),
  WeaponFile(
    skill: "Dispara un proyectil perforante de alta velocidad que rebota una vez. Usa una pared para alcanzar al enemigo por detrás.",
    lore: "Dos raíles del último tren orbital siguen acelerando metal en este fusil. Bajo la culata aún se lee el nombre de su estación final."),
]

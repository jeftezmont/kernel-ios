import Foundation

// Types declared in src/game/sim.ts next to the Game class. Entities that the TS mutates
// inside arrays are classes so `for f in g.foes { f.hp -= 1 }` behaves like the TS.

/// TS `Input = { dx; dy; aim: Point; fire }`.
struct Input {
  var dx: Double
  var dy: Double
  var aim: Point
  var fire: Bool
  init(dx: Double = 0, dy: Double = 0, aim: Point = Point(x: W / 2, y: H / 2), fire: Bool = false) {
    self.dx = dx; self.dy = dy; self.aim = aim; self.fire = fire
  }
}

/// A mutable `{ x, y }` object (the player position `g.p`, shared by reference like the TS).
final class MutablePoint: PointObject {
  var x: Double
  var y: Double
  init(x: Double, y: Double) { self.x = x; self.y = y }
  init(_ p: some PointLike) { x = p.x; y = p.y }
}

/// A shared `Set<number>` (TS sets are references; the katana's waves share one).
final class IdSet {
  var ids = Set<Int>()
  func has(_ id: Int) -> Bool { ids.contains(id) }
  func add(_ id: Int) { ids.insert(id) }
  var size: Int { ids.count }
}

final class Shot: PointObject {
  var x: Double
  var y: Double
  var vx: Double
  var vy: Double
  var foe: Bool
  var type: String
  var life: Double
  var bounce: Int
  var bounced: Int
  var dmg: Double
  var overclocked: Bool?
  var weaponMod: WeaponModId?
  var returning: Bool?
  var prisma: Int?
  var melee: IdSet?
  var duration: Double?
  var hit = Set<Int>()
  var trail: [Point] = []

  init(x: Double, y: Double, vx: Double, vy: Double, foe: Bool, type: String, life: Double, bounce: Int,
       bounced: Int = 0, dmg: Double, overclocked: Bool? = nil) {
    self.x = x; self.y = y; self.vx = vx; self.vy = vy; self.foe = foe; self.type = type
    self.life = life; self.bounce = bounce; self.bounced = bounced; self.dmg = dmg; self.overclocked = overclocked
  }
}

struct ShieldCrack: Equatable {
  var angle: Double
  var segment: Int
  var variation: Double
}

final class Foe: PointObject {
  var x: Double
  var y: Double
  var id: Int
  var k: Kind
  var hp: Double
  var max: Double
  var t: Double
  var angle: Double = 0
  var spawn: Double
  var stun: Double = 0
  var flash: Double = 0
  var seq: Int = 0
  var charge: Double = 0
  var phase: Int = 1
  var burst: Double = 0
  var prismaSlow: Double?
  var shield: Double
  var shieldMax: Double
  var shieldFlash: Double = 0
  var shieldCracks: [ShieldCrack] = []

  init(x: Double, y: Double, id: Int, k: Kind, hp: Double, max: Double, t: Double, spawn: Double = 0.8,
       shield: Double = 0, shieldMax: Double = 0) {
    self.x = x; self.y = y; self.id = id; self.k = k; self.hp = hp; self.max = max; self.t = t
    self.spawn = spawn; self.shield = shield; self.shieldMax = shieldMax
  }
}

final class Fx: PointObject {
  var x: Double
  var y: Double
  var type: String
  var color: String
  var t: Double
  var life: Double
  var vx: Double = 0
  var vy: Double = 0
  var label: String
  var path: [Point]?
  var overclocked: Bool?

  init(x: Double, y: Double, type: String, color: String, t: Double, life: Double, label: String = "") {
    self.x = x; self.y = y; self.type = type; self.color = color; self.t = t; self.life = life; self.label = label
  }
}

/// TS `Credit = Point & { v: number }`.
final class Credit: PointObject {
  var x: Double
  var y: Double
  var v: Int
  init(x: Double, y: Double, v: Int) { self.x = x; self.y = y; self.v = v }
}

/// TS `Game["state"]`.
enum GameState: String, CaseIterable, Codable {
  case play, dead, clear, victory
}

/// TS WorldInteraction["kind"].
enum WorldInteractionKind: String, CaseIterable, Codable {
  case chest, shop, terminal, exit, fragments, wall, orb, credit, vaultKey
}

/// TS `WorldInteraction`: the payload field matching `kind` is set (chest, side, orb, credit, key).
struct WorldInteraction {
  var kind: WorldInteractionKind
  var x: Double
  var y: Double
  var offset: Double
  var label: String
  var available: Bool?
  var chest: Chest?
  var side: WallSide?
  var orb: Orb?
  var credit: Credit?
  var key: VaultKey?
}

/// TS `interact()` result `"shop" | LoreLog | void` (nil = void).
enum InteractResult {
  case shop
  case lore(LoreLog)
}

struct WeaponUpgrade: Equatable {
  var level: WeaponLevel
  var mod: WeaponModId?
}

/// TS `WeakMap<Room, V>`: keyed by room identity (the room is retained so ids are never reused).
struct RoomMap<V> {
  private var storage: [ObjectIdentifier: (room: Room, value: V)] = [:]
  init() {}
  func get(_ room: Room) -> V? { storage[ObjectIdentifier(room)]?.value }
  mutating func set(_ room: Room, _ value: V) { storage[ObjectIdentifier(room)] = (room, value) }
  func has(_ room: Room) -> Bool { storage[ObjectIdentifier(room)] != nil }
}

extension Array where Element == String {
  /// TS `array.push` for the `sound` queue and other string lists.
  mutating func push(_ value: String) { append(value) }
}

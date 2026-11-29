import Foundation

// Port of src/levels/floor.ts. Rooms, chests, orbs and keys are classes: the TS mutates them
// through shared references (room lists, the current room, interaction targets…).

struct Box: Equatable, Codable {
  var x: Double
  var y: Double
  var w: Double
  var h: Double
}

/// TS Chest["tier"].
enum ChestTier: String, CaseIterable, Codable {
  case common, rare, vault
}

final class Chest: PointObject {
  var x: Double
  var y: Double
  var tier: ChestTier
  var opened: Bool
  var free: Bool?
  init(x: Double, y: Double, tier: ChestTier, opened: Bool = false, free: Bool? = nil) {
    self.x = x; self.y = y; self.tier = tier; self.opened = opened; self.free = free
  }
}

/// TS `WallSide = 0 | 1 | 2 | 3` (top, right, bottom, left).
typealias WallSide = Int

final class NullwallSecret {
  var visible: Bool
  var fragmentsTaken: Bool
  var terminalRead: Bool
  init(visible: Bool = false, fragmentsTaken: Bool = false, terminalRead: Bool = false) {
    self.visible = visible; self.fragmentsTaken = fragmentsTaken; self.terminalRead = terminalRead
  }
}

/// Prompt 36 · Combat rooms can carry an objective instead of plain "kill everything".
enum Route: String, CaseIterable, Codable {
  case short, long
}
enum RoomMode: String, CaseIterable, Codable {
  case waves, survive, core, elite, cold, miniboss
}
/// TS Room["type"]. "rest" = quiet room right before the boss (no enemies).
enum RoomType: String, CaseIterable, Codable {
  case start, combat, chest, vault, clinic, boss, secret, rest
}
/// TS Room["orbs"][number]["kind"].
enum OrbKind: String, CaseIterable, Codable {
  case curacion, dorado, vital
}

final class Orb: PointObject {
  var x: Double
  var y: Double
  var kind: OrbKind
  /// Objective reward (room modes push `{ ..., sure: true }`).
  var sure: Bool?
  init(x: Double, y: Double, kind: OrbKind, sure: Bool? = nil) {
    self.x = x; self.y = y; self.kind = kind; self.sure = sure
  }
}

final class VaultKey: PointObject {
  var x: Double
  var y: Double
  var sure: Bool?
  init(x: Double, y: Double, sure: Bool? = nil) {
    self.x = x; self.y = y; self.sure = sure
  }
}

struct NullwallWall {
  var side: WallSide
  /// Always a "secret" room with a non-nil `secret`.
  var room: Room
}

final class Room {
  var x: Int
  var y: Int
  var type: RoomType
  /// Objective of a combat room (nil = classic).
  var mode: RoomMode?
  /// Prompt 37 · Which branch the room belongs to on floors 2+.
  var route: Route?
  /// Set the first time the player enters; the map shows unseen rooms differently.
  var seen: Bool?
  var clear: Bool
  var rewarded: Bool
  var chests: [Chest]
  var vaultKeys: [VaultKey]
  /// The room's objective already paid its one-time reward (elite key, mini-boss orb).
  var modePaid: Bool?
  /// Mini-boss fragments already granted (never repeated, even if the orb is owed again).
  var modeBonus: Bool?
  var orbs: [Orb]
  var cover: [Box]
  var template: RoomTemplate?
  var trap: RoomTrapLayout?
  var nullwallWall: NullwallWall?
  var secret: NullwallSecret?

  init(x: Int, y: Int, type: RoomType, clear: Bool, rewarded: Bool = false, chests: [Chest] = [],
       vaultKeys: [VaultKey] = [], orbs: [Orb] = [], cover: [Box] = []) {
    self.x = x; self.y = y; self.type = type; self.clear = clear; self.rewarded = rewarded
    self.chests = chests; self.vaultKeys = vaultKeys; self.orbs = orbs; self.cover = cover
  }
}

let dirs: [(Int, Int)] = [
  (0, -1),
  (1, 0),
  (0, 1),
  (-1, 0),
]

// ─── Prompt 37 · Floor generation: every floor (2+) is a choice between two routes ───
// Rooms sit on an integer grid and ANY two orthogonally adjacent rooms share a door, so every
// placement checks that the new cell touches only its intended parent (no accidental doors).

private struct Cell { var x: Int; var y: Int }
private struct Layout { var rooms: [Room]; var short: [Room]; var long: [Room]; var linear: Bool }

/// TS routeOf result `"short" | "long" | "trunk"`.
enum RouteOf: String, CaseIterable, Codable {
  case short, long, trunk
}

func routeOf(_ room: Room) -> RouteOf? {
  if let route = room.route { return RouteOf(rawValue: route.rawValue) }
  return room.type == .start || room.type == .combat || room.type == .rest || room.type == .boss ? .trunk : nil
}

private func makeRoom(_ x: Int, _ y: Int, _ type: RoomType, _ tier: ChestTier? = nil, _ route: Route? = nil) -> Room {
  let room = Room(x: x, y: y, type: type, clear: type != .combat && type != .boss,
                  chests: tier.map { [createChest($0)] } ?? [])
  if let route { room.route = route }
  return room
}
private func touching(_ rooms: [Room], _ x: Int, _ y: Int) -> [Room] {
  rooms.filter { abs($0.x - x) + abs($0.y - y) == 1 }
}
private func vacant(_ rooms: [Room], _ x: Int, _ y: Int) -> Bool { !rooms.contains { $0.x == x && $0.y == y } }
/// Cells next to `parent` that would touch nothing but `parent`.
private func freeSpots(_ rooms: [Room], _ parent: Room) -> [Cell] {
  dirs.map { Cell(x: parent.x + $0.0, y: parent.y + $0.1) }
    .filter { vacant(rooms, $0.x, $0.y) && touching(rooms, $0.x, $0.y).count == 1 }
}
func footprint(_ cells: [(x: Int, y: Int)]) -> (w: Int, h: Int) {
  let xs = cells.map { $0.x }, ys = cells.map { $0.y }
  return (w: (xs.max() ?? 0) - (xs.min() ?? 0) + 1, h: (ys.max() ?? 0) - (ys.min() ?? 0) + 1)
}
func footprint(_ rooms: [Room]) -> (w: Int, h: Int) { footprint(rooms.map { (x: $0.x, y: $0.y) }) }
private func fits(_ cells: [(x: Int, y: Int)]) -> Bool {
  let f = footprint(cells)
  return f.w <= FLOOR_GEN.maxWidth && f.h <= FLOOR_GEN.maxHeight
}
private func fits(_ rooms: [Room]) -> Bool { fits(rooms.map { (x: $0.x, y: $0.y) }) }
private func shuffle<T>(_ values: [T], _ random: () -> Double) -> [T] {
  var result = values
  var i = result.count - 1
  while i > 0 {
    let j = Int(random() * Double(i + 1))
    result.swapAt(i, j)
    i -= 1
  }
  return result
}
private func pickIndex(_ count: Int, _ random: () -> Double) -> Int { Int(random() * Double(count)) }

/// Hang a room off one of `parents` (tried in order); nil when none has a free side.
@discardableResult
private func attach(_ rooms: inout [Room], _ parents: [Room], _ random: () -> Double,
                    _ type: RoomType, _ tier: ChestTier? = nil, _ route: Route? = nil) -> Room? {
  for parent in parents {
    let spots = freeSpots(rooms, parent)
    if spots.isEmpty { continue }
    let p = spots[pickIndex(spots.count, random)]
    let room = makeRoom(p.x, p.y, type, tier, route)
    rooms.append(room)
    return room
  }
  return nil
}

/// Spread leaves over different parents first.
private func leafParents(_ parents: [Room], _ rooms: [Room], _ random: () -> Double) -> [Room] {
  let free = { (p: Room) in !rooms.contains { ($0.type == .chest || $0.type == .vault) && touching([p], $0.x, $0.y).count == 1 } }
  let shuffled = shuffle(parents, random)
  return shuffled.filter(free) + shuffled.filter { !free($0) }
}

/// Floor 1 (tutorial): one path start → combat… → rest → boss, side rooms hang off it.
private func linearFloor(_ random: () -> Double, _ vault: Bool) -> Layout? {
  let count = CHEST_TUNING.combatRooms[pickIndex(CHEST_TUNING.combatRooms.count, random)]
  var rooms = [makeRoom(0, 0, .start)]
  for i in 0..<(count + 2) {
    let spots = freeSpots(rooms, rooms[rooms.count - 1])
    if spots.isEmpty { return nil }
    let p = spots[pickIndex(spots.count, random)]
    rooms.append(makeRoom(p.x, p.y, i < count ? .combat : i == count ? .rest : .boss))
  }
  let combat = rooms.filter { $0.type == .combat }
  let middle = combat[combat.count / 2]
  if attach(&rooms, [combat[0]], random, .chest, .common) == nil { return nil }
  if attach(&rooms, [middle] + shuffle(combat, random), random, .clinic) == nil { return nil }
  if attach(&rooms, leafParents(combat, rooms, random), random, .chest, .rare) == nil { return nil }
  if vault && attach(&rooms, leafParents(combat, rooms, random), random, .vault, .vault) == nil { return nil }
  return fits(rooms) ? Layout(rooms: rooms, short: [], long: [], linear: true) : nil
}

/// Cells of a w×h rectangle's border, in loop order.
private func ringCells(_ w: Int, _ h: Int) -> [Cell] {
  var cells: [Cell] = []
  for x in 0..<w { cells.append(Cell(x: x, y: 0)) }
  if h > 1 { for y in 1..<h { cells.append(Cell(x: w - 1, y: y)) } }
  var x = w - 2
  while x >= 0 { cells.append(Cell(x: x, y: h - 1)); x -= 1 }
  var y = h - 2
  while y >= 1 { cells.append(Cell(x: 0, y: y)); y -= 1 }
  return cells
}

private enum Variant { case ring8, ring8Trunk, ring10 }
private func pickVariant(_ random: () -> Double) -> Variant {
  let v = FLOOR_GEN.variants
  let entries: [(Variant, Double)] = [(.ring8, v.ring8), (.ring8Trunk, v.ring8Trunk), (.ring10, v.ring10)]
  var roll = random() * entries.reduce(0) { $0 + $1.1 }
  for (variant, weight) in entries {
    roll -= weight
    if roll < 0 { return variant }
  }
  return entries[0].0
}

/// Floors 2+: fork → short route (2 combat) | long route (4–5 combat + loot) → rest → boss.
private func branchFloor(_ random: () -> Double, _ vault: Bool) -> Layout? {
  let variant = pickVariant(random)
  let (w, h) = variant == .ring10 ? (random() < 0.5 ? (4, 3) : (3, 4)) : (3, 3)
  let ring = ringCells(w, h)
  let n = ring.count
  let origin = pickIndex(n, random), step = random() < 0.5 ? 1 : -1
  let at = { (k: Int) -> Cell in ring[(((origin + step * k) % n) + n) % n] }
  var rooms: [Room] = []
  let trunk = variant == .ring8Trunk
  let fork = makeRoom(at(0).x, at(0).y, trunk ? .combat : .start)
  rooms.append(fork)
  let short = [1, 2].map { makeRoom(at($0).x, at($0).y, .combat, nil, .short) }
  let rest = makeRoom(at(3).x, at(3).y, .rest)
  // Long route, walked from the fork: ring cells n-1 … 4.
  let longCells = (0..<(n - 4)).map { at(n - 1 - $0) }
  let inlineChest = variant == .ring10 ? 1 + pickIndex(longCells.count - 2, random) : -1
  let longPath = longCells.enumerated().map { i, c in
    i == inlineChest ? makeRoom(c.x, c.y, .chest, .rare, .long) : makeRoom(c.x, c.y, .combat, nil, .long)
  }
  rooms.append(contentsOf: short)
  rooms.append(contentsOf: longPath)
  rooms.append(rest)
  var start = fork
  if trunk {
    guard let lead = attach(&rooms, [fork], random, .start) else { return nil }
    start = lead
  }
  if attach(&rooms, [rest], random, .boss) == nil { return nil }
  // The Ripperdoc never needs the long route: beside the fork (or the start), else beside the rest room.
  if attach(&rooms, shuffle(trunk ? [fork, start] : [fork], random) + [rest], random, .clinic) == nil { return nil }
  let long = longPath.filter { $0.type == .combat }
  var leaves: [(RoomType, ChestTier)] = [(.chest, .common)]
  if inlineChest < 0 { leaves.append((.chest, .rare)) }
  if vault { leaves.append((.vault, .vault)) }
  for (type, tier) in leaves {
    if attach(&rooms, leafParents(long, rooms, random), random, type, tier, .long) == nil { return nil }
  }
  if !fits(rooms) { return nil }
  // rooms[0] is the start room.
  let ordered = [start] + rooms.filter { $0 !== start }
  return Layout(rooms: ordered, short: short, long: long, linear: false)
}

/// Known-good layouts used if random generation ever runs out of attempts.
private func fallbackFloor(_ level: Int, _ vault: Bool) -> Layout {
  let r = makeRoom
  if level <= 1 {
    var rooms = [r(0, 0, .start, nil, nil), r(1, 0, .combat, nil, nil), r(2, 0, .combat, nil, nil), r(3, 0, .combat, nil, nil),
                 r(4, 0, .combat, nil, nil), r(5, 0, .rest, nil, nil), r(6, 0, .boss, nil, nil), r(1, 1, .chest, .common, nil),
                 r(2, -1, .clinic, nil, nil), r(3, 1, .chest, .rare, nil)]
    if vault { rooms.append(r(4, -1, .vault, .vault, nil)) }
    return Layout(rooms: rooms, short: [], long: [], linear: true)
  }
  let short = [r(0, 2, .combat, nil, .short), r(0, 1, .combat, nil, .short)]
  let long = [r(2, 2, .combat, nil, .long), r(2, 1, .combat, nil, .long),
              r(2, 0, .combat, nil, .long), r(1, 0, .combat, nil, .long)]
  var rooms = [r(1, 2, .start, nil, nil)] + short + long
  rooms += [r(0, 0, .rest, nil, nil), r(-1, 0, .boss, nil, nil), r(1, 3, .clinic, nil, nil),
            r(3, 2, .chest, .common, .long), r(1, -1, .chest, .rare, .long)]
  if vault { rooms.append(r(3, 0, .vault, .vault, .long)) }
  return Layout(rooms: rooms, short: short, long: long, linear: false)
}

private func weightedPick<T>(_ entries: [(T, Double)], _ random: () -> Double) -> T? {
  let total = entries.reduce(0) { $0 + $1.1 }
  if total <= 0 { return nil }
  var roll = random() * total
  for (value, weight) in entries {
    roll -= weight
    if roll < 0 { return value }
  }
  return entries.last?.0
}

/// About one combat room in three gets an objective.
private func assignModes(_ layout: Layout, _ level: Int, _ random: () -> Double) {
  let floorNumber = cycleFloor(level)
  let sector = (floorNumber - 1) / 2
  let combat = layout.rooms.filter { $0.type == .combat }
  var used: [RoomMode: Int] = [:]
  func set(_ room: Room, _ mode: RoomMode) {
    room.mode = mode
    used[mode, default: 0] += 1
  }
  if !layout.linear && !layout.long.isEmpty {
    let long = layout.long
    if floorNumber % 2 == 0 {
      let middle = [(long.count - 1) / 2, Int((Double(long.count - 1) / 2).rounded(.up))]
      set(long[middle[pickIndex(middle.count, random)]], .miniboss)
    }
    let elite = long.filter { $0.mode == nil }
    set(elite[pickIndex(elite.count, random)], .elite)
  }
  let candidates = layout.linear ? Array(combat.dropFirst(FLOOR_GEN.firstFloorSafeRooms)) : combat
  let target = jsRound(Double(combat.count) / 3) + (!layout.linear && random() < FLOOR_GEN.extraModeChance ? 1 : 0)
  var count = combat.filter { $0.mode != nil }.count
  for room in shuffle(candidates, random) {
    if count >= target { break }
    if room.mode != nil { continue }
    if room.route == .short && layout.short.contains(where: { $0.mode != nil }) { continue }
    let nearby = Set(touching(combat, room.x, room.y).map { $0.mode })
    let w = FLOOR_GEN.modeWeights
    let base: [(RoomMode, Double)] = [
      (.waves, w.waves), (.survive, w.survive), (.core, w.core),
      (.cold, sector >= 1 ? FLOOR_GEN.coldWeight[sector] ?? 0 : 0),
    ]
    let entries = base.filter { !nearby.contains($0.0) }
      .map { ($0.0, $0.1 * pow(FLOOR_GEN.repeatPenalty, Double(used[$0.0] ?? 0))) }
    guard let mode = weightedPick(entries, random) else { continue }
    set(room, mode)
    count += 1
  }
}

/// `forceVault` (floor event "Bóveda abierta") guarantees the vault room.
func floor(_ random: () -> Double = rnd, _ level: Int = 1, _ forceVault: Bool = false) -> [Room] {
  let vault = random() < CHEST_TUNING.vaultChance || forceVault
  var layout: Layout?
  var attempt = 0
  while attempt < FLOOR_GEN.attempts && layout == nil {
    layout = level <= 1 ? linearFloor(random, vault) : branchFloor(random, vault)
    attempt += 1
  }
  let final = layout ?? fallbackFloor(level, vault)
  assignModes(final, level, random)
  furnishCombatRooms(final.rooms.filter { $0.type == .combat }, level, random)
  return addNullwallRoom(final.rooms, level, random)
}

func createChest(_ tier: ChestTier, _ x: Double = W / 2, _ y: Double = H / 2) -> Chest {
  Chest(x: x, y: y, tier: tier, opened: false)
}

private func addNullwallRoom(_ rooms: [Room], _ level: Int, _ random: () -> Double) -> [Room] {
  if level < NULLWALL_ROOM.firstFloor || random() >= NULLWALL_ROOM.chance { return rooms }
  typealias Spot = (parent: Room, x: Int, y: Int, side: WallSide)
  func positions(_ parents: [Room]) -> [Spot] {
    parents.flatMap { parent in
      dirs.enumerated().compactMap { side, d -> Spot? in
        let x = parent.x + d.0, y = parent.y + d.1
        let adjacent = rooms.filter { abs($0.x - x) + abs($0.y - y) <= 1 }
        return adjacent.count == 1 && adjacent[0] === parent ? (parent, x, y, side) : nil
      }
    }
  }
  // Prefer walls that keep the revealed room inside the minimap footprint.
  func inside(_ list: [Spot]) -> [Spot] {
    let cells = rooms.map { (x: $0.x, y: $0.y) }
    let fitting = list.filter { fits(cells + [(x: $0.x, y: $0.y)]) }
    return fitting.isEmpty ? list : fitting
  }
  let combatWalls = inside(positions(rooms.filter { $0.type == .combat }))
  let walls = !combatWalls.isEmpty ? combatWalls : inside(positions(rooms.filter { $0.type != .boss }))
  if walls.isEmpty { return rooms }
  let pick = walls[pickIndex(walls.count, random)]
  let chest = createChest(.vault, NULLWALL_ROOM.chest.x, NULLWALL_ROOM.chest.y)
  chest.free = true
  let secret = Room(x: pick.x, y: pick.y, type: .secret, clear: true, chests: [chest])
  secret.secret = NullwallSecret(visible: false, fragmentsTaken: false, terminalRead: false)
  pick.parent.nullwallWall = NullwallWall(side: pick.side, room: secret)
  return rooms + [secret]
}

func nullwallWallPoint(_ side: WallSide) -> Point {
  let inset = NULLWALL_ROOM.wallInset
  return Point(x: [W / 2, W - inset, W / 2, inset][side], y: [inset, H / 2, H - inset, H / 2][side])
}

func rollCombatChest(_ random: () -> Double = rnd) -> Bool {
  random() < CHEST_TUNING.combatDropChance
}

struct FloorDebugSummary {
  var floors = 100, common = 0, rare = 0, vaults = 0, combatRooms = 0, combatDrops = 0
}
@discardableResult
func floorDebug() -> FloorDebugSummary {
  var summary = FloorDebugSummary()
  for _ in 0..<summary.floors {
    for room in floor() {
      for chest in room.chests {
        switch chest.tier {
        case .vault: summary.vaults += 1
        case .common: summary.common += 1
        case .rare: summary.rare += 1
        }
      }
      if room.type == .combat {
        summary.combatRooms += 1
        if rollCombatChest() { summary.combatDrops += 1 }
      }
    }
  }
  print("[KERNEL] Generación de cofres", summary)
  return summary
}

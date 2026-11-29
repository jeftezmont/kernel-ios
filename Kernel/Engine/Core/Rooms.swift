import Foundation

// Port of src/levels/rooms.ts.

/// TS `RoomTemplate = GenericRoomTemplate | SectorRoomTemplate`.
enum RoomTemplate: Hashable {
  case generic(GenericRoomTemplate)
  case sector(SectorRoomTemplate)

  var rawValue: String {
    switch self {
    case .generic(let t): return t.rawValue
    case .sector(let t): return t.rawValue
    }
  }
  init?(rawValue: String) {
    if let t = SectorRoomTemplate(rawValue: rawValue) { self = .sector(t) }
    else if let t = GenericRoomTemplate(rawValue: rawValue) { self = .generic(t) }
    else { return nil }
  }
}

private func coverOf(_ template: RoomTemplate) -> [Box] {
  switch template {
  case .sector(let t): return SECTOR_ROOM_TEMPLATES[t] ?? []
  case .generic(let t): return ROOM_TEMPLATES.cover[t]
  }
}

/// TS `Axis = "x" | "y"`.
enum Axis: String, CaseIterable, Codable {
  case x, y
}

struct StreamLane: Equatable {
  var area: Box
  var axis: Axis
  var direction: Double
}

/// TS `RoomTrapLayout` union, flattened: only the field(s) of `kind` are meaningful
/// (laser → gates, stream → lanes, vent/mines → points, glitch → tiles).
struct RoomTrapLayout {
  var kind: RoomTrapKind
  var gates: [Box] = []
  var lanes: [StreamLane] = []
  var points: [Point] = []
  var tiles: [Box] = []
}

private func shuffled<T>(_ values: [T], _ random: () -> Double) -> [T] {
  var result = values
  var i = result.count - 1
  while i > 0 {
    let j = Int(random() * Double(i + 1))
    result.swapAt(i, j)
    i -= 1
  }
  return result
}

private func clearOfCover(_ cover: [Box], _ point: Point, _ margin: Double) -> Bool {
  let x = point.x, y = point.y
  return cover.allSatisfy { box in
    x + margin <= box.x || x - margin >= box.x + box.w || y + margin <= box.y || y - margin >= box.y + box.h
  }
}

func combatRewardPosition(_ room: Room) -> Point {
  let center = Point(x: W / 2, y: H / 2)
  return clearOfCover(room.cover, center, ROOM_TEMPLATES.rewardClearance)
    ? center : Point(x: center.x, y: center.y - ROOM_TEMPLATES.rewardOffset)
}

private func stripe(_ axis: Axis, _ position: Double, _ halfWidth: Double) -> Box {
  axis == .x
    ? Box(x: 0, y: H * position - halfWidth, w: W, h: halfWidth * 2)
    : Box(x: W * position - halfWidth, y: 0, w: halfWidth * 2, h: H)
}

private let traps = TRAP_TUNING

private func emptyAnchors(_ cover: [Box], _ clearance: Double, _ random: () -> Double) -> [Point] {
  let positions = traps.anchors.x.flatMap { x in traps.anchors.y.map { y in Point(x: W * x, y: H * y) } }
  return shuffled(positions.filter { clearOfCover(cover, $0, clearance) }, random)
}

private func rollTrap(_ room: Room, _ sector: Sector, _ random: () -> Double) -> RoomTrapLayout {
  let kinds = traps.kindsBySector[sector.palette] ?? [.laser]
  let kind = kinds[Int(random() * Double(kinds.count))]
  if kind == .laser || kind == .stream {
    let axis: Axis = random() < traps.horizontalChance ? .x : .y
    if kind == .laser {
      return RoomTrapLayout(kind: kind, gates: traps.laser.positions.map { stripe(axis, $0, traps.laser.halfWidth) })
    }
    return RoomTrapLayout(kind: kind, lanes: traps.stream.positions.enumerated().map { i, position in
      StreamLane(area: stripe(axis, position, traps.stream.halfWidth), axis: axis, direction: i == 0 ? 1 : -1)
    })
  }
  if kind == .glitch {
    let size = traps.glitch.size, count = traps.glitch.count
    let tiles = emptyAnchors(room.cover, size / 2 + traps.anchors.clearance, random).prefix(count)
      .map { Box(x: $0.x - size / 2, y: $0.y - size / 2, w: size, h: size) }
    return RoomTrapLayout(kind: kind, tiles: Array(tiles))
  }
  let anchors = emptyAnchors(room.cover, traps.anchors.clearance, random)
  if kind == .vent { return RoomTrapLayout(kind: kind, points: Array(anchors.prefix(traps.vent.count))) }
  guard let first = anchors.first else { return RoomTrapLayout(kind: kind, points: []) }
  let separated = anchors.dropFirst().filter { hypot($0.x - first.x, $0.y - first.y) >= traps.mines.radius * 2 }
  return RoomTrapLayout(kind: kind, points: [first] + separated.prefix(max(0, traps.mines.count - 1)))
}

/// Combat rooms must come in path order (floor-1 trap grace uses the index).
func furnishCombatRooms(_ rooms: [Room], _ level: Int, _ random: () -> Double) {
  let templates = GenericRoomTemplate.allCases
  let firstHalf = level % 2 == 1
  let group = ROOM_TEMPLATES.templatesPerHalf
  // Generic templates: three complementary ones per floor so every sector still shows all six.
  let core = firstHalf ? Array(templates.prefix(group)) : Array(templates.dropFirst(group))
  let extra = firstHalf ? Array(templates.dropFirst(group)) : Array(templates.prefix(group))
  let combat = rooms.filter { $0.type == .combat }
  let sector = sectorAt(level)
  // Prompt 37 · At least ~60 % of the rooms use the sector's own geometry.
  let sectorIndex = SECTORS.firstIndex(of: sector) ?? -1
  let own: [SectorRoomTemplate] = sectorIndex >= 0 && sectorIndex < SECTOR_TEMPLATE_SETS.count ? SECTOR_TEMPLATE_SETS[sectorIndex] : []
  let ownCount = min(combat.count, Int((Double(combat.count) * FLOOR_GEN.sectorTemplateShare).rounded(.up)))
  var ownPicks: [RoomTemplate] = []
  while ownPicks.count < ownCount && !own.isEmpty { ownPicks += shuffled(own, random).map { .sector($0) } }
  let genericPool = shuffled(core, random) + shuffled(extra, random)
  let generic = shuffled(Array(genericPool.prefix(max(0, combat.count - ownCount))).map { RoomTemplate.generic($0) }, random)
  let choices = shuffled(Array(ownPicks.prefix(ownCount)) + generic, random)
  for (index, room) in combat.enumerated() {
    let template = index < choices.count ? choices[index] : .generic(.open)
    room.template = template
    room.cover = coverOf(template)
    if (level >= traps.regularFloor || index >= traps.earlySafeRooms) && random() < traps.spawnChance {
      room.trap = rollTrap(room, sector, random)
    }
  }
}

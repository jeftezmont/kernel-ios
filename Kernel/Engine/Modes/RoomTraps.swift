import Foundation

// Port of src/game/roomTraps.ts
//
// Swift note: the TS `RoomTrap` is a discriminated union `{ age } & (laser | stream | vent | mines | glitch)`
// mutated in place by the sim (kept in a WeakMap per room). Here it is one `final class` with `kind`
// (Catalog's `RoomTrapKind`) and the per-kind fields; only the fields of its kind are meaningful.

final class Gate {
  let area: Box
  var playerHit: Bool
  var foesHit: Set<Int>
  init(area: Box, playerHit: Bool = false, foesHit: Set<Int> = []) {
    self.area = area
    self.playerHit = playerHit
    self.foesHit = foesHit
  }
}

final class Mine {
  let center: Point
  var detonateAt: Double?
  var spentAt: Double?
  init(center: Point, detonateAt: Double? = nil, spentAt: Double? = nil) {
    self.center = center
    self.detonateAt = detonateAt
    self.spentAt = spentAt
  }
}

final class Tile {
  let area: Box
  var hitAt: Double?
  var spentAt: Double?
  init(area: Box, hitAt: Double? = nil, spentAt: Double? = nil) {
    self.area = area
    self.hitAt = hitAt
    self.spentAt = spentAt
  }
}

final class RoomTrap {
  let kind: RoomTrapKind
  var age: Double
  // laser
  var gates: [Gate] = []
  var cycle: Int = 0
  // stream
  var lanes: [StreamLane] = []
  // vent
  var points: [Point] = []
  var nextPulse: Double = 0
  var lastPulse: Double?
  // mines
  var mines: [Mine] = []
  // glitch
  var tiles: [Tile] = []

  init(kind: RoomTrapKind, age: Double = 0) {
    self.kind = kind
    self.age = age
  }
}

private let traps = TRAP_TUNING

private func inBox(_ point: Point, _ box: Box) -> Bool {
  point.x >= box.x && point.x <= box.x + box.w && point.y >= box.y && point.y <= box.y + box.h
}
private func inRadius(_ point: Point, _ center: Point, _ radius: Double) -> Bool {
  distance(point, center) <= radius
}
private func activeFoe(_ foe: Foe) -> Bool { foe.hp > 0 && foe.spawn <= 0 }
private func pos(_ foe: Foe) -> Point { Point(x: foe.x, y: foe.y) }

func createRoomTrap(_ layout: RoomTrapLayout) -> RoomTrap {
  let trap = RoomTrap(kind: layout.kind, age: 0)
  switch layout.kind {
  case .laser:
    trap.cycle = 0
    trap.gates = layout.gates.map { Gate(area: $0) }
  case .stream:
    trap.lanes = layout.lanes
  case .vent:
    trap.points = layout.points
    trap.nextPulse = traps.vent.interval
  case .mines:
    trap.mines = layout.points.map { Mine(center: $0) }
  case .glitch:
    trap.tiles = layout.tiles.map { Tile(area: $0) }
  }
  return trap
}

/// "active" | "warning" | "idle"
enum LaserPhase: String, CaseIterable, Codable {
  case active, warning, idle
}

func laserPhase(_ age: Double) -> LaserPhase {
  let on = traps.laser.on, off = traps.laser.off
  let phase = jsMod(age, on + off)
  if phase >= off { return .active }
  return phase >= off - traps.warning ? .warning : .idle
}

/// JS `%` on numbers (sign follows the dividend).
private func jsMod(_ a: Double, _ b: Double) -> Double { a.truncatingRemainder(dividingBy: b) }

private func occupied(_ g: Game, _ contains: (Point) -> Bool) -> Bool {
  contains(g.p.point) || g.foes.contains { activeFoe($0) && contains(pos($0)) }
}

private func damageArea(_ g: Game, _ contains: (Point) -> Bool, _ gate: Gate? = nil) {
  let color = SECTOR_PALETTES[g.sector.palette].accent
  if !(gate?.playerHit ?? false) && g.inv <= 0 && contains(g.p.point) {
    if let gate { gate.playerHit = true }
    g.hurt(traps.playerDamage, true)
  }
  if g.state != .play { return }
  for foe in Array(g.foes) {
    if !activeFoe(foe) || gate?.foesHit.contains(foe.id) == true || !contains(pos(foe)) { continue }
    gate?.foesHit.insert(foe.id)
    g.hitWithTrap(foe, traps.enemyDamage, color)
    if g.state != .play { return }
  }
}

func advanceRoomTrap(_ g: Game, _ trap: RoomTrap, _ dt: Double) {
  trap.age += dt
  let age = trap.age
  switch trap.kind {
  case .laser:
    if laserPhase(age) != .active { return }
    let cycle = Int((age / (traps.laser.on + traps.laser.off)).rounded(.down))
    if cycle != trap.cycle {
      trap.cycle = cycle
      for gate in trap.gates {
        gate.playerHit = false
        gate.foesHit.removeAll()
      }
    }
    for gate in trap.gates {
      damageArea(g, { inBox($0, gate.area) }, gate)
      if g.state != .play { return }
    }
  case .stream:
    let activeTime = min(dt, age - traps.warning)
    if activeTime <= 0 { return }
    for lane in trap.lanes {
      let push = lane.direction * traps.stream.speed * activeTime
      let dx = lane.axis == .x ? push : 0
      let dy = lane.axis == .y ? push : 0
      if inBox(g.p.point, lane.area) { mgMove(g, g.p, dx, dy) }
      for foe in g.foes where activeFoe(foe) && inBox(pos(foe), lane.area) {
        mgMove(g, foe, dx, dy)
      }
    }
  case .vent:
    let interval = traps.vent.interval, cooling = traps.vent.cooling, radius = traps.vent.radius
    while age >= trap.nextPulse {
      trap.lastPulse = trap.nextPulse
      trap.nextPulse += interval
      if trap.points.contains(where: { inRadius(g.p.point, $0, radius) }) { mgTemp(g, -cooling) }
    }
  case .mines:
    let armDelay = traps.mines.armDelay, radius = traps.mines.radius, warning = traps.mines.warning
    if age < armDelay { return }
    for mine in trap.mines {
      if mine.spentAt != nil { continue }
      let contains = { (point: Point) in inRadius(point, mine.center, radius) }
      if let detonateAt = mine.detonateAt {
        if age >= detonateAt {
          mine.spentAt = age
          damageArea(g, contains)
          if g.state != .play { return }
        }
      } else if occupied(g, contains) {
        mine.detonateAt = age + warning
      }
    }
  case .glitch:
    for tile in trap.tiles {
      if let spentAt = tile.spentAt, age < spentAt + traps.glitch.resetTime { continue }
      let contains = { (point: Point) in inBox(point, tile.area) }
      if let hitAt = tile.hitAt {
        if age >= hitAt {
          tile.hitAt = nil
          tile.spentAt = age
          damageArea(g, contains)
          if g.state != .play { return }
        }
      } else if occupied(g, contains) {
        tile.hitAt = age + traps.glitch.warning
      }
    }
  }
}

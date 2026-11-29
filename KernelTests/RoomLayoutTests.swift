import Testing
@testable import Kernel

// Room scale (ROOM_SCALE) checks: every generated room keeps its cover, spawns and furniture inside
// the bigger W×H room, clear of the door approaches and of each other; every sector boss runs.

@MainActor
struct RoomLayoutTests {
  /// Floors 1…8 plus a few endless floors (cycleFloor wraps them onto the same sectors).
  static let levels = Array(1...8) + [9, 12, 16]
  static let floorsPerLevel = 60

  private func inside(_ x: Double, _ y: Double, margin: Double = 0) -> Bool {
    x >= margin && x <= W - margin && y >= margin && y <= H - margin
  }

  private func overlaps(_ a: Box, _ b: Box) -> Bool {
    a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
  }

  private func inCover(_ cover: [Box], _ x: Double, _ y: Double, _ r: Double = 0) -> Bool {
    cover.contains { x > $0.x - r && x < $0.x + $0.w + r && y > $0.y - r && y < $0.y + $0.h + r }
  }

  /// The four door approaches: door width (plus a player radius) and rs(100) deep from each wall.
  private var doorApproaches: [Box] {
    let half = DOOR_HALF_WIDTH + 11, depth = rs(100)
    return [
      Box(x: W / 2 - half, y: 0, w: half * 2, h: depth),
      Box(x: W - depth, y: H / 2 - half, w: depth, h: half * 2),
      Box(x: W / 2 - half, y: H - depth, w: half * 2, h: depth),
      Box(x: 0, y: H / 2 - half, w: depth, h: half * 2),
    ]
  }

  /// Where crossDoor puts the player (38 from the wall, centred on the door).
  private var entryPoints: [Point] {
    [Point(x: W / 2, y: 38), Point(x: W - 38, y: H / 2), Point(x: W / 2, y: H - 38), Point(x: 38, y: H / 2)]
  }

  @Test func roomScaleIsApplied() {
    #expect(abs(W - 1080 * ROOM_SCALE) < 0.001)
    #expect(abs(H - 600 * ROOM_SCALE) < 0.001)
    #expect(MAX_ROOM_MOBS == 19)
  }

  @Test func coverStaysInsideAndOffTheDoors() {
    var checked = 0
    for level in Self.levels {
      for _ in 0..<Self.floorsPerLevel {
        for room in Kernel.floor(rnd, level, false) {
          for b in room.cover {
            checked += 1
            #expect(b.w > 0 && b.h > 0)
            #expect(b.x >= 0 && b.y >= 0 && b.x + b.w <= W && b.y + b.h <= H,
                    "cover \(b) outside the room (\(room.template?.rawValue ?? "-"), floor \(level))")
            for door in doorApproaches {
              #expect(!overlaps(b, door), "cover \(b) blocks a door approach (\(room.template?.rawValue ?? "-"))")
            }
            for e in entryPoints {
              #expect(!inCover([b], e.x, e.y, 11), "cover \(b) sits on an entry point")
            }
          }
          if room.type == .combat {
            let reward = combatRewardPosition(room)
            #expect(inside(reward.x, reward.y, margin: 40))
            #expect(!inCover(room.cover, reward.x, reward.y, 11), "reward inside cover (\(room.template?.rawValue ?? "-"))")
          }
          for chest in room.chests {
            #expect(inside(chest.x, chest.y, margin: 40))
            #expect(!inCover(room.cover, chest.x, chest.y, 11))
          }
          if let trap = room.trap {
            for p in trap.points { #expect(inside(p.x, p.y)); #expect(!inCover(room.cover, p.x, p.y)) }
            for t in trap.tiles { #expect(t.x >= 0 && t.y >= 0 && t.x + t.w <= W && t.y + t.h <= H) }
            for g in trap.gates { #expect(g.x >= 0 && g.y >= 0 && g.x + g.w <= W + 0.001 && g.y + g.h <= H + 0.001) }
            for l in trap.lanes { #expect(l.area.x >= 0 && l.area.y >= 0 && l.area.x + l.area.w <= W + 0.001 && l.area.y + l.area.h <= H + 0.001) }
          }
        }
      }
    }
    #expect(checked > 1000)
  }

  @Test func furnitureIsInsideTheRoom() {
    let n = NULLWALL_ROOM
    #expect(inside(n.chest.x, n.chest.y, margin: 40))
    #expect(inside(n.fragments.x, n.fragments.y, margin: 40))
    #expect(inside(n.terminal.x, n.terminal.y, margin: 40))
    let counter = RIPPERDOC_COUNTER
    #expect(counter.x > 40 && counter.y > 40 && counter.x + counter.w < W - 40 && counter.y + counter.h < H - 40)
    #expect(inside(RIPPERDOC_INTERCOM.x, RIPPERDOC_INTERCOM.y, margin: 40))
    // The intercom is the counter's front edge (same as the web game), so it may touch the box.
    #expect(abs(RIPPERDOC_INTERCOM.y - (counter.y + counter.h)) < 12)
    #expect(inside(W / 2, SHOP_TUNING.npcY, margin: 40))
    for side in 0..<4 {
      let p = nullwallWallPoint(side)
      #expect(inside(p.x, p.y))
    }
    // The ripperdoc can be reached from the door below the counter (nearRipperdoc's spot).
    #expect(nearRipperdoc(roomType: .clinic, p: Point(x: W / 2, y: counter.y + counter.h + 12)))
  }

  @Test func spawnsAreInsideAndOutOfCover() {
    let g = Game(save: readSave(), floorNumber: 1)
    var spawned = 0
    for level in Self.levels {
      g.level = level
      for _ in 0..<12 {
        g.rooms = Kernel.floor(rnd, level, false)
        for room in g.rooms where room.type == .combat || room.type == .boss {
          room.clear = false
          g.enter(room, W / 2, H - 38)
          for f in g.foes {
            spawned += 1
            #expect(inside(f.x, f.y), "foe \(f.k) at (\(f.x), \(f.y)) outside the room, floor \(level)")
            #expect(!g.solid(f.x, f.y, 0), "foe \(f.k) inside cover (\(room.template?.rawValue ?? "-")), floor \(level)")
          }
          for chest in room.chests { #expect(!g.solid(chest.x, chest.y, 0)) }
        }
      }
    }
    #expect(spawned > 500)
  }

  @Test func bigRoomsGetMoreMobs() {
    // 9 is combatGroup's maximum: medio ×1.35, assisted ×1.3, room scale ×1.15 → 18; Difícil hits the 19 cap.
    let group = Array(repeating: Kind.sentry, count: 9)
    #expect(scaleGroup(group, .medio, ASSIST_MOBS).count == 18)
    #expect(scaleGroup(group, .dificil, ASSIST_MOBS).count == MAX_ROOM_MOBS)
    #expect(scaleGroup(Array(repeating: Kind.sentry, count: 5), .medio).count == 8)
  }

  @Test(arguments: Array(1...8))
  func sectorBossRuns(level: Int) {
    let g = Game(save: readSave(), floorNumber: 1)
    g.level = level - 1
    g.next()
    #expect(g.level == level)
    guard let boss = g.rooms.first(where: { $0.type == .boss }) else {
      Issue.record("no boss room on floor \(level)")
      return
    }
    g.enter(boss, W / 2, H - 38)
    #expect(g.foes.contains { $0.k == .boss } || !g.encounters.isEmpty)
    let input = Input()
    var stepped = 0
    for frame in 0..<(60 * 8) {
      g.hp = g.maxHp
      if g.state != .play { break }
      g.step(STEP, input)
      stepped += 1
      if frame % 60 == 0 {
        for f in g.foes where f.hp > 0 {
          #expect(f.x.isFinite && f.y.isFinite)
          #expect(f.x >= -1 && f.x <= W + 1 && f.y >= -1 && f.y <= H + 1, "\(g.bossId) foe \(f.k) left the room")
        }
      }
    }
    #expect(stepped >= 60 * 4, "\(g.bossId): only \(stepped) frames before state \(g.state)")
  }
}

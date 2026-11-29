import Foundation
import Testing
@testable import Kernel

// Headless balance probe: a simple bot plays whole floors (every combat room, then the boss) through
// Game.step and the numbers are written to /tmp/kernel-balance-<label>.txt.
//
// By default it runs a tiny smoke pass (a couple of rooms, a few seconds) so the normal test run
// stays cheap. The full probe runs when KERNEL_BALANCE is set in the test environment
// (`TEST_RUNNER_KERNEL_BALANCE=<label> xcodebuild … test`) or when /tmp/kernel-balance-run exists
// (its first line is the label, optional second and third lines the floors per level and the extra
// boss-only fights per level; KERNEL_BALANCE_FLOORS / KERNEL_BALANCE_BOSSES do the same).
//
// The player never dies (HP is topped up to 1000 at every room); damage is counted as hearts lost,
// and a room where the bot lost ≥ PROGRESSION.playerHp hearts is counted as a "lethal" room.
// Game.init/kill/clear write the save (runs, kills, fragments…): the probe snapshots the save in
// UserDefaults first and restores it at the end, so the simulator's save is left as it was.

private struct ProbeConfig {
  let full: Bool
  let label: String
  let floorsPerLevel: Int
  let bossRunsPerLevel: Int

  static func read() -> ProbeConfig {
    let env = ProcessInfo.processInfo.environment
    var label = env["KERNEL_BALANCE"]
    var floors = Int(env["KERNEL_BALANCE_FLOORS"] ?? "")
    var bossRuns = Int(env["KERNEL_BALANCE_BOSSES"] ?? "")
    if label == nil, let text = try? String(contentsOfFile: "/tmp/kernel-balance-run", encoding: .utf8) {
      let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
      label = lines.first.map { $0.isEmpty ? "run" : $0 } ?? "run"
      if lines.count > 1 { floors = Int(lines[1]) }
      if lines.count > 2 { bossRuns = Int(lines[2]) }
    }
    guard let label else { return ProbeConfig(full: false, label: "smoke", floorsPerLevel: 1, bossRunsPerLevel: 0) }
    return ProbeConfig(full: true, label: label, floorsPerLevel: floors ?? 4, bossRunsPerLevel: bossRuns ?? floors ?? 4)
  }
}

struct RoomResult {
  let difficulty: Difficulty
  let level: Int
  let mode: String
  let trap: String
  let mobs: Int
  let time: Double
  let damage: Int
  let trapHits: Int
  let kills: Int
  let timedOut: Bool
}

struct BossResult {
  let difficulty: Difficulty
  let boss: String
  let time: Double
  let damage: Int
  let timedOut: Bool
}

/// The bot: aims like aim assist (nearest enemy), fires when in auto-fire range, keeps a preferred
/// distance while strafing, sidesteps incoming bullets and hunter/boss lunges, avoids telegraphed
/// trap areas, blinks when a hit is imminent and uses PEM when swarmed by bullets.
@MainActor
final class BalanceBot {
  private var side: Double = 1
  private var sideTimer: Double = 0
  private var stuckTimer: Double = 0
  private var lastPos = Point(x: 0, y: 0)

  struct Decision {
    var input: Input
    var blink: Bool
    var pem: Bool
  }

  func decide(_ g: Game, _ dt: Double) -> Decision {
    let p = Point(x: g.p.x, y: g.p.y)
    sideTimer -= dt
    if sideTimer <= 0 { side = -side; sideTimer = 1.6 + Double.random(in: 0..<1.6) }
    stuckTimer += dt
    if stuckTimer > 0.6 {
      if hypot(p.x - lastPos.x, p.y - lastPos.y) < 20 { side = -side }
      lastPos = p
      stuckTimer = 0
    }

    let target = pickTarget(g)
    var mx = 0.0, my = 0.0

    // 1 · Spacing: keep ~230 from the nearest live foe while strafing around it.
    var nearest: Foe?, nearestD = Double.infinity
    for f in g.foes where f.hp > 0 {
      let d = hypot(f.x - p.x, f.y - p.y)
      if d < nearestD { nearest = f; nearestD = d }
    }
    if let f = nearest, nearestD > 0 {
      let ux = (f.x - p.x) / nearestD, uy = (f.y - p.y) / nearestD
      let radial = clamp((nearestD - 230) / 120, -1, 1)
      mx += ux * radial - uy * 0.6 * side
      my += uy * radial + ux * 0.6 * side
    }
    // 2 · Personal space from every foe body.
    for f in g.foes where f.hp > 0 {
      let d = hypot(f.x - p.x, f.y - p.y)
      let reach = f.k == .boss ? 140.0 : 90.0
      if d < reach && d > 0 {
        let k = (reach - d) / reach * 2
        mx += (p.x - f.x) / d * k
        my += (p.y - f.y) / d * k
      }
    }
    // 3 · Walls.
    let b = g.bounds, margin = 90.0
    if p.x - b.left < margin { mx += (margin - (p.x - b.left)) / margin * 1.5 }
    if b.right - p.x < margin { mx -= (margin - (b.right - p.x)) / margin * 1.5 }
    if p.y - b.top < margin { my += (margin - (p.y - b.top)) / margin * 1.5 }
    if b.bottom - p.y < margin { my -= (margin - (b.bottom - p.y)) / margin * 1.5 }
    // 4 · Telegraphed trap areas.
    if let trap = g.roomTrap { avoidTrap(trap, p, &mx, &my) }

    // 5 · Bullets and lunges.
    var dodgeX = 0.0, dodgeY = 0.0, imminent = false, close = 0
    func threat(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ life: Double, _ radius: Double) {
      let rx = x - p.x, ry = y - p.y
      let v2 = vx * vx + vy * vy
      if v2 == 0 { return }
      let tca = min(life, -(rx * vx + ry * vy) / v2)
      if tca < 0 || tca > 0.8 { return }
      let cx = rx + vx * tca, cy = ry + vy * tca
      let miss = hypot(cx, cy)
      if miss > radius + 16 { return }
      let w = 1 / (tca + 0.06)
      // Move away from where the bullet will pass; dead-centre → sidestep perpendicular.
      var ax = -cx, ay = -cy
      if miss < 2 { let s = sqrt(v2); ax = -vy / s * side; ay = vx / s * side }
      let len = hypot(ax, ay)
      dodgeX += ax / len * w
      dodgeY += ay / len * w
      if tca < 0.14 && miss < radius + 4 { imminent = true }
    }
    for s in g.shots where s.foe && s.life > 0 && s.type != "haz" {
      threat(s.x, s.y, s.vx, s.vy, s.life, 14)
      if hypot(s.x - p.x, s.y - p.y) < 80 { close += 1 }
    }
    for f in g.foes where f.hp > 0 && f.k == .hunter && f.charge > 0 && f.charge < 0.6 {
      threat(f.x, f.y, cos(f.angle) * 690, sin(f.angle) * 690, 0.4, 26)
    }
    if hypot(dodgeX, dodgeY) > 0 {
      let l = hypot(dodgeX, dodgeY)
      mx = mx * 0.3 + dodgeX / l * 2
      my = my * 0.3 + dodgeY / l * 2
    }

    // Steer around cover.
    var dx = mx, dy = my
    let len = hypot(dx, dy)
    if len > 0.05 {
      dx /= len; dy /= len
      if g.solid(p.x + dx * 28, p.y + dy * 28, 11) {
        for turn in [0.6, -0.6, 1.2, -1.2, 1.8, -1.8] {
          let a = atan2(dy, dx) + turn * side
          if !g.solid(p.x + cos(a) * 28, p.y + sin(a) * 28, 11) { dx = cos(a); dy = sin(a); break }
        }
      }
    } else { dx = 0; dy = 0 }

    let aim: Point
    if let target { aim = Point(x: target.x, y: target.y) }
    else { aim = Point(x: p.x + cos(g.aim) * 10000, y: p.y + sin(g.aim) * 10000) }
    let fire = target.map { autoAimInRange(g, $0) } ?? false
    let input = Input(dx: dx, dy: dy, aim: aim, fire: fire)
    let blink = imminent && g.blinkCD <= 0 && g.vent <= 0
    let pem = close >= 3 && g.emp > 0
    return Decision(input: input, blink: blink, pem: pem)
  }

  /// Aim assist's pick, except that (like a player would) it skips foes that take no damage right
  /// now (Botnet core behind its drones) and focuses a NÚCLEO objective's node when it is in range.
  private func pickTarget(_ g: Game) -> Foe? {
    func factor(_ f: Foe) -> Double { g.encounters.compactMap { $0.damageFactor?(g, f) }.min() ?? 1 }
    func live(_ f: Foe) -> Bool { f.hp > 0 && f.spawn <= 0 }
    if let core = g.encounters.first(where: { ($0 as? RoomModeEncounter)?.mode == .core }),
       let node = g.foes.first(where: { live($0) && $0.k == .node && core.radius?($0) != nil }),
       autoAimInRange(g, node) {
      return node
    }
    if let auto = autoAimTarget(g), factor(auto) > 0 { return auto }
    return g.foes.filter { live($0) && factor($0) > 0 }
      .min { hypot($0.x - g.p.x, $0.y - g.p.y) < hypot($1.x - g.p.x, $1.y - g.p.y) }
  }

  private func avoidTrap(_ trap: RoomTrap, _ p: Point, _ mx: inout Double, _ my: inout Double) {
    func pushOut(_ box: Box, _ pad: Double, _ k: Double) {
      let inside = p.x > box.x - pad && p.x < box.x + box.w + pad && p.y > box.y - pad && p.y < box.y + box.h + pad
      if !inside { return }
      let left = p.x - (box.x - pad), right = box.x + box.w + pad - p.x
      let top = p.y - (box.y - pad), bottom = box.y + box.h + pad - p.y
      let m = min(left, right, top, bottom)
      if m == left { mx -= k } else if m == right { mx += k } else if m == top { my -= k } else { my += k }
    }
    switch trap.kind {
    case .laser:
      if laserPhase(trap.age) != .idle { for gate in trap.gates { pushOut(gate.area, 14, 3) } }
    case .mines:
      for mine in trap.mines where mine.spentAt == nil {
        let r = TRAP_TUNING.mines.radius + 16
        let d = hypot(p.x - mine.center.x, p.y - mine.center.y)
        if d < r && d > 0 {
          let k = mine.detonateAt != nil ? 3.0 : 0.8
          mx += (p.x - mine.center.x) / d * k
          my += (p.y - mine.center.y) / d * k
        }
      }
    case .glitch:
      for tile in trap.tiles where tile.spentAt == nil || trap.age >= tile.spentAt! + TRAP_TUNING.glitch.resetTime {
        pushOut(tile.area, 12, tile.hitAt != nil ? 3 : 0.8)
      }
    case .stream, .vent:
      break
    }
  }
}

/// True when this step's damage came from the room trap that just fired.
@MainActor
private func trapFired(_ g: Game) -> Bool {
  guard let trap = g.roomTrap else { return false }
  let p = Point(x: g.p.x, y: g.p.y)
  func inBox(_ b: Box) -> Bool { p.x >= b.x && p.x <= b.x + b.w && p.y >= b.y && p.y <= b.y + b.h }
  switch trap.kind {
  case .laser: return laserPhase(trap.age) == .active && trap.gates.contains { inBox($0.area) }
  case .mines:
    return trap.mines.contains { $0.spentAt == trap.age && hypot(p.x - $0.center.x, p.y - $0.center.y) <= TRAP_TUNING.mines.radius }
  case .glitch: return trap.tiles.contains { $0.spentAt == trap.age && inBox($0.area) }
  case .stream, .vent: return false
  }
}

@MainActor
struct BalanceProbe {
  let roomTimeout: Double
  let bossTimeout: Double
  var rooms: [RoomResult] = []
  var bosses: [BossResult] = []

  private let fullHp = 1000

  /// Steps the bot until `done` or the timeout; returns (seconds, hearts lost, trap hits, timed out).
  private func fight(_ g: Game, _ bot: BalanceBot, _ timeout: Double, _ done: () -> Bool) -> (Double, Int, Int, Bool) {
    g.maxHp = fullHp
    g.hp = fullHp
    g.armor = 0
    var t = 0.0, damage = 0, trapHits = 0
    while t < timeout {
      if done() || g.state != .play { break }
      let d = bot.decide(g, STEP)
      if d.blink { g.blink(d.input) }
      if d.pem { g.pulse() }
      let before = g.hp
      g.step(STEP, d.input)
      if g.hp < before {
        damage += before - g.hp
        if trapFired(g) { trapHits += before - g.hp }
      }
      if g.hp < fullHp / 2 { g.hp = fullHp } // never die
      t += STEP
    }
    return (t, damage, trapHits, t >= timeout)
  }

  /// A fresh run on `level` as an iPhone player (aim assist on) with a disc upgraded the way a
  /// typical run would have it by then: MK2 from floor 3, MK3 (double disc) from floor 5.
  private func newGame(_ difficulty: Difficulty, _ level: Int) -> Game {
    let g = Game(save: readSave(), floorNumber: 1, weapon: 0, difficulty: difficulty)
    g.level = level - 1
    g.next()
    g.tactile = true
    g.assisted = true   // iPhone default: aim assist on
    g.discRecycle = true
    if level >= 5 { g.weaponUpgrades[0] = WeaponUpgrade(level: 3, mod: .doubleDisc) }
    else if level >= 3 { g.weaponUpgrades[0] = WeaponUpgrade(level: 2, mod: nil) }
    resetAutoAim()
    return g
  }

  mutating func playBoss(_ difficulty: Difficulty, _ level: Int) {
    let g = newGame(difficulty, level)
    guard let boss = g.rooms.first(where: { $0.type == .boss }) else { return }
    g.enter(boss, W / 2, H - 38)
    let id = g.bossId.rawValue
    let (t, dmg, _, out) = fight(g, BalanceBot(), bossTimeout) { g.room.clear }
    bosses.append(BossResult(difficulty: difficulty, boss: id, time: t, damage: dmg, timedOut: out))
  }

  mutating func playFloor(_ difficulty: Difficulty, _ level: Int) {
    let g = newGame(difficulty, level)
    let bot = BalanceBot()
    for room in g.rooms where room.type == .combat && !room.clear {
      g.enter(room, W / 2, H - 38)
      let mobs = g.foes.count
      let kills0 = g.kills
      let mode = room.mode?.rawValue ?? "plain"
      let trap = g.roomTrap?.kind.rawValue ?? "none"
      let (t, dmg, trapHits, out) = fight(g, bot, roomTimeout) { g.room.clear }
      rooms.append(RoomResult(difficulty: difficulty, level: level, mode: mode, trap: trap, mobs: mobs, time: t,
                              damage: dmg, trapHits: trapHits, kills: g.kills - kills0, timedOut: out))
      if g.state != .play { return }
    }
    guard let boss = g.rooms.first(where: { $0.type == .boss }) else { return }
    g.enter(boss, W / 2, H - 38)
    let id = g.bossId.rawValue
    let (t, dmg, _, out) = fight(g, bot, bossTimeout) { g.room.clear }
    bosses.append(BossResult(difficulty: difficulty, boss: id, time: t, damage: dmg, timedOut: out))
  }

  // MARK: - Report

  private static func mean(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.reduce(0, +) / Double(v.count) }
  private static func se(_ v: [Double]) -> Double {
    guard v.count > 1 else { return 0 }
    let m = mean(v)
    return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count - 1) / Double(v.count)).squareRoot()
  }
  private static func f1(_ v: Double) -> String { String(format: "%.1f", v) }
  private static func f2(_ v: Double) -> String { String(format: "%.2f", v) }

  private static func roomLine(_ name: String, _ list: [RoomResult]) -> String {
    let dmg = list.map { Double($0.damage) }
    let lethal = Double(list.filter { $0.damage >= PROGRESSION.playerHp }.count) / Double(max(1, list.count)) * 100
    return [name.padding(toLength: 18, withPad: " ", startingAt: 0),
            "n=\(list.count)".padding(toLength: 6, withPad: " ", startingAt: 0),
            "mobs " + f1(mean(list.map { Double($0.mobs) })),
            "clear " + f1(mean(list.map { $0.time })) + "s",
            "dmg " + f2(mean(dmg)) + "±" + f2(se(dmg)),
            "trap " + f2(mean(list.map { Double($0.trapHits) })),
            "lethal " + f1(lethal) + "%",
            "kills " + f1(mean(list.map { Double($0.kills) })),
            "timeout \(list.filter { $0.timedOut }.count)"].joined(separator: "  ")
  }

  func report(_ label: String) -> String {
    var out = "KERNEL balance probe · \(label) · ROOM_SCALE \(ROOM_SCALE) · W×H \(Int(W))×\(Int(H)) · MAX_ROOM_MOBS \(MAX_ROOM_MOBS) · ROOM_MOB_SCALE \(ROOM_MOB_SCALE)\n"
    out += "rooms \(rooms.count) · bosses \(bosses.count)\n\n== Combat rooms by difficulty ==\n"
    for d in Difficulty.allCases {
      out += Self.roomLine(d.rawValue, rooms.filter { $0.difficulty == d }) + "\n"
    }
    out += "\n== By difficulty × sector (floors) ==\n"
    for d in Difficulty.allCases {
      for s in 0..<4 {
        let list = rooms.filter { $0.difficulty == d && ($0.level - 1) / 2 == s }
        if !list.isEmpty { out += Self.roomLine("\(d.rawValue) s\(s + 1)", list) + "\n" }
      }
    }
    out += "\n== By room mode (all difficulties) ==\n"
    for m in Set(rooms.map { $0.mode }).sorted() {
      out += Self.roomLine(m, rooms.filter { $0.mode == m }) + "\n"
    }
    out += "\n== By trap (all difficulties) ==\n"
    for t in Set(rooms.map { $0.trap }).sorted() {
      out += Self.roomLine(t, rooms.filter { $0.trap == t }) + "\n"
    }
    out += "\n== Bosses (fight seconds / hearts lost) ==\n"
    for b in Set(bosses.map { $0.boss }).sorted() {
      for d in Difficulty.allCases {
        let list = bosses.filter { $0.boss == b && $0.difficulty == d }
        if list.isEmpty { continue }
        let dmg = list.map { Double($0.damage) }
        out += "\(b) \(d.rawValue)".padding(toLength: 18, withPad: " ", startingAt: 0)
          + "n=\(list.count)  time " + Self.f1(Self.mean(list.map { $0.time })) + "s  dmg "
          + Self.f2(Self.mean(dmg)) + "±" + Self.f2(Self.se(dmg)) + "  timeout \(list.filter { $0.timedOut }.count)\n"
      }
      let all = bosses.filter { $0.boss == b }
      out += "\(b) all".padding(toLength: 18, withPad: " ", startingAt: 0)
        + "n=\(all.count)  time " + Self.f1(Self.mean(all.map { $0.time })) + "s  dmg "
        + Self.f2(Self.mean(all.map { Double($0.damage) })) + "\n"
    }
    return out
  }
}

@MainActor
struct BalanceProbeTests {
  private static let saveKey = "kernel.save.v1"

  @Test func balanceProbe() throws {
    let config = ProbeConfig.read()
    let savedSave = UserDefaults.standard.string(forKey: Self.saveKey)
    defer {
      if let savedSave { UserDefaults.standard.set(savedSave, forKey: Self.saveKey) }
      else { UserDefaults.standard.removeObject(forKey: Self.saveKey) }
    }
    if !config.full {
      // Smoke: one floor-5 room set on Medio with short timeouts, just to keep the harness compiling and running.
      var probe = BalanceProbe(roomTimeout: 6, bossTimeout: 6)
      probe.playFloor(.medio, 5)
      #expect(!probe.rooms.isEmpty)
      #expect(probe.rooms.allSatisfy { $0.time.isFinite && $0.damage >= 0 })
      return
    }
    var probe = BalanceProbe(roomTimeout: 150, bossTimeout: 300)
    for difficulty in Difficulty.allCases {
      for level in 1...8 {
        for _ in 0..<config.floorsPerLevel { probe.playFloor(difficulty, level) }
        for _ in 0..<config.bossRunsPerLevel { probe.playBoss(difficulty, level) }
      }
    }
    let text = probe.report(config.label)
    print(text)
    try text.write(toFile: "/tmp/kernel-balance-\(config.label).txt", atomically: true, encoding: .utf8)
    #expect(!probe.rooms.isEmpty)
  }
}

import SwiftUI

// Port of src/game/roomModes.ts
// Prompt 36 · Room objectives. Each mode is an Encounter plugged into the room when it is entered
// (sim.enter → createRoomMode). Sim hands the mode the room's already difficulty-scaled spawn list
// through takeGroup() and spawns only what it returns; the mode keeps the rest and drives its own
// spawns. A mode is recreated on every entry, so a retry after a revive starts it fresh.

/// TS `SpawnPoint = Point & { k: Kind }`.
struct SpawnPoint: PointLike, Equatable {
  var x: Double
  var y: Double
  var k: Kind
}

/// TS `RoomModeEncounter = Encounter & { mode, takeGroup, objective }`.
final class RoomModeEncounter: Encounter {
  let mode: RoomMode
  /// Called by sim.enter with the room's scaled spawn list; returns what sim should spawn now.
  var takeGroup: (Game, [SpawnPoint]) -> [SpawnPoint] = { _, s in s }
  /// Short HUD line ("OLEADA 2/3", "SOBREVIVE · 12 s"…); "" once the room is clear.
  var objective: (Game) -> String = { _ in "" }

  init(mode: RoomMode) {
    self.mode = mode
    super.init()
  }
}

private let cyanMode = "#53f8ed", pinkMode = "#ff347b", limeMode = "#a8ff35", amberMode = "#ffc548", frost = "#96ecff"

/// Short objective label for the HUD/map ("" when there is none).
func roomObjective(_ g: Game) -> String {
  for encounter in g.encounters {
    if let mode = encounter as? RoomModeEncounter { return mode.objective(g) }
  }
  return ""
}

func createRoomMode(_ g: Game, _ room: Room) -> RoomModeEncounter? {
  guard room.type == .combat, let mode = room.mode, !room.clear else { return nil }
  // The two tutorial rooms of floor 1 stay classic.
  if g.level == 1, let i = g.rooms.filter({ $0.type == .combat }).firstIndex(where: { $0 === room }), i < 2 { return nil }
  switch mode {
  case .waves: return waves(room)
  case .survive: return survive(room)
  case .core: return core(room)
  case .elite: return elite(room)
  case .cold: return cold(room)
  case .miniboss: return miniboss(room)
  }
}

// ---------- shared helpers ----------

/// Drawn from `drawHud` (HUD_W×HUD_H screen space), so it stays on screen in the bigger room.
private func objectiveLine(_ c: inout GraphicsContext, _ s: String, _ color: String, _ touch: Bool) {
  if s.isEmpty { return }
  var l = mxLayer(c, glow: color, blur: touch ? 0 : 6)
  mxText(&l, s, HUD_W / 2, 30, color, 13)
}

private func bar(_ c: inout GraphicsContext, _ f: Foe, _ radius: Double, _ color: String) {
  let w = radius * 2.2, y = f.y - radius - 14
  mxFill(&c, mxRect(f.x - w / 2, y, w, 3), "#2a1a24")
  mxFill(&c, mxRect(f.x - w / 2, y, w * max(0, f.hp) / f.max, 3), color)
}

/// A free spot on the room's spawn rings, preferably far from the player.
private func spawnPoint(_ g: Game, _ minDistance: Double) -> Point {
  var points: [Point] = []
  for i in 0..<12 {
    let a = Double(i) * TAU / 12
    for scale in [1.0, 1.5] {
      let p = Point(x: W / 2 + cos(a) * rs(230) * scale, y: H / 2 + sin(a) * rs(130) * scale)
      if p.x < g.bounds.left + 40 || p.x > g.bounds.right - 40 || p.y < g.bounds.top + 40 || p.y > g.bounds.bottom - 40 { continue }
      if !g.solid(p.x, p.y, 24) { points.append(p) }
    }
  }
  if points.isEmpty { return Point(x: W / 2, y: H / 2) }
  let far = points.filter { distance($0, g.p) >= minDistance }
  if !far.isEmpty { return far[Int(rnd() * Double(far.count))] }
  return points.dropFirst().reduce(points[0]) { a, b in distance(b, g.p) > distance(a, g.p) ? b : a }
}

@discardableResult
private func spawnAt(_ g: Game, _ s: SpawnPoint, _ minDistance: Double = 140) -> Foe {
  let p = distance(s, g.p) < minDistance ? spawnPoint(g, minDistance) : Point(x: s.x, y: s.y)
  return mgSpawn(g, s.k, p.x, p.y)
}

private func alive(_ g: Game, _ except: Foe? = nil) -> Int {
  g.foes.filter { $0.hp > 0 && $0 !== except }.count
}

private func pct(_ f: Foe) -> Int { Int((100 * f.hp / f.max).rounded(.up)) }

/// TS `base(mode, room)`.
private final class ModeState {
  let mode: RoomMode
  let room: Room
  private(set) var active = false
  init(_ mode: RoomMode, _ room: Room) { self.mode = mode; self.room = room }
  func take() { active = true }
  func live(_ g: Game) -> Bool { active && g.room === room && !room.clear }
  func start(_ g: Game) { if active && !room.clear { mgMsg(g, ROOM_MODE_LABELS[mode]!.notice) } }
}

// ---------- OLEADAS ----------

private func waves(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.waves, state = ModeState(.waves, room)
  var queue: [[SpawnPoint]] = []
  var total = 1, wave = 1
  var wait = 0.0, empty = 0.0
  let e = RoomModeEncounter(mode: .waves)
  e.start = state.start
  e.takeGroup = { _, spawns in
    state.take()
    total = max(1, min(cfg.count, spawns.count))
    var chunks: [[SpawnPoint]] = Array(repeating: [], count: total)
    // Spread evenly; the earlier waves get the remainder so wave 1 is never the smallest.
    let size = spawns.count / total, extra = spawns.count % total
    var i = 0
    for w in 0..<total {
      let n = size + (w < extra ? 1 : 0)
      chunks[w] = Array(spawns[min(i, spawns.count)..<min(i + n, spawns.count)])
      i += n
    }
    queue = Array(chunks.dropFirst())
    return chunks[0]
  }
  e.pending = { !queue.isEmpty }
  e.tick = { g, dt in
    if !state.live(g) || queue.isEmpty { return }
    wait += dt
    empty = alive(g) > 0 ? 0 : empty + dt
    if empty < cfg.gap && wait < cfg.maxDelay { return }
    for s in queue.removeFirst() { spawnAt(g, s) }
    wave += 1
    wait = 0
    empty = 0
    mgMsg(g, "OLEADA \(wave)/\(total)")
    mgSound(g, "warn")
  }
  e.objective = { g in g.room.clear ? "" : "OLEADA \(wave)/\(total)" }
  e.drawHud = { c, g, touch in
    if !state.live(g) { return }
    let next = queue.isEmpty ? "" : " · SIGUIENTE EN \(Int(max(0, cfg.maxDelay - wait).rounded(.up))) s"
    objectiveLine(&c, "OLEADA \(wave)/\(total)\(next)", cyanMode, touch)
  }
  return e
}

// ---------- SOBREVIVE ----------

private func survive(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.survive, state = ModeState(.survive, room)
  var kinds: [Kind] = []
  var cap = 1, next = 0
  var left = cfg.duration, timer = 0.0
  var done = false
  let e = RoomModeEncounter(mode: .survive)
  e.start = state.start
  e.takeGroup = { _, spawns in
    state.take()
    kinds = spawns.map { $0.k }
    if kinds.isEmpty { kinds = [.sentry] }
    cap = max(1, min(cfg.cap, spawns.count))
    let first = Array(spawns.prefix(min(cfg.firstBatch, cap)))
    next = first.count
    return first
  }
  e.pending = { state.active && !done }
  e.tick = { g, dt in
    if done || !state.live(g) { return }
    left -= dt
    if left <= 0 {
      done = true
      for f in g.foes where f.hp > 0 {
        mgEffect(g, "ring", f, limeMode, 0.5)
        f.hp = 0
      }
      g.shots = g.shots.filter { !$0.foe }
      mgEffect(g, "emp", g.p, limeMode, 0.7)
      mgMsg(g, "SEÑAL ESTABILIZADA · SALA DESPEJADA")
      return
    }
    timer += dt
    if timer < cfg.interval { return }
    timer = 0
    let free = min(cfg.batch, cap - alive(g))
    if free <= 0 { return }
    for _ in 0..<free {
      let p = spawnPoint(g, cfg.minDistance)
      mgSpawn(g, kinds[next % kinds.count], p.x, p.y)
      next += 1
    }
  }
  e.objective = { g in g.room.clear || done ? "" : "SOBREVIVE · \(Int(max(0, left).rounded(.up))) s" }
  e.drawHud = { c, g, touch in
    if done || !state.live(g) { return }
    let s = Int(max(0, left).rounded(.up))
    let urgent = left < 5
    var l = mxLayer(c, glow: limeMode, blur: touch ? 0 : 10)
    mxText(&l, "SOBREVIVE", HUD_W / 2, 28, limeMode, 12)
    let digits = s < 10 && s >= 0 ? "0\(s)" : "\(s)"
    mxText(&l, digits + " s", HUD_W / 2, 58, urgent && sin(g.time * 14) > 0 ? "#ffffff" : limeMode, 26)
    let w = 220.0
    mxFill(&c, mxRect(HUD_W / 2 - w / 2, 66, w, 3), "#1b2a14")
    mxFill(&c, mxRect(HUD_W / 2 - w / 2, 66, w * max(0, left) / cfg.duration, 3), limeMode)
  }
  return e
}

// ---------- NÚCLEO ----------

private func core(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.core, state = ModeState(.core, room)
  var node: Foe?
  var kinds: [Kind] = []
  var timer = 0.0, next = 0
  var dead = false
  func shielded(_ g: Game) -> Bool { node != nil && alive(g, node) > 0 }
  let e = RoomModeEncounter(mode: .core)
  e.start = state.start
  e.takeGroup = { g, spawns in
    state.take()
    let spot = combatRewardPosition(room)
    let n = mgSpawn(g, .node, spot.x, spot.y)
    n.max = (n.max * cfg.hpMultiplier).rounded()
    n.hp = n.max
    node = n
    kinds = spawns.map { $0.k }
    if kinds.isEmpty { kinds = [.sentry] }
    let first = Array(spawns.prefix(cfg.firstBatch))
    next = first.count
    return first
  }
  // Never softlock: only a living core keeps the room open.
  e.pending = { state.active && !dead && (node?.hp ?? 0) > 0 }
  e.ai = { _, f, _ in f === node }
  e.radius = { f in f === node ? cfg.radius : nil }
  e.damageFactor = { g, f in f === node && shielded(g) ? cfg.shieldedDamage : 1 }
  e.onKill = { g, f in
    if f !== node { return nil }
    dead = true
    mgBurst(g, f, pinkMode)
    mgEffect(g, "emp", f, pinkMode, 0.6)
    g.shake = max(g.shake, 6)
    mgMsg(g, alive(g, f) > 0 ? "NÚCLEO DESTRUIDO · LIMPIA LA SALA" : "NÚCLEO DESTRUIDO")
    return nil
  }
  e.tick = { g, dt in
    guard !dead, let node, state.live(g), node.spawn <= 0 else { return }
    timer += dt
    if timer < cfg.reinforceInterval { return }
    timer = 0
    let n = min(cfg.reinforceBatch, cfg.cap - alive(g, node))
    if n > 0 {
      for i in 0..<n {
        let a = g.time * 1.7 + Double(i) * .pi
        var x = node.x + cos(a) * 90, y = node.y + sin(a) * 70
        if g.solid(x, y, 20) {
          let p = spawnPoint(g, 160)
          x = p.x
          y = p.y
        }
        mgSpawn(g, kinds[next % kinds.count], x, y)
        next += 1
      }
      mgEffect(g, "ring", node, pinkMode, 0.5, "2")
      mgSound(g, "warn")
    }
  }
  e.objective = { g in
    if g.room.clear { return "" }
    if let node, !dead { return "NÚCLEO · \(pct(node)) %" }
    return "LIMPIA LA SALA"
  }
  e.drawFoe = { c, g, f, touch in
    if f !== node { return false }
    let color = f.flash > 0 ? "#ffffff" : pinkMode
    if f.spawn > 0 {
      mxRing(&c, f, cfg.radius + f.spawn * 42, pinkMode, 2)
      return true
    }
    var l = mxLayer(c, glow: pinkMode, blur: touch ? 0 : 12)
    hex(&l, f, cfg.radius, color, g.time * 0.4, lineWidth: 2)
    hex(&l, f, cfg.radius * 0.5, color, -g.time * 1.2, 4, lineWidth: 2)
    if shielded(g) {
      mxRing(&l, f, cfg.radius + 12, "#ff7fae", 2, dash: [10, 5], dashOffset: g.time * 20)
    } else {
      var a = mxLayer(l, alpha: 0.55 + 0.25 * sin(g.time * 9))
      mxRing(&a, f, cfg.radius + 10, pinkMode, 2)
    }
    bar(&c, f, cfg.radius, pinkMode)
    mxText(&c, shielded(g) ? "NÚCLEO · PROTEGIDO" : "NÚCLEO · EXPUESTO", f.x, f.y - cfg.radius - 22, pinkMode, 11)
    return true
  }
  e.drawHud = { c, g, touch in
    if !state.live(g) { return }
    objectiveLine(&c, dead ? "NÚCLEO DESTRUIDO · LIMPIA LA SALA" : "DESTRUYE EL NÚCLEO", pinkMode, touch)
  }
  return e
}

// ---------- ÉLITE ----------

private func elite(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.elite, state = ModeState(.elite, room)
  var boss: Foe?
  var dead = false
  let e = RoomModeEncounter(mode: .elite)
  e.start = state.start
  e.takeGroup = { g, spawns in
    state.take()
    let at = spawns.first.map { Point(x: $0.x, y: $0.y) } ?? Point(x: W / 2, y: H / 2)
    let b = mgSpawn(g, .hunter, at.x, at.y)
    b.max = (b.max * cfg.hpMultiplier).rounded()
    b.hp = b.max
    boss = b
    let escorts = spawns.count >= 8 ? cfg.escorts[1] : cfg.escorts[0]
    return Array(spawns.dropFirst().prefix(escorts))
  }
  e.radius = { f in f === boss ? cfg.radius : nil }
  e.ai = { g, f, _ in
    if f !== boss { return false }
    // Default hunter AI still runs; this only widens its contact to match the bigger body.
    if distance(f, g.p) < cfg.radius + cfg.contactPadding { mgHurt(g) }
    return false
  }
  e.onKill = { g, f in
    if f !== boss { return nil }
    dead = true
    // Audit: paid once per room, so dying and reviving here cannot farm keys.
    if room.modePaid != true { room.vaultKeys.append(VaultKey(x: f.x, y: f.y, sure: true)) }
    room.modePaid = true
    mgBurst(g, f, amberMode)
    mgEffect(g, "emp", f, amberMode, 0.6)
    mgSound(g, "unlock")
    mgMsg(g, "ÉLITE ABATIDO · LLAVE DE BÓVEDA")
    return nil
  }
  e.objective = { g in
    if g.room.clear { return "" }
    if let boss, !dead { return "ÉLITE · \(pct(boss)) %" }
    return "LIMPIA LA SALA"
  }
  e.drawFoe = { c, g, f, touch in
    if f !== boss { return false }
    let color = f.flash > 0 ? "#ffffff" : amberMode
    if f.spawn > 0 {
      mxRing(&c, f, cfg.radius + f.spawn * 42, amberMode, 2)
      return true
    }
    if f.charge > 0.35 {
      mxStroke(&c, mxLine(f.x, f.y, f.x + cos(f.angle) * 1400, f.y + sin(f.angle) * 1400), "#ff418a83", 1.5)
    }
    var l = mxLayer(c, glow: amberMode, blur: touch ? 0 : 12)
    hex(&l, f, cfg.radius, color, f.angle, 3, lineWidth: 2)
    hex(&l, f, cfg.radius * 0.45, color, g.time, 4, lineWidth: 2)
    mxRing(&l, f, cfg.radius + 8, "#ffc54866", 2)
    // Crown marker.
    let y = f.y - cfg.radius - 12
    var p = Path()
    p.move(to: CGPoint(x: f.x - 11, y: y + 6))
    for (dx, dy) in [(-11.0, -3.0), (-5, 2), (0, -7), (5, 2), (11, -3), (11, 6)] {
      p.addLine(to: CGPoint(x: f.x + dx, y: y + dy))
    }
    p.closeSubpath()
    mxStroke(&l, p, amberMode, 2)
    bar(&c, f, cfg.radius + 6, amberMode)
    return true
  }
  e.drawHud = { c, g, touch in
    if !state.live(g) { return }
    objectiveLine(&c, dead ? "ÉLITE ABATIDO · LIMPIA LA SALA" : "ÉLITE · SUELTA UNA LLAVE DE BÓVEDA", amberMode, touch)
  }
  return e
}

// ---------- SALA FRÍA ----------

private func cold(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.cold, state = ModeState(.cold, room)
  let drain = jsNumber(cfg.drain)
  let e = RoomModeEncounter(mode: .cold)
  e.start = state.start
  e.takeGroup = { _, spawns in
    state.take()
    return spawns
  }
  e.tick = { g, dt in
    if !state.live(g) { return }
    g.cooling = true
    mgTemp(g, -cfg.drain * dt)
  }
  e.objective = { g in g.room.clear ? "" : "SALA FRÍA · −\(drain) °C/s" }
  e.drawBack = { c, g, _ in
    if !state.live(g) { return }
    let b = g.bounds
    let left = b.left, right = b.right, top = b.top, bottom = b.bottom
    mxFill(&c, mxRect(left, top, right - left, bottom - top), "#53cfff0b")
    let edge = 46.0
    let sides: [(Double, Double, Double, Double, Double, Double, Double, Double)] = [
      (left, top, right - left, edge, 0, top, 0, top + edge),
      (left, bottom - edge, right - left, edge, 0, bottom, 0, bottom - edge),
      (left, top, edge, bottom - top, left, 0, left + edge, 0),
      (right - edge, top, edge, bottom - top, right, 0, right - edge, 0),
    ]
    for (x, y, w, h, x0, y0, x1, y1) in sides {
      c.fill(mxRect(x, y, w, h), with: mxLinear(x0, y0, x1, y1, [(0, "#96ecff30"), (1, "#96ecff00")]))
    }
    mxStroke(&c, mxRect(left + 10, top + 10, right - left - 20, bottom - top - 20), "#96ecff55", 1.5,
             dash: [3, 9], dashOffset: g.time * 6)
  }
  e.drawHud = { c, g, touch in
    if !state.live(g) { return }
    objectiveLine(&c, "SALA FRÍA · −\(drain) °C/s", frost, touch)
  }
  return e
}

// ---------- MINI-JEFE ----------

/// "move" | "warnRing" | "warnFan" | "fan"
private enum Attack { case move, warnRing, warnFan, fan }

private func miniboss(_ room: Room) -> RoomModeEncounter {
  let cfg = ROOM_MODES.miniboss, state = ModeState(.miniboss, room)
  var boss: Foe?
  var dead = false
  var phase: Attack = .move
  var nextRing = true
  var timer = cfg.move, lock = 0.0
  var volleys = 0
  func enraged(_ f: Foe) -> Int { f.hp < f.max * cfg.enrageAt ? 1 : 0 }
  let e = RoomModeEncounter(mode: .miniboss)
  e.start = state.start
  e.takeGroup = { g, spawns in
    state.take()
    let spot = combatRewardPosition(room)
    let b = mgSpawn(g, .node, spot.x, spot.y)
    let bossBase = g.level == 1 ? ENEMY_TUNING.firstBossHp : BOSS_TUNING[g.bossId].hp
    b.max = max(1, (floorHp(bossBase, g.level) * DIFFICULTY[g.difficulty].hp * cfg.bossHpFraction * g.runMods.bossHp).rounded())
    b.hp = b.max
    boss = b
    return Array(spawns.prefix(cfg.escorts))
  }
  e.radius = { f in f === boss ? cfg.radius : nil }
  e.ai = { g, f, dt in
    if f !== boss { return false }
    let a = aimAt(f, g.p), d = distance(f, g.p)
    switch phase {
    case .move:
      let radial = max(-1, min(1, (d - cfg.keepDistance) / 80))
      let v = cfg.speed * dt
      mgMove(g, f, (cos(a) * radial - sin(a) * 0.6) * v, (sin(a) * radial + cos(a) * 0.6) * v, 18)
      f.angle = a
      timer -= dt
      if timer <= 0 {
        phase = nextRing ? .warnRing : .warnFan
        timer = cfg.warning
        lock = a
        mgSound(g, "warn")
      }
    case .warnRing:
      timer -= dt
      if timer <= 0 {
        ring(g, f, lock, cfg.ringCount[enraged(f)], cfg.ringSpeed)
        mgEffect(g, "ring", f, pinkMode, 0.4)
        phase = .move
        nextRing = false
        timer = cfg.move
      }
    case .warnFan:
      timer -= dt
      if timer <= 0 {
        phase = .fan
        volleys = cfg.fanVolleys
        timer = 0
      }
    case .fan:
      timer -= dt
      if timer <= 0 {
        fan(g, f, lock, cfg.fanCount[enraged(f)], cfg.fanSpread, cfg.fanSpeed)
        volleys -= 1
        timer = cfg.fanVolleyGap
        if volleys <= 0 {
          phase = .move
          nextRing = true
          timer = cfg.move
        }
      }
    }
    if d < cfg.radius + 6 { mgHurt(g) }
    return true
  }
  e.onKill = { g, f in
    if f !== boss { return nil }
    dead = true
    if room.modePaid != true { room.orbs.append(Orb(x: f.x, y: f.y, kind: .vital, sure: true)) }
    if room.modeBonus != true { _ = g.awardFragments(cfg.fragments) }
    room.modeBonus = true
    room.modePaid = true
    g.shots = g.shots.filter { !$0.foe }
    mgBurst(g, f, pinkMode)
    mgEffect(g, "emp", f, pinkMode, 0.7)
    g.shake = max(g.shake, 8)
    mgSound(g, "unlock")
    mgMsg(g, "MINI-JEFE ABATIDO · +\(cfg.fragments) FRAGMENTOS")
    return nil
  }
  e.objective = { g in
    if g.room.clear { return "" }
    if let boss, !dead { return "MINI-JEFE · \(pct(boss)) %" }
    return "LIMPIA LA SALA"
  }
  e.drawFoe = { c, g, f, touch in
    if f !== boss { return false }
    let color = f.flash > 0 ? "#ffffff" : pinkMode
    if f.spawn > 0 {
      mxRing(&c, f, cfg.radius + f.spawn * 42, pinkMode, 2)
      return true
    }
    // Telegraphs: ≥ cfg.warning seconds before every attack.
    let k = phase == .warnRing || phase == .warnFan ? 1 - max(0, timer) / cfg.warning : 0
    if phase == .warnRing {
      let n = cfg.ringCount[enraged(f)]
      var l = mxLayer(c, alpha: 0.25 + 0.5 * k)
      var p = Path()
      for i in 0..<n {
        let a = lock + Double(i) * TAU / Double(n)
        p.move(to: CGPoint(x: f.x + cos(a) * (cfg.radius + 6), y: f.y + sin(a) * (cfg.radius + 6)))
        p.addLine(to: CGPoint(x: f.x + cos(a) * (cfg.radius + 18 + 30 * k), y: f.y + sin(a) * (cfg.radius + 18 + 30 * k)))
      }
      mxStroke(&l, p, "#ff347b", 1)
      mxRing(&l, f, cfg.radius + 60 * (1 - k) + 8, "#ff347b", 2)
    } else if phase == .warnFan {
      let n = cfg.fanCount[enraged(f)]
      var l = mxLayer(c, alpha: 0.2 + 0.5 * k)
      var p = Path()
      for i in 0..<n {
        let a = lock + (Double(i) - Double(n - 1) / 2) * cfg.fanSpread
        p.move(to: CGPoint(x: f.x, y: f.y))
        p.addLine(to: CGPoint(x: f.x + cos(a) * (120 + 220 * k), y: f.y + sin(a) * (120 + 220 * k)))
      }
      mxStroke(&l, p, "#ff418a", 1.5)
    }
    var l = mxLayer(c, glow: pinkMode, blur: touch ? 0 : 14)
    hex(&l, f, cfg.radius, color, g.time * 0.5, 8, lineWidth: 2)
    hex(&l, f, cfg.radius * 0.55, enraged(f) == 1 ? amberMode : color, -g.time * 1.5, 4, lineWidth: 2)
    mxRing(&l, f, cfg.radius + 8, enraged(f) == 1 ? "#ffc54888" : "#ff347b66", 2)
    bar(&c, f, cfg.radius + 8, pinkMode)
    mxText(&c, "MINI-JEFE", f.x, f.y - cfg.radius - 24, pinkMode, 11)
    return true
  }
  e.drawHud = { c, g, touch in
    if !state.live(g) { return }
    objectiveLine(&c, dead ? "MINI-JEFE ABATIDO · LIMPIA LA SALA" : "ABATE AL MINI-JEFE", pinkMode, touch)
  }
  return e
}

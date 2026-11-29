import SwiftUI

// Port of src/game/sector2.ts · Sector 2 (Coolant): leech enemy, BOTNET // SWARM and ICE // COOLANT.

private let leech = LEECH_TUNING
private let botnet = SECTOR_2_BOSSES.botnet
private let ice = SECTOR_2_BOSSES.ice
private let thermalThreshold = IMPLANT_TUNING.heat.overclockAt

private struct LeechMotion {
  var attachDelay: Double
  var lunge: Double
  var rest: Double
}

private struct FrostLine {
  var start: Point
  var end: Point
  var angle: Double
  var length: Double
  var timer: Double
}

private func phase(_ core: Foe, _ threshold: Double) -> Int { core.hp < core.max * threshold ? 1 : 0 }

private func frostZone(_ index: Int, _ time: Double) -> Point {
  let c = ice.zoneCenters[index]
  let driftAngle = time * ice.zoneDriftSpeed + Double(index) * .pi / 2
  return Point(x: c[0] * W + cos(driftAngle) * ice.zoneDrift[0], y: c[1] * H + sin(driftAngle) * ice.zoneDrift[1])
}

private func frostRay(_ g: Game, _ core: Foe) -> FrostLine {
  let start = Point(x: core.x, y: core.y)
  let angle = aimAt(start, g.p)
  let x = cos(angle), y = sin(angle)
  let length = traceWall(start.x, start.y, x, y, hypot(W, H), g.room.cover).distance
  return FrostLine(start: start, end: Point(x: start.x + x * length, y: start.y + y * length),
                   angle: angle, length: length, timer: ice.lineWarning)
}

private func rayHits(_ line: FrostLine, _ point: some PointLike) -> Bool {
  let x = point.x - line.start.x, y = point.y - line.start.y
  let dx = cos(line.angle), dy = sin(line.angle)
  let forward = x * dx + y * dy
  return forward >= 0 && forward <= line.length && abs(x * dy - y * dx) < ice.lineHalfWidth
}

private func drawLeech(_ c: inout GraphicsContext, _ g: Game, _ foe: Foe, _ attached: Bool, _ lunging: Bool, _ touch: Bool) {
  let color = SECTOR_2_ENEMIES.leech.color
  var l = c
  if attached {
    mxStroke(&l, mxLine(g.p.x, g.p.y, foe.x, foe.y), "#a8ff3590", 2, dash: [4, 3])
  } else if lunging {
    mxStroke(&l, mxLine(foe.x - cos(foe.angle) * 28, foe.y - sin(foe.angle) * 28, foe.x, foe.y), "#a8ff3555", 2)
  }
  var glow = mxLayer(l, glow: color, blur: touch ? 0 : 9)
  hex(&glow, foe, leech.radius, foe.flash > 0 ? "#fff" : color, foe.angle, 4, lineWidth: 2)
  mxFill(&glow, mxRect(foe.x - 2, foe.y - 2, 4, 4), attached ? "#efffcf" : color)
}

private func drawBotnet(_ c: inout GraphicsContext, _ core: Foe, _ protectedCore: Bool, _ time: Double, _ touch: Bool) {
  let color = protectedCore ? "#a8ff35" : "#ffc77a"
  let pulse = sin(time * 9)
  var l = mxLayer(c, glow: color, blur: touch ? 0 : 11)
  hex(&l, core, 36, core.flash > 0 ? "#fff" : color, time * 0.3, lineWidth: 2)
  hex(&l, core, 18, color, -time * 0.8, 4, lineWidth: 2)
  if protectedCore {
    mxFill(&l, mxCircle(core.x, core.y, 47), "#a8ff3512")
    mxRing(&l, core, 45, "#d1ff9b", 2, dash: [11, 4], dashOffset: time * 19)
    mxRing(&l, core, 50, "#a8ff3588", 2)
    var flat = c
    mxRing(&flat, core, botnet.orbitRadius, "#a8ff352a", 1)
  } else {
    var a = mxLayer(l, alpha: 0.55 + 0.2 * pulse)
    mxRing(&a, core, 45 + 4 * pulse, color, 2)
  }
  var t = mxLayer(c, glow: color, blur: touch ? 0 : 11)
  mxText(&t, protectedCore ? "PROTEGIDO" : "EXPUESTO", core.x, core.y - 64, color, 11)
}

private func drawIce(_ c: inout GraphicsContext, _ g: Game, _ f: Foe, _ touch: Bool) {
  let cracked = g.heat >= thermalThreshold
  let color = cracked ? "#ffdca3" : "#96ecff"
  var l = mxLayer(c, glow: color, blur: touch ? 0 : 12)
  hex(&l, f, 43, f.flash > 0 ? "#fff" : color, .pi / 6, lineWidth: 2)
  hex(&l, f, 24, "#c4faff", g.time * 0.48, 4, lineWidth: 2)
  if cracked {
    var p = Path()
    let pts: [[(Double, Double)]] = [
      [(-24, -33), (-14, -16), (-20, -5), (-6, 5)],
      [(-15, -15), (0, -22), (6, -36)],
      [(32, 18), (20, 9), (24, -3), (10, -11)],
    ]
    for line in pts {
      p.move(to: CGPoint(x: f.x + line[0].0, y: f.y + line[0].1))
      for q in line.dropFirst() { p.addLine(to: CGPoint(x: f.x + q.0, y: f.y + q.1)) }
    }
    mxStroke(&l, p, color, 2)
  }
}

private func drawFrostZone(_ c: inout GraphicsContext, _ position: Point, _ time: Double, _ index: Int) {
  let r = ice.zoneRadius
  c.fill(mxCircle(position.x, position.y, r),
         with: mxRadial(position.x, position.y, r, [(0, "#53cfff07"), (0.85, "#53cfff25"), (1, "#53cfff04")]))
  mxRing(&c, position, r, "#6de5ff8c", 1.5, dash: [6, 8], dashOffset: time * 12 + Double(index) * 8)
  mxRing(&c, position, r * 0.83, "#6de5ff35", 1.5)
}

func createSector2(_ boss: BossId?) -> Encounter {
  var motion: [Int: LeechMotion] = [:]
  // TS Map<Foe, slot> (insertion order kept).
  var attached: [(foe: Foe, slot: Int)] = []
  var core: Foe?
  var exposed = 0.0
  var ringTimer = ice.ringInterval
  var frostTimer = ice.lineInterval - ice.lineWarning
  var frost: FrostLine?

  func isAttached(_ f: Foe) -> Bool { attached.contains { $0.foe === f } }
  func removeAttached(_ f: Foe) { attached.removeAll { $0.foe === f } }

  func dronesAlive(_ g: Game) -> Bool {
    g.foes.contains { $0.k == .drone && $0.hp > 0 }
  }

  func launchDrones(_ g: Game, _ f: Foe) {
    let count = botnet.droneCount[phase(f, botnet.phaseThreshold)]
    for i in 0..<count {
      let angle = Double(i) * TAU / Double(count)
      let drone = mgSpawn(g, .drone, f.x + botnet.orbitRadius * cos(angle), f.y + botnet.orbitRadius * sin(angle))
      drone.angle = angle
      drone.t = Double(i + 1) / Double(count) * botnet.droneShotInterval
    }
  }

  func detach(_ f: Foe) {
    removeAttached(f)
    motion[f.id] = LeechMotion(attachDelay: leech.detachGrace, lunge: 0, rest: leech.detachGrace)
  }

  func moveLeech(_ g: Game, _ f: Foe, _ dt: Double) {
    if isAttached(f) { return }
    var movement = motion[f.id] ?? LeechMotion(attachDelay: 0, lunge: 0, rest: 0)
    movement.attachDelay = max(0, movement.attachDelay - dt)
    movement.rest = max(0, movement.rest - dt)
    if movement.lunge > 0 { movement.lunge -= dt }
    else {
      f.angle = aimAt(f, g.p)
      if movement.rest <= 0 && distance(f, g.p) < leech.lungeRange {
        movement.lunge = leech.lungeDuration
        movement.rest = leech.lungeDuration + leech.lungeDelay
      }
    }
    motion[f.id] = movement
    let speed = SECTOR_2_ENEMIES.leech.speed * dt
    mgMove(g, f, cos(f.angle) * speed, sin(f.angle) * speed, leech.radius)
    if movement.attachDelay > 0 || attached.count >= leech.attachedLimit || distance(f, g.p) > leech.attachDistance { return }
    let used = attached.map { $0.slot }
    for slot in 0..<leech.attachedLimit where !used.contains(slot) {
      attached.append((f, slot))
      mgBurst(g, f, SECTOR_2_ENEMIES.leech.color)
      return
    }
  }

  func coolPlayer(_ g: Game, _ drain: Double, _ dt: Double) {
    g.cooling = true
    mgTemp(g, -drain * dt)
  }

  func tickIce(_ g: Game, _ dt: Double, _ f: Foe) {
    let advanced = phase(f, ice.phaseThreshold)
    let inside = ice.zoneCenters.indices.contains { index in
      index < ice.zoneCount[advanced] && distance(g.p, frostZone(index, g.time)) <= ice.zoneRadius
    }
    let drain = (inside ? ice.zoneCooling : 0) + (advanced == 1 ? ice.passiveCooling : 0)
    if drain != 0 { coolPlayer(g, drain, dt) }
    if f.spawn > 0 || f.stun > 0 { return }
    ringTimer -= dt
    if ringTimer <= 0 {
      ringTimer += ice.ringInterval
      f.seq += 1
      for i in 0..<ice.ringCount {
        let angle = (Double(i) + Double(f.seq % 2) / 2) * TAU / Double(ice.ringCount)
        enemyShot(g, f, angle, ice.ringSpeed, 7, "ice-shard")
      }
    }
    frostTimer -= dt
    if var line = frost {
      line.timer -= dt
      frost = line
      if line.timer <= 0 && rayHits(line, g.p) { mgHurt(g) }
      if line.timer <= -ice.lineActive { frost = nil }
    } else if frostTimer <= 0 {
      frostTimer += ice.lineInterval
      frost = frostRay(g, f)
    }
  }

  return Encounter(
    start: { g in
      if boss != .botnet && boss != .ice { return }
      core = g.foes.first { $0.k == .boss }
      if boss == .botnet, let core { launchDrones(g, core) }
    },
    tick: { g, dt in
      if !attached.isEmpty {
        for entry in attached {
          let f = entry.foe
          if f.hp <= 0 {
            removeAttached(f)
            continue
          }
          let angle = g.time * leech.orbitSpeed + Double(entry.slot) * TAU / Double(leech.attachedLimit)
          f.angle = angle
          f.x = g.p.x + cos(angle) * leech.orbitRadius
          f.y = g.p.y + sin(angle) * leech.orbitRadius
        }
        if !attached.isEmpty { coolPlayer(g, Double(attached.count) * leech.heatDrain, dt) }
      }
      guard let core, core.hp > 0 else { return }
      if boss == .ice { tickIce(g, dt, core) }
      if boss == .botnet && !dronesAlive(g) {
        exposed += dt
        if exposed >= botnet.exposedDuration[phase(core, botnet.phaseThreshold)] {
          exposed = 0
          launchDrones(g, core)
        }
      }
    },
    ai: { g, f, dt in
      if f.k == .leech {
        moveLeech(g, f, dt)
        return true
      }
      if f === core { return true }
      guard boss == .botnet, f.k == .drone, let core else { return false }
      let advanced = phase(core, botnet.phaseThreshold)
      f.angle += botnet.orbitSpeed[advanced] * dt
      f.x = core.x + cos(f.angle) * botnet.orbitRadius
      f.y = core.y + sin(f.angle) * botnet.orbitRadius
      if f.t <= 0 {
        f.t += botnet.droneShotInterval
        enemyShot(g, f, aimAt(f, g.p), botnet.droneShotSpeed)
      }
      return true
    },
    radius: { f in
      if f.k == .leech { return leech.radius }
      if boss == .botnet && f.k == .drone { return botnet.droneRadius }
      return nil
    },
    damageFactor: { g, f in
      if f === core {
        if boss == .botnet && dronesAlive(g) { return 0 }
        if boss == .ice && g.heat >= thermalThreshold { return ice.vulnerableDamage }
      }
      return 1
    },
    onHit: { _, f, melee in
      if melee && isAttached(f) { detach(f) }
    },
    onKill: { g, f in
      if f.k == .leech {
        removeAttached(f)
        motion[f.id] = nil
      }
      if boss == .botnet && f.k == .drone {
        if let core, core.hp > 0, !dronesAlive(g) {
          exposed = 0
          ring(g, core, aimAt(g.p, core), botnet.ringCount, botnet.ringSpeed)
        }
        return .heat
      }
      return nil
    },
    onBlink: { _ in
      for entry in attached { detach(entry.foe) }
    },
    drawBack: { c, g, _ in
      guard boss == .ice, let core, core.hp > 0 else { return }
      let count = ice.zoneCount[phase(core, ice.phaseThreshold)]
      for i in 0..<count { drawFrostZone(&c, frostZone(i, g.time), g.time, i) }
    },
    drawFoe: { c, g, f, touch in
      if f.k == .leech {
        drawLeech(&c, g, f, isAttached(f), (motion[f.id]?.lunge ?? 0) > 0, touch)
        return true
      }
      if boss == .botnet && f.k == .drone {
        drawOrbitDrone(&c, g, f, touch)
        return true
      }
      if f !== core { return false }
      if boss == .botnet { drawBotnet(&c, f, dronesAlive(g), g.time, touch) }
      if boss == .ice { drawIce(&c, g, f, touch) }
      return true
    },
    drawFront: { c, g, touch in
      guard let frost, let core, core.hp > 0, core.stun <= 0 else { return }
      let active = frost.timer <= 0
      var l = mxLayer(c, alpha: active ? 1 : 0.55 + 0.4 * (1 - frost.timer / ice.lineWarning),
                      glow: "#5eefff", blur: touch ? 0 : active ? 14 : 6)
      mxStroke(&l, mxLine(frost.start.x, frost.start.y, frost.end.x, frost.end.y),
               active ? "#adf7ff" : "#7eebffc2", active ? ice.lineHalfWidth * 2 : 2,
               dash: active ? [] : [9, 6], dashOffset: active ? 0 : -g.time * 25)
    }
  )
}

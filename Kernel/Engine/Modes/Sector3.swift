import SwiftUI

// Port of src/game/sector3.ts · Sector 3 (Fork): bomber enemy, FORK // FORKBOMB and WATCHDOG // SENTINEL.

private let fork = SECTOR_3_BOSSES.fork
private let watchdog = SECTOR_3_BOSSES.watchdog
private let bomber = SECTOR_3_ENEMIES.bomber
private let copy = SECTOR_3_ENEMIES.forkCopy
private let center = Point(x: W / 2, y: H / 2)
private let vulnerable = "#ff7eb5"

private struct Detonation: PointLike {
  var x: Double
  var y: Double
  var left: Double
}

private struct Burst {
  var left: Double
  var shot: Int
  var angle: Double
}

private struct Dash {
  var from: Point
  var end: Point
  var angle: Double
  var travel: Double
  var length: Double
  var warning: Double
  var pillar: Bool
}

private func isFork(_ f: Foe) -> Bool { f.k == .boss || f.k == .forkCopy }

func createSector3(_ boss: BossId?) -> Encounter {
  var bombs: [Detonation] = []
  var splitLeft = 0.0
  var formation: [Foe] = []
  var spirals: [Int: Burst] = [:]
  var orbitOffset = 0.0
  var dash: Dash?
  var burstLeft = watchdog.burstDelay
  var watchdogShots = 0

  func mainFork(_ g: Game) -> Foe? { g.foes.first { $0.k == .boss } }
  func forkRadius(_ phase: Int) -> Double { fork.radius * fork.sizeByPhase[max(0, min(fork.sizeByPhase.count - 1, phase - 1))] }
  func orbitAngle(_ g: Game, _ slot: Int, _ count: Int) -> Double {
    g.time * fork.orbitSpeed + orbitOffset + Double(slot) * TAU / Double(count)
  }

  func splitFork(_ g: Game, _ leader: Foe) {
    let members = formation.isEmpty ? [leader] : formation
    let count = members.count * 2
    leader.phase += 1
    let phase = leader.phase
    splitLeft = fork.splitDuration
    spirals.removeAll()
    orbitOffset -= TAU / Double(2 * count)
    formation = members.enumerated().flatMap { (slot, f) -> [Foe] in
      let separationAngle = orbitAngle(g, slot, members.count) + .pi / 2
      let dx = cos(separationAngle) * fork.splitOffset
      let dy = sin(separationAngle) * fork.splitOffset
      let second = mgSpawn(g, .forkCopy, f.x + dx, f.y + dy)
      mgMove(g, f, -dx, -dy, forkRadius(phase))
      second.spawn = 0
      f.phase = phase
      second.phase = phase
      f.t = fork.cycle * Double(count).squareRoot() + Double(slot * 2) * fork.staggerCopies
      second.t = f.t + fork.staggerCopies
      mgEffect(g, "ring", f, copy.color, fork.splitDuration, "2")
      mgEffect(g, "ring", second, copy.color, fork.splitDuration, "2")
      return [f, second]
    }
    let nearest = formation.dropFirst().reduce(formation[0]) { a, b in distance(a, g.p) <= distance(b, g.p) ? a : b }
    let pushAngle = aimAt(nearest, g.p)
    let strength = max(0, 1 - distance(nearest, g.p) / fork.shockRadius)
    var distanceLeft = fork.shockDistance * strength
    while distanceLeft > 0 {
      let step = min(distanceLeft, fork.shockStep)
      mgMove(g, g.p, cos(pushAngle) * step, sin(pushAngle) * step)
      distanceLeft -= step
    }
    g.shake = max(g.shake, fork.splitShake)
    mgSound(g, "alarm")
  }

  func maybeSplitFork(_ g: Game) {
    guard let leader = mainFork(g), leader.phase - 1 < fork.splitAt.count, leader.phase >= 1 else { return }
    let threshold = fork.splitAt[leader.phase - 1]
    if threshold > 0 && leader.hp > 0 && leader.hp <= leader.max * threshold { splitFork(g, leader) }
  }

  func updateFork(_ g: Game, _ f: Foe, _ dt: Double) {
    if splitLeft > 0 { return }
    let members = formation.isEmpty ? [f] : formation
    let slot = members.firstIndex { $0 === f } ?? -1
    let angle = orbitAngle(g, slot, members.count)
    let orbit = fork.orbitRadiusByPhase[max(0, min(fork.orbitRadiusByPhase.count - 1, f.phase - 1))]
    let destination = Point(x: center.x + cos(angle) * orbit, y: center.y + sin(angle) * orbit)
    let direction = aimAt(f, destination)
    let step = min(distance(f, destination), copy.speed * dt)
    var dx = cos(direction) * step
    var dy = sin(direction) * step
    for other in members {
      let gap = distance(f, other)
      if other === f || gap >= fork.spawnSeparation { continue }
      let away = gap > 0 ? aimAt(other, f) : angle
      let separation = step * (1 - gap / fork.spawnSeparation)
      dx += cos(away) * separation
      dy += sin(away) * separation
    }
    mgMove(g, f, dx, dy, forkRadius(f.phase))
    if f.t <= 0 {
      f.t += fork.cycle * Double(members.count).squareRoot()
      spirals[f.id] = Burst(left: 0, shot: 0, angle: aimAt(f, g.p) + Double(f.seq) * fork.spiralTwist)
      f.seq += 1
    }
    guard var spiral = spirals[f.id] else { return }
    spiral.left -= dt
    while spiral.left <= 0 && spiral.shot < fork.shotCount {
      enemyShot(g, f, spiral.angle + Double(spiral.shot) * TAU / Double(fork.shotCount), fork.dartSpeed)
      spiral.shot += 1
      spiral.left += fork.shotGap
    }
    spirals[f.id] = spiral.shot >= fork.shotCount ? nil : spiral
  }

  func beginDash(_ g: Game, _ f: Foe) {
    let angle = aimAt(f, g.p), dx = cos(angle), dy = sin(angle)
    let b = g.bounds
    let radius = watchdog.radius
    let wallX = dx == 0 ? Double.infinity : ((dx > 0 ? b.right - radius : b.left + radius) - f.x) / dx
    let wallY = dy == 0 ? Double.infinity : ((dy > 0 ? b.bottom - radius : b.top + radius) - f.y) / dy
    let wallDistance = max(0, min(wallX, wallY))
    // traceWall already adds the projectile padding. Expand the pillars to the dash body radius.
    let padding = radius - 3
    let pillars = g.room.cover.map { Box(x: $0.x - padding, y: $0.y - padding, w: $0.w + 2 * padding, h: $0.h + 2 * padding) }
    let contact = traceWall(f.x, f.y, dx, dy, wallDistance, pillars, g.bounds)
    dash = Dash(
      from: Point(x: f.x, y: f.y),
      end: Point(x: f.x + dx * contact.distance, y: f.y + dy * contact.distance),
      angle: angle, travel: 0, length: contact.distance,
      warning: watchdog.warningTime[max(0, min(watchdog.warningTime.count - 1, f.phase - 1))],
      pillar: contact.distance < wallDistance
    )
    f.angle = angle
    mgSound(g, "warn")
  }

  func updateWatchdog(_ g: Game, _ f: Foe, _ dt: Double) {
    guard var d = dash else {
      if f.t <= 0 {
        watchdogShots = 0
        return beginDash(g, f)
      }
      burstLeft -= dt
      if burstLeft <= 0 {
        if watchdogShots == 0 { watchdogShots = watchdog.burstCount }
        enemyShot(g, f, aimAt(f, g.p), watchdog.burstSpeed)
        watchdogShots -= 1
        burstLeft = watchdogShots != 0 ? watchdog.burstGap : watchdog.burstInterval
      }
      return
    }
    if d.warning > 0 {
      d.warning -= dt
      dash = d
      if d.warning <= 0 { mgSound(g, "alarm") }
      return
    }
    let dx = cos(d.angle), dy = sin(d.angle)
    let before = d.travel
    d.travel = min(d.length, d.travel + watchdog.dashSpeed * dt)
    dash = d
    f.x = d.from.x + dx * d.travel
    f.y = d.from.y + dy * d.travel
    let projected = (g.p.x - d.from.x) * dx + (g.p.y - d.from.y) * dy
    let onDash = max(before, min(d.travel, projected))
    let contact = Point(x: d.from.x + dx * onDash, y: d.from.y + dy * onDash)
    if distance(contact, g.p) < watchdog.radius + watchdog.playerContactRadius { mgHurt(g) }
    if d.travel < d.length { return }
    if d.pillar {
      f.stun = max(f.stun, watchdog.pillarStun)
      mgEffect(g, "ring", f, vulnerable, watchdog.pillarStun)
      mgBurst(g, f, vulnerable)
      mgSound(g, "hit")
      g.shake = max(g.shake, watchdog.pillarShake)
    }
    f.t = watchdog.dashCooldown
    burstLeft = watchdog.burstDelay
    dash = nil
  }

  return Encounter(
    start: { g in
      if boss != .watchdog { return }
      let size = watchdog.pillarSize
      g.room.cover = watchdog.pillarColumns.flatMap { x in
        watchdog.pillarRows.map { y in Box(x: x * W - size / 2, y: y * H - size / 2, w: size, h: size) }
      }
    },
    tick: { g, dt in
      if splitLeft > 0 {
        splitLeft = max(0, splitLeft - dt)
        if splitLeft == 0 { maybeSplitFork(g) }
      }
      for i in stride(from: bombs.count - 1, through: 0, by: -1) {
        bombs[i].left -= dt
        let bomb = bombs[i]
        if bomb.left > 0 { continue }
        ring(g, bomb, aimAt(bomb, g.p), BOMBER_TUNING.shotCount, BOMBER_TUNING.shotSpeed)
        mgBurst(g, bomb, bomber.color)
        mgEffect(g, "ring", bomb, bomber.color)
        mgSound(g, "kill")
        bombs.remove(at: i)
      }
    },
    pending: { !bombs.isEmpty },
    ai: { g, f, dt in
      if f.k == .bomber {
        let direction = aimAt(f, g.p)
        let step = min(bomber.speed * dt, distance(f, g.p) - BOMBER_TUNING.contactDistance)
        if step > 0 { mgMove(g, f, cos(direction) * step, sin(direction) * step, BOMBER_TUNING.radius) }
        return true
      }
      if boss == .fork && isFork(f) {
        updateFork(g, f, dt)
        return true
      }
      if boss == .watchdog && f.k == .boss {
        updateWatchdog(g, f, dt)
        return true
      }
      return false
    },
    radius: { f in
      if f.k == .bomber { return BOMBER_TUNING.radius }
      if boss == .fork && isFork(f) { return forkRadius(f.phase) }
      if boss == .watchdog && f.k == .boss { return watchdog.radius }
      return nil
    },
    damageTarget: { g, f in
      if boss == .fork && isFork(f) { return mainFork(g) }
      return nil
    },
    damageFactor: { _, f in
      if boss == .fork && isFork(f) && splitLeft > 0 { return 0 }
      if boss == .watchdog && f.k == .boss && f.stun > 0 { return watchdog.stunDamageMultiplier }
      return 1
    },
    onHit: { g, f, _ in
      if boss == .fork && isFork(f) { maybeSplitFork(g) }
      if boss == .watchdog && f.k == .boss && f.hp > 0 && f.phase == 1 && f.hp < f.max * watchdog.phaseAt {
        f.phase = 2
        for x in watchdog.hunterSpawns { mgSpawn(g, .hunter, x * W, H / 2) }
        mgBurst(g, f, vulnerable)
        mgSound(g, "alarm")
      }
    },
    onKill: { g, f in
      if f.k != .bomber { return nil }
      bombs.append(Detonation(x: f.x, y: f.y, left: BOMBER_TUNING.armTime))
      mgSound(g, "warn")
      return nil
    },
    drawBack: { c, g, _ in
      for bomb in bombs {
        var l = mxLayer(c, alpha: sin(bomb.left * TAU * BOMBER_TUNING.warningFrequency) < 0 ? 0.38 : 1)
        hex(&l, bomb, BOMBER_TUNING.radius, "#fff2ba", g.time * 2, lineWidth: 2)
        mxRing(&l, bomb, BOMBER_TUNING.warningRadius, bomber.color, 2, dash: [4, 4])
      }
      if boss == .fork && formation.count > 1 && formation[0].hp > 0 {
        var l = mxLayer(c, alpha: 0.25)
        var p = Path()
        for (i, f) in formation.enumerated() {
          if i == 0 { p.move(to: CGPoint(x: f.x, y: f.y)) } else { p.addLine(to: CGPoint(x: f.x, y: f.y)) }
        }
        p.closeSubpath()
        mxStroke(&l, p, copy.color, 1)
      }
      if let dash {
        var l = mxLayer(c, alpha: dash.warning > 0 ? 0.8 : 0.32)
        let w = dash.warning > 0 ? 2.0 : 4.0
        mxStroke(&l, mxLine(dash.from.x, dash.from.y, dash.end.x, dash.end.y), "#ffb34a", w,
                 dash: dash.warning > 0 ? [12, 8] : [])
        mxRing(&l, dash.end, 10 + sin(g.time * 27) * 3, "#ffb34a", w)
      }
    },
    drawFoe: { c, g, f, touch in
      let forkFoe = boss == .fork && isFork(f)
      let watchdogFoe = boss == .watchdog && f.k == .boss
      if f.k != .bomber && !forkFoe && !watchdogFoe { return false }
      let color = f.flash > 0 ? "#fff" :
        watchdogFoe && f.stun > 0 ? vulnerable : forkFoe ? copy.color : bomber.color
      var l = mxLayer(c, alpha: f.spawn > 0 ? 0.5 : 1, glow: color, blur: touch ? 0 : 10)
      if forkFoe {
        let radius = forkRadius(f.phase)
        hex(&l, f, radius, color, g.time * 0.7, lineWidth: 2)
        hex(&l, f, radius * 0.48, "#fff1c0", -g.time + Double(f.id), 3, lineWidth: 2)
        // TS sets globalAlpha (not multiplies) here.
        var ring = mxLayer(c, alpha: splitLeft > 0 ? 0.75 + sin(g.time * 55) * 0.22 : 0.4, glow: color, blur: touch ? 0 : 10)
        mxRing(&ring, f, radius + 7, splitLeft > 0 ? "#fff" : copy.color, 2)
      } else if watchdogFoe {
        hex(&l, f, watchdog.radius, color, f.angle + .pi / 4, 4, lineWidth: 2)
        hex(&l, f, watchdog.radius * 0.49, "#fff1c0", f.angle, 3, lineWidth: 2)
        if f.stun > 0 {
          mxRing(&l, f, watchdog.radius + 8, vulnerable, 2)
          mxRing(&l, f, watchdog.radius + 14, vulnerable, 2)
        }
      } else {
        hex(&l, f, BOMBER_TUNING.radius, color, .pi / 6, lineWidth: 2)
        mxRing(&l, f, 4, "#fff1c0", 2)
      }
      return true
    }
  )
}

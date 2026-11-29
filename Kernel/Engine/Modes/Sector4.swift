import SwiftUI

// Port of src/game/sector4.ts · Sector 4 (Root): rootkit enemy, GHOST // ROOTKIT and ROOT // KERNEL.

private let ghost = SECTOR_4_BOSSES.ghost
private let root = SECTOR_4_BOSSES.root
private let kit = ROOTKIT_TUNING
private let kitProfile = SECTOR_4_ENEMIES.rootkit
private let origin = Point(x: W / 2, y: H / 2)
private let teleportNodes: [Point] = root.nodeX.flatMap { x in root.nodeY.map { y in Point(x: W * x, y: H * y) } }
private let cold = "#74baff"
private let ghostOrb = "ghostOrb"
private let ghostStep = "ghostStep"

/// TS WeakMap<Foe, revealUntil>, keyed by foe id (rootkits die with the room, ids are unique).
private enum RootkitReveal {
  static var until: [Int: Double] = [:]
}

func fireFirewallRing(_ g: Game, _ at: some PointLike, _ angle: Double, _ count: Int, _ sequence: Int, _ speed: Double) {
  for i in 0..<max(0, count) where (i + sequence) % root.ringGapEvery >= root.ringGapSlots {
    enemyShot(g, at, angle + Double(i) * TAU / Double(count), speed)
  }
}

private func updateRootkit(_ g: Game, _ f: Foe, _ dt: Double) {
  let angle = aimAt(f, g.p)
  f.angle = angle
  let range = distance(f, g.p)
  if range > kit.holdRange { mgMove(g, f, cos(angle) * kitProfile.speed * dt, sin(angle) * kitProfile.speed * dt) }
  if f.t <= 0 {
    fan(g, f, angle, kit.shotCount, kit.shotSpread, kit.shotSpeed)
    f.t = kit.shotInterval
    RootkitReveal.until[f.id] = g.time + kit.revealAfterShot
  }
  if range < kit.contactRadius { mgHurt(g) }
}

private func drawRootkit(_ c: inout GraphicsContext, _ g: Game, _ f: Foe, _ touch: Bool) {
  let visible = g.mods.contains(IMPLANT.cornea) || distance(f, g.p) <= kit.revealRange
    || (RootkitReveal.until[f.id] ?? 0) > g.time
  let color = f.flash > 0 && visible ? "#fff" : kitProfile.color
  var l = mxLayer(c, alpha: visible ? 1 : kit.faintAlpha, glow: kitProfile.color, blur: touch || !visible ? 0 : 10)
  l.translateBy(x: f.x, y: f.y)
  l.rotate(by: .radians(f.angle))
  var p = Path()
  p.move(to: CGPoint(x: 18, y: 0))
  for (x, y) in [(2.0, -12.0), (-14, -8), (-8, 0), (-14, 8), (2, 12)] { p.addLine(to: CGPoint(x: x, y: y)) }
  p.closeSubpath()
  if visible { mxFill(&l, p, "#1b1125") }
  mxStroke(&l, p, color, 2)
  if visible { mxRing(&l, Point(x: 5, y: 0), 3, color, 2) }
}

private func drawCore(_ c: inout GraphicsContext, _ g: Game, _ f: Foe, _ touch: Bool, _ opacity: Double = 1) {
  let ink = f.flash > 0 ? "#fff" : pink
  var l = mxLayer(c, alpha: opacity, glow: pink, blur: touch || opacity < 1 ? 0 : 13)
  if opacity < 1 { mxRing(&l, f, 29, cyan, 2.5) }
  else {
    hex(&l, f, 39, ink, g.time * 0.4, lineWidth: 2.5)
    hex(&l, f, 25, ink, -g.time * 0.65, 4, lineWidth: 2.5)
    mxRing(&l, f, 11 + sin(g.time * 5) * 1.5, ink, 2.5)
    mxRing(&l, f, 5, "#fff", 2.5)
  }
}

private func steerOrb(_ g: Game, _ shot: Shot, _ dt: Double) {
  if shot.type != ghostOrb || shot.foe != true { return }
  let heading = atan2(shot.vy, shot.vx)
  let desired = aimAt(shot, g.p) - heading
  let delta = atan2(sin(desired), cos(desired))
  let maxTurn = ghost.orbTurnRate * dt
  let next = heading + max(-maxTurn, min(maxTurn, delta))
  shot.vx = cos(next) * ghost.orbSpeed
  shot.vy = sin(next) * ghost.orbSpeed
}

private func createGhostFight() -> Encounter {
  var revealedUntil = 0.0
  var stepIn = 0.0
  func visible(_ g: Game, _ f: Foe) -> Bool { f.charge > 0 || g.time < revealedUntil }

  return Encounter(
    start: { g in
      if let f = g.foes.first(where: { $0.k == .boss }) { f.t = ghost.openingDelay }
    },
    shot: steerOrb,
    ai: { g, f, dt in
      if f.k != .boss { return false }
      if f.phase == 1 && f.hp < f.max * ghost.phaseTwoAt {
        f.phase = 2
        for i in 0..<ghost.phaseTwoAdds {
          let a = aimAt(f, g.p) + (Double(i) + 0.5) * TAU / Double(ghost.phaseTwoAdds)
          mgSpawn(g, .rootkit, f.x + cos(a) * ghost.addDistance, f.y + sin(a) * ghost.addDistance)
        }
        mgSound(g, "alarm")
      }
      stepIn -= dt
      if stepIn <= 0 {
        mgEffect(g, ghostStep, f, pink, ghost.footstepInterval)
        stepIn += ghost.footstepInterval
      }
      let a = aimAt(f, g.p)
      if f.charge > 0 {
        f.charge = max(0, f.charge - dt)
        if f.charge == 0 {
          if f.seq % 2 == 0 { ring(g, f, a, f.phase == 1 ? ghost.ringCount : ghost.phaseTwoRingCount, ghost.ringSpeed) }
          else {
            for i in 0..<ghost.orbCount {
              let angle = a + (Double(i) - Double(ghost.orbCount - 1) / 2) * ghost.orbSpread
              enemyShot(g, f, angle, ghost.orbSpeed, ghost.orbLife, ghostOrb)
            }
          }
          f.seq += 1
          f.t = f.phase == 1 ? ghost.attackGap : ghost.phaseTwoAttackGap
        }
      } else if f.t <= 0 {
        f.charge = ghost.telegraph
        mgSound(g, "warn")
      } else {
        let d = distance(f, g.p)
        let radial = max(-1, min(1, (d - ghost.orbitRange) / ghost.orbitRange))
        let tangent = f.seq % 2 == 0 ? 0.75 : -0.75
        mgMove(g, f, (cos(a) * radial - sin(a) * tangent) * ghost.speed * dt,
               (sin(a) * radial + cos(a) * tangent) * ghost.speed * dt)
      }
      if visible(g, f) && distance(f, g.p) < ghost.contactRadius { mgHurt(g) }
      return true
    },
    onHit: { g, f, _ in
      if f.k == .boss { revealedUntil = g.time + ghost.revealOnHit }
    },
    drawBack: { c, g, _ in
      for effect in g.fx where effect.type == ghostStep {
        let age = 1 - effect.t / effect.life
        var l = mxLayer(c, alpha: (1 - age) * 0.63)
        mxRing(&l, effect, 7 + age * 28, pink, 1.5)
      }
    },
    drawFoe: { c, g, f, touch in
      if f.k != .boss { return false }
      if visible(g, f) {
        drawCore(&c, g, f, touch)
        if f.charge > 0 {
          let charge = f.charge / ghost.telegraph
          mxRing(&c, f, 40 + charge * 15, f.seq % 2 == 0 ? pink : cold, 1 + 2 * (1 - charge), dash: [4, 5])
        }
      } else if g.mods.contains(IMPLANT.cornea) {
        drawCore(&c, g, f, touch, ghost.corneaAlpha)
      }
      return true
    },
    drawFront: { c, g, _ in
      for shot in g.shots where shot.type == ghostOrb && shot.foe == true && shot.life > 0 {
        let spin = g.time * 4
        hex(&c, shot, 7 + sin(spin + shot.x) * 1.5, cold, spin, 4, lineWidth: 1.6)
        mxRing(&c, shot, 3, "#fff", 1.6)
      }
    }
  )
}

private func zonesAt(_ time: Double) -> [Point] {
  (0..<root.zoneCount).map { i in
    let a = time * root.zoneDriftSpeed + Double(i) * TAU / Double(root.zoneCount)
    return Point(
      x: W * (Double(i + 1) / Double(root.zoneCount + 1)) + cos(a) * root.zoneDriftRadius,
      y: H * (i % 2 == 0 ? 0.36 : 0.64) + sin(a) * root.zoneDriftRadius
    )
  }
}

private func rootDrones(_ g: Game) -> [Foe] { g.foes.filter { $0.k == .drone && $0.hp > 0 } }
private func shielded(_ g: Game) -> Bool { rootDrones(g).count >= root.droneShieldMin }

private func createRootFight() -> Encounter {
  var core: Foe?
  var teleportIn = root.teleportInterval
  var teleportTo: Point?
  var phaseTime = 0.0
  var spiralAngle = 0.0
  var orbitAngle = 0.0

  func switchPhase(_ g: Game, _ f: Foe) {
    if f.hp <= 0 { return }
    let fraction = f.hp / f.max
    if f.phase == 1 && fraction <= root.phaseTwoAt {
      f.phase = 2
      f.x = origin.x
      f.y = origin.y
      teleportTo = nil
      for i in 0..<root.droneCount {
        let angle = Double(i) * TAU / Double(root.droneCount)
        let drone = mgSpawn(g, .drone, f.x + cos(angle) * root.droneRadius, f.y + sin(angle) * root.droneRadius)
        drone.seq = i
        drone.t = root.droneFireInterval * Double(i + 1) / Double(root.droneCount)
      }
      mgMsg(g, "ROOT · ESCUDO DE ENJAMBRE")
    } else if f.phase == 2 && fraction < root.phaseThreeAt {
      f.phase = 3
      phaseTime = 0
      f.t = root.spiralOpening
      f.seq = 0
      spiralAngle = aimAt(f, g.p) - TAU / Double(2 * root.spiralArms)
      for drone in rootDrones(g) { drone.hp = 0 }
      g.heatFloor = root.heatFloor
      g.heat = max(g.heat, root.heatFloor)
      g.vent = 0
      mgMsg(g, "ROOT · COMPRESIÓN DE ARENA · OVERCLOCK")
    } else { return }
    for shot in g.shots where shot.foe == true { shot.life = 0 }
    mgBurst(g, f, pink)
    mgSound(g, "alarm")
  }

  func updateFirewall(_ g: Game, _ f: Foe, _ dt: Double) {
    teleportIn -= dt
    if teleportTo == nil && teleportIn <= root.teleportWarning {
      let others = teleportNodes.filter { distance($0, f) > root.teleportClearance }
      let safe = others.filter { distance($0, g.p) > root.teleportClearance }
      let options = safe.isEmpty ? others : safe
      if !options.isEmpty { teleportTo = options[Int(rnd() * Double(options.count))] }
      mgSound(g, "warn")
    }
    if teleportIn <= 0, let to = teleportTo {
      mgBurst(g, f, pink)
      f.x = to.x
      f.y = to.y
      mgBurst(g, f, pink)
      teleportTo = nil
      teleportIn = root.teleportInterval
    }
    if f.t <= 0 {
      fireFirewallRing(g, f, aimAt(f, g.p), root.ringCount, f.seq, root.ringSpeed[f.seq % root.ringSpeed.count])
      f.seq += 1
      f.t = root.ringInterval
    }
  }

  func updateSpiral(_ g: Game, _ f: Foe) {
    if f.t > 0 { return }
    let arms = root.spiralArms / 2
    let base = spiralAngle + Double(f.seq) * root.spiralCadence * root.spiralRotation
    let step = TAU / Double(root.spiralArms)
    let wobble = root.spiralWobble * sin(Double(f.seq) / Double(root.spiralSafeSteps))
    for i in 0..<arms {
      enemyShot(g, f, base + Double(i * 2) * step - wobble, root.spiralSpeed)
      enemyShot(g, f, base + Double(i * 2 + 1) * step + wobble, root.spiralSpeed)
    }
    f.seq += 1
    f.t += root.spiralCadence
  }

  return Encounter(
    start: { g in
      core = g.foes.first { $0.k == .boss }
      core?.t = root.openingDelay
    },
    tick: { g, dt in
      guard let core, core.hp > 0 else { return }
      if core.phase == 2 {
        orbitAngle += root.droneOrbitSpeed * dt
        if zonesAt(g.time).contains(where: { distance($0, g.p) <= root.zoneRadius }) {
          mgTemp(g, -root.zoneCooling * dt)
          g.cooling = true
        }
      } else if core.phase == 3 {
        phaseTime = min(root.shrinkDuration, phaseTime + dt)
        let size = 1 - (1 - root.arenaScale) * phaseTime / root.shrinkDuration
        let x = W * (1 - size) / 2
        let y = H * (1 - size) / 2
        g.bounds = Bounds(left: x, right: ARENA_BOUNDS.right - x, top: y, bottom: ARENA_BOUNDS.bottom - y)
      }
    },
    ai: { g, f, dt in
      if f.k == .drone, let core, core.phase == 2 {
        let angle = orbitAngle + Double(f.seq) * TAU / Double(root.droneCount)
        f.x = core.x + cos(angle) * root.droneRadius
        f.y = core.y + sin(angle) * root.droneRadius
        if f.t <= 0 {
          enemyShot(g, f, aimAt(f, g.p), root.droneBulletSpeed)
          f.t = root.droneFireInterval
        }
        return true
      }
      if f.k != .boss { return false }
      switchPhase(g, f)
      if f.phase == 1 { updateFirewall(g, f, dt) }
      if f.phase == 3 { updateSpiral(g, f) }
      if distance(f, g.p) < root.contactRadius { mgHurt(g) }
      return true
    },
    damageFactor: { g, f in
      f.k == .boss && f.phase == 2 && shielded(g) ? 0 : 1
    },
    onHit: { g, f, _ in
      if f.k == .boss { switchPhase(g, f) }
    },
    onKill: { g, f in
      if f.k == .drone { return .heat }
      if f.k != .boss { return nil }
      for i in 0..<root.deathRings {
        mgEffect(g, "ring", f, i % 2 == 1 ? cyan : pink, root.deathRingLife, String(i + 1))
        mgBurst(g, f, i % 2 == 1 ? cyan : pink)
      }
      g.shake = root.deathShake
      return nil
    },
    drawBack: { c, g, touch in
      guard let core, core.hp > 0 else { return }
      if core.phase == 1 {
        for node in teleportNodes {
          let target = node == teleportTo
          var l = mxLayer(c, alpha: target ? 0.5 + 0.5 * abs(sin(g.time * 36)) : 0.24)
          hex(&l, node, target ? 38 : 15, pink, g.time * 0.65, lineWidth: 1.5)
          if target { mxRing(&l, node, 44, pink, 1.5) }
        }
      } else if core.phase == 2 {
        var l = mxLayer(c, glow: cold, blur: touch ? 0 : 11)
        for zone in zonesAt(g.time) {
          mxFill(&l, mxCircle(zone.x, zone.y, root.zoneRadius), "#5f9ee02a")
          mxRing(&l, zone, root.zoneRadius, "#85c0ffbb", 2, dash: [5, 8])
          mxRing(&l, zone, root.zoneRadius * 0.75, "#85c0ff44", 2, dash: [5, 8])
        }
      } else if phaseTime < root.shrinkDuration {
        let x = W * (1 - root.arenaScale) / 2
        let y = H * (1 - root.arenaScale) / 2
        mxStroke(&c, mxRect(x, y, W - 2 * x, H - 2 * y), "#ff347b99", 2, dash: [9, 8])
      }
    },
    drawFoe: { c, g, f, touch in
      if f.k == .drone {
        drawOrbitDrone(&c, g, f, touch)
        return true
      }
      if f.k != .boss { return false }
      drawCore(&c, g, f, touch)
      if f.phase == 2 {
        let on = shielded(g)
        var l = mxLayer(c, alpha: on ? 0.92 : 0.22)
        mxRing(&l, f, 48 + sin(g.time * 3) * 2, "#66d5ff", 2.5, dash: on ? [] : [5, 7])
      }
      if f.phase == 3 {
        mxRing(&c, f, 46 + sin(g.time * 7) * 4, pink, 1.2)
      }
      return true
    }
  )
}

func createSector4(_ boss: BossId?) -> Encounter {
  let fight = boss == .ghost ? createGhostFight() : boss == .root ? createRootFight() : Encounter()
  RootkitReveal.until.removeAll()
  let fightAi = fight.ai, fightDrawFoe = fight.drawFoe
  fight.radius = { f in
    if f.k == .rootkit { return kit.radius }
    if f.k == .drone && boss == .root { return root.droneHitRadius }
    if f.k == .boss && boss == .ghost { return ghost.radius }
    if f.k == .boss && boss == .root { return root.radius }
    return nil
  }
  fight.ai = { g, f, dt in
    if f.k != .rootkit { return fightAi?(g, f, dt) ?? false }
    updateRootkit(g, f, dt)
    return true
  }
  fight.drawFoe = { c, g, f, touch in
    if f.k != .rootkit { return fightDrawFoe?(&c, g, f, touch) ?? false }
    drawRootkit(&c, g, f, touch)
    return true
  }
  return fight
}

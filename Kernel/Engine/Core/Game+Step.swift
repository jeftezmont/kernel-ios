import Foundation

// sim.ts: step(), tick(), advanceFx() and the base enemy ai().

private func dist(_ a: some PointLike, _ b: some PointLike) -> Double { hypot(a.x - b.x, a.y - b.y) }
private let tuning = IMPLANT_TUNING
private let vfx = VFX_TUNING
private let weaponTuning = WEAPON_TUNING
private let upgrades = WEAPON_UPGRADES

extension Game {
  func step(_ dt: Double, _ i: Input) {
    if state != .play { return }
    runTime += dt
    let wasBreaching = breaching
    let slowed = min(dt, slow)
    slow = max(0, slow - dt)
    let frozen = min(dt, weaponHitstop)
    weaponHitstop -= frozen
    if stop > 0 {
      stop -= dt
    } else {
      let active = dt - frozen, slowWorld = max(0, slowed - frozen)
      tick(dt - slowed + slowed * tuning.cornea.timeScale, i,
           active - slowWorld + slowWorld * tuning.cornea.timeScale)
    }
    ghost = max(0, ghost - dt)
    overdrive = max(0, overdrive - dt)
    if drone > 0 && state == .play { droneStep(dt) }
    // Audit: a Backup revive inside tick() already cleared the breach; don't overwrite its 0 °C.
    if wasBreaching && breach > 0 {
      breach = max(0, breach - dt)
      if breach <= 1e-9 {
        breach = 0
        heat = tuning.nullwall.recoveryHeat
      }
    }
  }

  func tick(_ dt0: Double, _ i: Input, _ worldDt: Double) {
    var dt = dt0
    time += worldDt
    idle += dt
    sinceKill += dt
    noticeTime -= dt
    cosmeticToastTime -= dt
    shieldShake = max(0, shieldShake - dt)
    let shakeDecay = dt * 22
    shake = max(0, shake - shakeDecay)
    let kickLength = hypot(kick.x, kick.y)
    if kickLength != 0 {
      let decay = max(0, kickLength - shakeDecay) / kickLength
      kick.x *= decay
      kick.y *= decay
    }
    damageFlash -= dt
    inv -= dt
    blinkCD -= dt
    fireCD -= dt
    let coolant = mods.contains(IMPLANT.coolant)
    let ventCooling = coolant ? tuning.coolant.ventCooling : tuning.heat.ventCooling
    let passiveDelay = coolant ? tuning.coolant.passiveDelay : tuning.heat.passiveDelay
    let passiveCooling = coolant ? tuning.coolant.passiveCooling : tuning.heat.passiveCooling
    if vent > 0 {
      vent -= dt
      heat = max(tuning.heat.ventFloor, heat - dt * ventCooling)
    } else if coolant {
      let coolingTime = min(dt, max(0, sinceKill - passiveDelay))
      if coolingTime > 0 { temp(-coolingTime * passiveCooling * runMods.coolingRate) }
    } else if idle > passiveDelay { temp(-dt * passiveCooling * runMods.coolingRate) }
    // The unmodified rail has a brief visual charge within its cooldown.
    if weaponUpgrade().mod == .chargedRail {
      railCharging = false
    } else if weapon != 3 || !railAiming {
      railCharging = false
      railCharge = 0
    } else if !railCharging && fireCD <= vfx.railChargeLife {
      railCharging = true
      railCharge = vfx.railChargeLife
      weaponSound("charge")
    } else { railCharge = max(0, railCharge - dt) }
    // Hitstop freezes the action, not the thermal or weapon clocks.
    if worldDt == 0 { return }
    dt = worldDt
    let speed = 228 * (hot ? 1.18 : 1) * (mods.contains(IMPLANT.hydraulics) ? tuning.hydraulics.speedMultiplier : 1)
    let len = hypot(i.dx, i.dy) == 0 ? 1 : hypot(i.dx, i.dy)
    move(p, (i.dx / len) * speed * dt, (i.dy / len) * speed * dt)
    aim = atan2(i.aim.y - p.y, i.aim.x - p.x)
    fireFromInput(i.fire, dt)
    if state != .play { return }
    if room.clear {
      let n = neighbors()
      let side =
        p.y <= 19 && i.dy < 0 ? 0
        : p.x >= W - 19 && i.dx > 0 ? 1
        : p.y >= H - 19 && i.dy > 0 ? 2
        : p.x <= 19 && i.dx < 0 ? 3
        : -1
      if side >= 0, let destination = n[side],
         (side % 2 != 0 ? abs(p.y - H / 2) : abs(p.x - W / 2)) < DOOR_HALF_WIDTH {
        crossDoor(destination, side)
        return
      }
    }
    let hostileDt = { self.breaching ? dt * tuning.nullwall.enemyTimeScale : dt }
    cooling = false
    for encounter in encounters { encounter.tick?(self, hostileDt()) }
    if heatFloor != 0 {
      vent = 0
      heat = max(heat, heatFloor)
      move(p, 0, 0)
    }
    for f in foes {
      let elapsed = hostileDt()
      let activeSlow = f.prismaSlow ?? 0
      let slow = min(elapsed, activeSlow)
      if slow != 0 { f.prismaSlow = activeSlow - slow }
      ai(f, elapsed - slow * (1 - upgrades.prisma.blueSpeedMultiplier))
      if state != .play { return }
    }
    if let trap = roomTrap {
      advanceRoomTrap(self, trap, dt)
      if state != .play { return }
    }
    // JS for…of over `this.shots`: sees shots appended during the loop, but keeps walking the
    // old array if `this.shots` is replaced (clearHostileShots).
    var list = shots
    var generation = shotsGeneration
    var index = 0
    while true {
      if shotsGeneration == generation { list = shots } else { generation = -1 }
      if index >= list.count { break }
      let s = list[index]
      index += 1
      if s.life <= 0 { continue }
      if s.type == "haz" {
        advanceWave(s, dt)
        if state != .play { return }
        continue
      }
      let step = s.foe ? hostileDt() : dt
      if s.foe { for encounter in encounters { encounter.shot?(self, s, step) } }
      s.life -= step
      if !s.foe {
        let baseTrail = s.type == "disc" ? vfx.discTrail : s.type == "pellet" ? vfx.pelletTrail : vfx.defaultTrail
        let limit = jsRound(baseTrail * (hot ? vfx.trailOverclock : 1))
        // Limit includes the current position used as the ribbon's final point.
        while !s.trail.isEmpty && s.trail.count >= limit - 1 { s.trail.removeFirst() }
        s.trail.append(Point(x: s.x, y: s.y))
      }
      if s.life <= 0 && s.weaponMod == .magnetDisc && s.returning != true { startDiscReturn(s) }
      if s.returning == true {
        seekDiscReturn(s, step)
        if s.life <= 0 { continue }
      } else if s.type == "rail" {
        if !advanceRail(s, step) { continue }
      } else {
        let x = s.x + s.vx * step, y = s.y + s.vy * step
        if s.x < bounds.left || s.x > bounds.right || s.y < bounds.top || s.y > bounds.bottom {
          s.life = 0
          continue
        }
        let bx = x < bounds.left + 13 || x > bounds.right - 13 || solid(x, s.y, 3),
          by = y < bounds.top + 13 || y > bounds.bottom - 13 || solid(s.x, y, 3)
        if bx || by {
          if !s.foe && hiddenNullwallWall != nil {
            let speed = hypot(s.vx, s.vy)
            let dx = s.vx / speed, dy = s.vy / speed
            let hit = traceWall(s.x, s.y, dx, dy, speed * step, room.cover, bounds)
            hitNullwall(hit.side, Point(x: s.x + dx * hit.distance, y: s.y + dy * hit.distance))
          }
          if !bounceProjectile(s, bx, by) { continue }
        } else {
          s.x = x
          s.y = y
        }
      }
      if s.foe {
        if dist(s, p) < 14 {
          hurt()
          s.life = 0
          if state != .play { return }
        }
      } else {
        var j = 0
        while j < foes.count {
          let f = foes[j]
          j += 1
          if f.hp <= 0 || f.spawn > 0 || s.hit.contains(f.id) ||
            dist(s, f) > foeRadius(f) + (s.type == "disc" ? 12 : 4) { continue }
          s.hit.insert(f.id)
          let shotgun = weaponTuning[2], prisma = upgrades.prisma
          let close = s.type == "pellet" && dist(p, f) < shotgun.closeRange
          let bouncedDamage = s.bounced != 0 && mods.contains(IMPLANT.ricochet) ? tuning.ricochet.damageMultiplier : 1
          let hitColor = s.type == "pellet" ? vfx.colors[2] : s.prisma.map { prisma.colors[$0] } ?? cyan
          let hit = self.hit(
            f,
            s.dmg * bouncedDamage * (s.prisma == 0 ? prisma.redDamageMultiplier : 1),
            s.bounced > 0,
            atan2(s.vy, s.vx),
            s.overclocked ?? false,
            hitColor)
          if state != .play { return }
          if hit && s.prisma == 1 { f.prismaSlow = prisma.blueDuration }
          if hit && s.prisma == 2 { temp(prisma.yellowHeat) }
          if s.type == "rail" && s.weaponMod != .piercingRail && s.hit.count >= weaponTuning[3].pierceTargets {
            s.life = 0
            break
          }
          if s.type == "pellet" {
            if close && hit { particles("pixel", f, vfx.colors[2], vfx.shatterCount) }
            if hit {
              f.stun = max(f.stun, shotgun.hitStun)
              if close && !fx.contains(where: { $0.type == "vent" }) {
                temp(-shotgun.closeCooling)
                effect("vent", f, cyan, 0.18)
              }
            }
            s.life = 0
            break
          }
        }
      }
    }
    shots = shots.filter { $0.life > 0 }
    foes = foes.filter { $0.hp > 0 }
    if !room.clear && foes.isEmpty && !encounters.contains(where: { $0.pending?() ?? false }) {
      room.clear = true
      sound.append("unlock")
      if room.type == .combat && !room.rewarded {
        room.rewarded = true
        awardFragments(PROGRESSION.roomFragments)
        writeSave(save)
        let reward = combatRewardPosition(room)
        if rollCombatChest() { room.chests.append(createChest(.common, reward.x, reward.y)) }
        msg(introductoryRoom == 0 ? "SECTOR DESPEJADO · BUSCA LA PUERTA COFRE" : "SECTOR DESPEJADO")
        if introductoryRoom >= 0 && introductoryRoom < 2 && room.orbs.isEmpty {
          room.orbs.append(Orb(x: reward.x, y: reward.y, kind: .curacion))
        }
        if rnd() < 0.22 {
          grant(rnd() < 0.5 ? "Carga de PEM" : "Reparación de escudo")
        }
      }
    }
    if state == .play {
      room.orbs = room.orbs.filter { orb in
        if dist(orb, p) > ORB_PICKUP_RADIUS || !canCollectOrb(orb) { return true }
        collectOrb(orb)
        return false
      }
    }
    for c in loot {
      let d = dist(c, p)
      if d < (mods.contains(IMPLANT.magnet) ? tuning.magnet.radius : PLAYER_TUNING.baseCreditRadius) {
        let k = min(1, (dt * 380) / (d == 0 ? 1 : d))
        c.x += (p.x - c.x) * k
        c.y += (p.y - c.y) * k
      }
      if d < CREDIT_PICKUP_RADIUS { collectCredit(c) }
    }
    // Prompt 20: pickups are collected by walking over them, on every control scheme.
    loot = loot.filter { $0.v != 0 }
    room.vaultKeys = room.vaultKeys.filter { key in
      if dist(key, p) > KEY_PICKUP_RADIUS { return true }
      collectVaultKey()
      return false
    }
    if canCollectFragments { collectFragments() }
    advanceFx(dt)
  }

  func advanceFx(_ dt: Double) {
    for f in fx {
      f.t -= dt
      f.x += f.vx * dt
      f.y += (f.vy - (f.type == "text" ? 35 : 0)) * dt
    }
    fx = fx.filter { $0.t > 0 }
  }

  func ai(_ f: Foe, _ dt: Double) {
    if f.hp <= 0 { return }
    f.flash -= dt
    f.shieldFlash -= dt
    f.spawn -= dt
    if f.spawn > 0 { return }
    f.stun -= dt
    if f.stun > 0 { return }
    f.t -= dt
    if encounters.contains(where: { $0.ai?(self, f, dt) ?? false }) { return }
    let a = atan2(p.y - f.y, p.x - f.x), d = dist(f, p), v = enemies[f.k].speed * runMods.enemySpeed
    func shoot(_ a: Double, _ v: Double = 175) {
      projectile(f, a, v, "hostile", 1, 7, 0, true)
    }
    if f.k == .hunter && f.charge > 0 {
      f.charge -= dt
      if f.charge < 0.35 { move(f, cos(f.angle) * 690 * dt, sin(f.angle) * 690 * dt) }
      if d < 26 { hurt() }
      return
    }
    let ghosted = ghost > 0 && (f.k == .node || f.k == .sentry)
    if !ghosted { f.angle = a }
    if f.k == .sentry {
      let radial = clamp((d - 210) / 80, -1, 1)
      move(f, (cos(a) * radial - sin(a) * 0.7) * v * dt, (sin(a) * radial + cos(a) * 0.7) * v * dt)
      if !ghosted && f.t <= 0 {
        let early = introductoryRoom >= 0 && introductoryRoom < 2
        shoot(a, early ? 135 : 200)
        f.burst += 1
        f.t = early ? 2.2 : f.burst.truncatingRemainder(dividingBy: 3) != 0 ? 0.16 : 1.8
      }
    }
    if f.k == .aegis {
      if d > 80 { move(f, cos(a) * v * dt, sin(a) * v * dt) }
      if f.t <= 0 {
        shoot(a)
        f.t = 1.8
      }
    }
    if f.k == .node && !ghosted && f.t <= 0 {
      for j in 0..<9 { shoot(Double(f.seq) * 0.28 + (Double(j) * TAU) / 9, 133) }
      f.seq += 1
      f.t = 1.75
    }
    if f.k == .hunter && f.t <= 0 {
      f.charge = 1
      f.t = 2.8
      sound.append("warn")
    }
    if f.k == .boss {
      if f.hp < f.max * 0.5 && f.phase == 1 {
        f.phase = 2
        stop = 0.06
        burst(f, pink)
        sound.append("alarm")
      }
      if f.t <= 0 {
        f.seq += 1
        let phase = f.seq % 4
        if phase == 1 || phase == 3 {
          // Wiki · Jefes: floor 1 alternates rings of 20 and 28 bullets.
          let count = level == 1 ? (phase == 1 ? 20 : 28) : 28
          fireFirewallRing(self, f.point, a, count, f.seq, phase == 1 ? 140 : 175)
          f.t = 2
        } else if phase == 0 && f.phase == 2 && foes.count < 4 {
          spawn(.sentry, f.x - rs(130), f.y)
          spawn(.sentry, f.x + rs(130), f.y)
          f.t = 2.6
        } else {
          f.charge = 2.45
          f.angle = a - 1.05
          f.burst = f.angle
          f.t = 3.2
          sound.append("warn")
        }
      }
      if f.charge > 0 {
        f.charge -= dt
        f.angle = f.burst + max(0, 1.65 - f.charge) * 1.12
        if f.charge < 1.65 && cos(a - f.angle) > 0 && abs(sin(a - f.angle) * d) < 12 { hurt() }
      }
    }
    if d < (f.k == .boss ? 42 : 20) { hurt() }
  }
}

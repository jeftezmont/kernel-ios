import Foundation

// sim.ts: blink, EMP, weapons, projectiles, damage, kills and player damage.

private func dist(_ a: some PointLike, _ b: some PointLike) -> Double { hypot(a.x - b.x, a.y - b.y) }
private let tuning = IMPLANT_TUNING
private let katana = KATANA_TUNING
private let vfx = VFX_TUNING
private let weaponTuning = WEAPON_TUNING
private let upgrades = WEAPON_UPGRADES

extension Game {
  func blink(_ input: Input) {
    if state != .play || blinkCD > 0 || vent > 0 { return }
    let from = p.point
    let disc = shots.first { $0.type == "disc" }
    burst(p, cyan)
    if let disc {
      let tx = clamp(disc.x, bounds.left + 18, bounds.right - 18),
        ty = clamp(disc.y, bounds.top + 18, bounds.bottom - 18)
      p = MutablePoint(x: tx, y: ty)
      for b in room.cover
      where solid(tx, ty, 11) && tx > b.x - 11 && tx < b.x + b.w + 11 && ty > b.y - 11 && ty < b.y + b.h + 11 {
        let edges = [
          Point(x: b.x - 12, y: ty),
          Point(x: b.x + b.w + 12, y: ty),
          Point(x: tx, y: b.y - 12),
          Point(x: tx, y: b.y + b.h + 12),
        ]
        p = MutablePoint(edges.sorted { dist($0, disc) < dist($1, disc) }[0])
      }
      shots = shots.filter { $0 !== disc }
    } else {
      let a = input.dx != 0 || input.dy != 0 ? atan2(input.dy, input.dx) : tactile ? aim + .pi : aim
      for _ in 0..<14 { move(p, cos(a) * 9, sin(a) * 9) }
    }
    burst(p, cyan)
    effect("blink", from, cyan, vfx.blinkLife, "\(jsNumber(p.x)),\(jsNumber(p.y))")
    inv = max(inv, 0.35)
    blinkCD = blinkCooldown
    slow = mods.contains(IMPLANT.cornea) ? tuning.cornea.duration : 0
    ghost = mods.contains(IMPLANT.ghost) ? tuning.ghost.duration : 0
    temp(9)
    idle = 0
    sound.append("blink")
    for encounter in encounters { encounter.onBlink?(self) }
  }

  func pulse() {
    if emp <= 0 || state != .play { return }
    emp -= 1
    clearHostileShots()
    for f in foes where dist(f, p) < 360 { f.stun = 1.7 }
    effect("emp", p, cyan, 0.7)
    shake = 5
    sound.append("emp")
  }

  @discardableResult
  func projectile(_ p: some PointLike, _ a: Double, _ speed: Double, _ type: String, _ dmg: Double, _ life: Double,
                  _ bounce: Int = 0, _ foe: Bool = false, _ overclocked: Bool = false) -> Shot {
    let shot = Shot(x: p.x, y: p.y, vx: cos(a) * speed, vy: sin(a) * speed, foe: foe, type: type, life: life,
                    bounce: bounce, bounced: 0, dmg: dmg, overclocked: overclocked)
    shots.append(shot)
    return shot
  }

  func railBounceCount(_ fullCharge: Bool = false) -> Int {
    weaponTuning[3].bounces +
      (mods.contains(IMPLANT.ricochet) ? tuning.ricochet.extraBounces : 0) +
      (fullCharge ? upgrades.chargedRail.extraBounces : 0)
  }

  /// The rail's (bouncing) aim line from the player along `aim`.
  func railPath(_ barrel: Bool = false, _ path: [Point] = [], _ bounces: Int? = nil) -> [Point] {
    let bounces = bounces ?? railBounceCount()
    var path = path
    var dx = cos(aim), dy = sin(aim)
    var x = p.x, y = p.y, remaining = vfx.railVisualRange
    func write(_ i: Int, _ x: Double, _ y: Double) {
      if i < path.count { path[i] = Point(x: x, y: y) } else { path.append(Point(x: x, y: y)) }
    }
    for segment in 0...max(0, bounces) {
      let trace = traceWall(x, y, dx, dy, remaining, room.cover, bounds)
      if segment == 0 {
        let offset = barrel ? min(vfx.muzzleOffset[3], trace.distance) : 0
        write(0, x + dx * offset, y + dy * offset)
      }
      x += dx * trace.distance
      y += dy * trace.distance
      write(segment + 1, x, y)
      if path.count > segment + 2 { path.removeSubrange((segment + 2)...) }
      remaining -= trace.distance
      if remaining <= 0 || (!trace.flipX && !trace.flipY) { break }
      if trace.flipX { dx *= -1 }
      if trace.flipY { dy *= -1 }
    }
    return path
  }

  func cancelChargedShot() {
    if chargedRailElapsed == nil { return }
    chargedRailElapsed = nil
    railCharge = 0
  }

  func pressFire() {
    if state != .play || fireCD > 0 { return }
    if weaponUpgrade().mod == .chargedRail {
      if chargedRailElapsed != nil { return }
      chargedRailElapsed = 0
      weaponSound("charge")
    } else { fire() }
  }

  func fireFromInput(_ held: Bool, _ dt: Double) {
    if weaponUpgrade().mod != .chargedRail {
      cancelChargedShot()
      if held && fireCD <= 0 { fire() }
      return
    }
    if held && chargedRailElapsed == nil { pressFire() }
    guard var elapsed = chargedRailElapsed else { return }
    if held { elapsed += dt; chargedRailElapsed = elapsed }
    let full = elapsed >= upgrades.chargedRail.duration - Double.ulpOfOne
    if !held || full { fire(full) }
    else { railCharge = vfx.railChargeLife * (1 - elapsed / upgrades.chargedRail.duration) }
  }

  func fire(_ fullCharge: Bool = false) {
    let w = weapon, a = aim, hot = self.hot
    let up = weaponUpgrade()
    let mod = up.mod
    let d = (hot ? tuning.heat.overclockDamage : 1) * weaponDamageMultiplier(up.level)
    let b = mods.contains(IMPLANT.ricochet) ? tuning.ricochet.extraBounces : 0
    if w == 0 {
      let discs = shots.filter { $0.type == "disc" }
      if discs.count >= (mod == .doubleDisc ? upgrades.doubleDisc.limit : 1) {
        // Prompt 32: with touch aim assist, a new throw replaces the oldest disc still bouncing, so the
        // shot always leaves toward the bracketed enemy. On desktop the single disc stays (blink to disc).
        // Audit: only a disc that already bounced (or is returning) is replaced; a fresh one keeps flying,
        // otherwise holding fire would delete every disc ~124 px out.
        if !discRecycle || !(discs[0].bounced != 0 || discs[0].returning == true) { return }
        if let i = shots.firstIndex(where: { $0 === discs[0] }) { shots.remove(at: i) }
      }
    }
    fireCD = weaponTuning[w].cooldown
    weaponSound(["throw", "slash", "shot", "rail"][w])
    let color = vfx.colors[w]
    kick.x = cos(a) * vfx.cameraKick[w]
    kick.y = sin(a) * vfx.cameraKick[w]
    let muzzle = {
      self.effect("muzzle", Point(x: self.p.x + cos(a) * vfx.muzzleOffset[w], y: self.p.y + sin(a) * vfx.muzzleOffset[w]),
                  color, vfx.muzzleLife, "\(a)|\(jsNumber(vfx.muzzleWidth[w]))")
    }
    if w != 1 { muzzle() }
    if w == 0 {
      let disc = weaponTuning[0]
      projectile(p, a, disc.speed, "disc", disc.damage * d, disc.life, disc.bounces + b, false, hot).weaponMod = mod
    }
    if w == 3 {
      cancelChargedShot()
      railCharge = 0
      railCharging = false
      let rail = weaponTuning[3]
      let charged = fullCharge && mod == .chargedRail
      let damage = rail.damage * d * (charged ? upgrades.chargedRail.damageMultiplier : 1)
      let bounces = railBounceCount(charged)
      projectile(p, a, rail.speed, "rail", damage, rail.life, bounces, false, hot).weaponMod = mod
      let beam = effect("beam", p, color, vfx.railBeamLife)
      beam.path = railPath(true, [], bounces)
      beam.overclocked = hot
    }
    if w == 2 {
      let shotgun = weaponTuning[2]
      let count = mod == .sevenPellets ? upgrades.sevenPellets.count : shotgun.projectiles
      let bounces = mod == .ricochetPellets ? upgrades.ricochetPellets.bounces : shotgun.bounces
      let half = Double(count - 1) / 2
      var i = -half
      while i <= half {
        projectile(p, a + i * shotgun.spread, shotgun.speed, "pellet", shotgun.damage * d,
                   shotgun.life, bounces, false, hot).weaponMod = mod
        i += 1
      }
      move(p, -cos(a) * vfx.recoilShotgunPx, -sin(a) * vfx.recoilShotgunPx)
    }
    if w == 1 {
      for _ in 0..<4 { move(p, cos(a) * 7, sin(a) * 7) }
      muzzle()
      let slash = effect("slash", p, color, vfx.slashLife, "\(a)")
      slash.overclocked = hot
      if hot { particles("ember", p, color, vfx.emberCount, a) }
      let arc = self.hot ? 1.8 : 1.15
      let near = { (q: Point) -> Bool in
        dist(q, self.p) < 103 && cos(atan2(q.y - self.p.y, q.x - self.p.x) - a) > cos(arc)
      }
      if let nullwall = hiddenNullwallWall {
        let mark = nullwallWallPoint(nullwall.side)
        if near(mark) {
          let length = dist(p, mark)
          let impact = traceWall(p.x, p.y, (mark.x - p.x) / length, (mark.y - p.y) / length, length, room.cover, bounds)
          hitNullwall(impact.side, mark)
        }
      }
      for s in shots where s.foe && s.life > 0 && near(s.point) {
        s.foe = false
        s.vx = cos(a) * 600
        s.vy = sin(a) * 600
        s.dmg = weaponTuning[1].reflectedDamage * (mod == .parry ? upgrades.parry.damageMultiplier : 1)
        s.type = "reflected"
        if mod == .parry { temp(upgrades.parry.heat) }
        stop = 0.05
      }
      let range = hot ? katana.waveRangeOverclock : katana.waveRange
      let melee = IdSet()
      let angles = mod == .doubleWave ? [a - upgrades.doubleWave.angle, a + upgrades.doubleWave.angle] : [a]
      for direction in angles {
        let wave = projectile(p, direction, katana.waveSpeed, "haz", katana.waveDamage * d, range / katana.waveSpeed, 0, false, hot)
        wave.duration = wave.life
        wave.melee = melee
      }
      var i = 0
      while i < foes.count {
        let f = foes[i]
        i += 1
        if !near(f.point) { continue }
        melee.add(f.id)
        if hit(f, weaponTuning[1].damage * d, false, a, hot, color, true) {
          slash.label = "\(a)|hit"
          weaponHitstop = vfx.hitstop
        }
      }
    }
  }

  func advanceRail(_ shot: Shot, _ dt: Double) -> Bool {
    if shot.x < bounds.left || shot.x > bounds.right || shot.y < bounds.top || shot.y > bounds.bottom {
      shot.life = 0
      return false
    }
    let speed = hypot(shot.vx, shot.vy)
    var remaining = speed * dt
    while remaining > 0 {
      let dx = shot.vx / speed, dy = shot.vy / speed
      let impact = traceWall(shot.x, shot.y, dx, dy, remaining, room.cover, bounds)
      shot.x += dx * impact.distance
      shot.y += dy * impact.distance
      remaining -= impact.distance
      if !impact.flipX && !impact.flipY { break }
      hitNullwall(impact.side, shot)
      if !bounceProjectile(shot, impact.flipX, impact.flipY) { return false }
    }
    return true
  }

  func bounceProjectile(_ shot: Shot, _ flipX: Bool, _ flipY: Bool) -> Bool {
    let remainingBounces = shot.bounce
    shot.bounce -= 1
    if remainingBounces <= 0 {
      if shot.weaponMod == .magnetDisc { startDiscReturn(shot) } else { shot.life = 0 }
      return false
    }
    if flipX { shot.vx *= -1 }
    if flipY { shot.vy *= -1 }
    shot.bounced += 1
    shot.hit.removeAll()
    let prisma = upgrades.prisma
    if shot.weaponMod == .prisma { shot.prisma = (shot.bounced - 1) % prisma.colors.count }
    let color = shot.prisma.map { prisma.colors[$0] } ?? cyan
    particles("spark", shot, color, vfx.bounceSparks, atan2(shot.vy, shot.vx))
    if let index = shot.prisma { effect("prismaBounce", shot, color, prisma.bounceLife, "\(index)") }
    else { effect("ring", shot, color, vfx.bounceFlareLife, jsNumber(vfx.bounceRingScale)) }
    weaponSound("ricochet")
    return true
  }

  func startDiscReturn(_ shot: Shot) {
    shot.returning = true
    shot.life = upgrades.magnetDisc.returnLife
    shot.hit.removeAll()
  }

  func seekDiscReturn(_ shot: Shot, _ dt: Double) {
    let settings = upgrades.magnetDisc
    let speed = weaponTuning[0].speed
    let playerDistance = dist(shot, p)
    if playerDistance < settings.catchRadius || shot.life <= 0 {
      shot.life = 0
      return
    }
    var nearest = settings.range
    var target: Point = p.point
    var targetIsPlayer = true
    for f in foes {
      if f.hp <= 0 || f.spawn > 0 || shot.hit.contains(f.id) { continue }
      let d = dist(shot, f)
      if d >= nearest { continue }
      if d > 0 && traceWall(shot.x, shot.y, (f.x - shot.x) / d, (f.y - shot.y) / d, d, room.cover, bounds).distance < d { continue }
      nearest = d
      target = f.point
      targetIsPlayer = false
    }
    let angle = atan2(target.y - shot.y, target.x - shot.x)
    let step = min(speed * dt, targetIsPlayer ? playerDistance : nearest)
    shot.vx = cos(angle) * speed
    shot.vy = sin(angle) * speed
    shot.x += cos(angle) * step
    shot.y += sin(angle) * step
  }

  func frontShield(_ f: Foe, _ travel: Double) -> Bool {
    f.k == .aegis && f.shield > 0 && cos(travel - f.angle) < -0.45
  }

  func damageShield(_ f: Foe, _ damage: Double, _ travel: Double) {
    let s = AEGIS_SHIELD
    let relative = atan2(sin(travel + .pi - f.angle), cos(travel + .pi - f.angle))
    let impact = f.angle + clamp(relative, -s.halfArc, s.halfArc)
    let at = Point(x: f.x + cos(impact) * s.radius, y: f.y + sin(impact) * s.radius)
    let countBefore = Int((f.shield * Double(s.segments) / f.shieldMax).rounded(.up))
    f.shield = max(0, f.shield - damage)
    f.shieldFlash = s.flashTime
    let count = Int((f.shield * Double(s.segments) / f.shieldMax).rounded(.up))
    let order = Array([1, 0, 2].prefix(max(0, count)))
    let span = 2 * s.halfArc / Double(s.segments)
    func segmentAngle(_ segment: Int) -> Double { Double(segment - 1) * span }
    f.shieldCracks = f.shieldCracks.filter { order.contains($0.segment) }
    if count > 0 {
      let segment = order.dropFirst().reduce(order[0]) { a, b in
        abs(segmentAngle(a) - relative) <= abs(segmentAngle(b) - relative) ? a : b
      }
      let middle = segmentAngle(segment)
      f.shieldCracks.append(ShieldCrack(angle: clamp(relative, middle - span * 0.22, middle + span * 0.22), segment: segment, variation: fxRandom()))
    }
    for i in 0..<s.hitSparks {
      let a = impact + (fxRandom() - 0.5) * .pi
      let spark = effect("shield-line", at, i % 3 == 0 ? "#ffffff" : cyan, s.shakeTime)
      spark.vx = cos(a) * (80 + fxRandom() * 100)
      spark.vy = sin(a) * (80 + fxRandom() * 100)
      spark.label = "\(a)"
    }
    if count > 0 { return }
    f.stun = max(f.stun, s.breakStagger)
    shake = max(shake, s.shake)
    shieldShake = s.shakeTime
    weaponSound("hit")
    effect("ring", f, pink, s.fragmentLife)
    let before = Array([1, 0, 2].prefix(max(0, countBefore)))
    for j in 0..<s.fragments {
      let segment = before.isEmpty ? 1 : before[j % before.count]
      let a = f.angle + segmentAngle(segment) + (fxRandom() - 0.5) * span
      let piece = effect("shield-line", Point(x: f.x + cos(a) * s.radius, y: f.y + sin(a) * s.radius),
                         j % 3 == 0 ? pink : cyan, s.fragmentLife, "\(a + .pi / 2)")
      piece.vx = cos(a) * (100 + fxRandom() * 120)
      piece.vy = sin(a) * (100 + fxRandom() * 120)
    }
  }

  func advanceWave(_ s: Shot, _ dt: Double) {
    let elapsed = min(s.life, dt)
    let dx = s.vx / katana.waveSpeed, dy = s.vy / katana.waveSpeed
    let travel = atan2(dy, dx)
    let width = katana.waveHalfWidth * (s.overclocked == true ? katana.waveWidthScaleOverclock : 1)
    let wall = traceWall(s.x, s.y, dx, dy, elapsed * katana.waveSpeed, room.cover, bounds)
    var contacts: [(foe: Foe, distance: Double)] = []
    for f in foes {
      if f.hp <= 0 || f.spawn > 0 || s.hit.contains(f.id) { continue }
      let x = f.x - s.x, y = f.y - s.y
      let along = x * dx + y * dy, away = abs(x * dy - y * dx)
      let radius = foeRadius(f)
      if away > width + radius || along + radius < 0 || along - radius > wall.distance { continue }
      let at = clamp(along, 0, wall.distance)
      let lx = x - dx * at, ly = y - dy * at, length = hypot(lx, ly)
      if length != 0 && traceWall(s.x + dx * at, s.y + dy * at, lx / length, ly / length, length, room.cover, bounds).distance < length { continue }
      contacts.append((f, at))
    }
    contacts.sort { $0.distance < $1.distance }
    for contact in contacts {
      let f = contact.foe
      if f.hp <= 0 { continue }
      if frontShield(f, travel) {
        if s.melee?.has(f.id) != true { hit(f, s.dmg, false, travel, s.overclocked ?? false, vfx.colors[1], true) }
        s.life = 0
        return
      }
      s.hit.insert(f.id)
      if s.melee?.has(f.id) != true { hit(f, s.dmg, false, travel, s.overclocked ?? false, vfx.colors[1], true) }
    }
    s.x += dx * wall.distance
    s.y += dy * wall.distance
    hitNullwall(wall.side, s, width)
    s.life = wall.flipX || wall.flipY ? 0 : s.life - elapsed
  }

  func foeRadius(_ f: Foe) -> Double {
    for encounter in encounters {
      if let radius = encounter.radius?(f) { return radius }
    }
    return f.k == .boss ? 36 : 18
  }

  @discardableResult
  func hit(_ f: Foe, _ dmg: Double, _ bounce: Bool, _ travel: Double, _ overclocked: Bool = false,
           _ color: String = cyan, _ isKatana: Bool = false) -> Bool {
    if f.hp <= 0 || f.spawn > 0 { return false }
    var target = f
    var dmg = dmg
    for encounter in encounters {
      target = encounter.damageTarget?(self, f) ?? target
      dmg *= encounter.damageFactor?(self, f) ?? 1
    }
    if target.hp <= 0 || dmg <= 0 { return false }
    dmg *= implantDamageMultiplier(overclocked)
    if !bounce && frontShield(f, travel) {
      damageShield(f, dmg * (isKatana ? AEGIS_SHIELD.katanaMult : 1), travel)
      return false
    }
    target.hp -= dmg
    f.flash = 0.13
    for encounter in encounters { encounter.onHit?(self, f, isKatana) }
    effect("text", f, "#fff", 0.4, String(jsRound(dmg)))
    particles("spark", f, color, vfx.hitSparks, travel)
    weaponSound("hit")
    if target.hp <= 0 { kill(target, bounce, color) }
    else { move(f, cos(travel) * vfx.hitKnockback, sin(travel) * vfx.hitKnockback) }
    return true
  }

  func hitWithTrap(_ f: Foe, _ damage: Double, _ color: String) {
    f.hp -= damage
    f.flash = 0.13
    effect("text", f, "#fff", 0.4, jsNumber(damage))
    if f.hp <= 0 { kill(f, false, color) }
    else { sound.append("hit") }
  }

  func kill(_ f: Foe, _ bounce: Bool, _ color: String) {
    var reward: KillReward = .normal
    for encounter in encounters {
      if let r = encounter.onKill?(self, f) { reward = r }
    }
    if reward == KillReward.none { return }
    kills += 1
    save.stats.kills += 1
    particles("spark", f, enemies[f.k].color, bounce ? vfx.bounceKillSparks : vfx.killSparks)
    effect("ring", f, color, vfx.killRingLife)
    if bounce { effect("ring", f, enemies[f.k].color, vfx.killRingLife, jsNumber(vfx.bounceRingScale)) }
    weaponSound("kill")
    let killHeat = ((idle < 2.5 ? 10 : 5) + (bounce ? 9 : 0)) * runMods.heatGain
    idle = 0
    sinceKill = 0
    if reward == .heat {
      temp(killHeat, true)
      writeSave(save)
      return
    }
    let v = Int(((bounce ? 8 : 5) * (hot ? 2 : 1) *
      (mods.contains(IMPLANT.magnet) ? tuning.magnet.creditMultiplier : 1) * runMods.creditGain).rounded(.up))
    loot.append(Credit(x: f.x, y: f.y, v: v))
    if (f.k == .hunter || f.k == .aegis) && rnd() < CHEST_TUNING.eliteKeyChance &&
      !room.vaultKeys.contains(where: { $0.x == f.x && $0.y == f.y }) {
      room.vaultKeys.append(VaultKey(x: f.x, y: f.y))
    }
    let roll = rnd() / max(0.01, runMods.orbChance)
    if f.k == .boss || (!runMods.noOrbs && roll < 0.25) {
      let kind: OrbKind = f.k == .boss ? .vital : roll < 0.015 ? .dorado : roll < 0.045 ? .vital : .curacion
      room.orbs.append(Orb(x: f.x, y: f.y, kind: kind))
    }
    score = jsRound(Double(score) + (bounce ? 160 : 100) * scoreMultiplier)
    if bounce { stop = 0.05 }
    shake = max(shake, 3)
    if f.k == .boss { clearBoss(f) }
    if state == .play { temp(killHeat, true) }
    writeSave(save)
  }

  func clearBoss(_ f: Foe) {
    for enemy in foes { enemy.hp = 0 }
    clearHostileShots()
    if room.rewarded { return }
    room.rewarded = true
    score = jsRound(Double(score) + 1000 * scoreMultiplier)
    awardFragments(PROGRESSION.bossFragments)
    let next = level + 1
    if PROGRESSION.checkpointFloors.contains(next) && !save.checkpoints.contains(next) {
      save.checkpoints.append(next)
    }
    if level != PROGRESSION.finalFloor || endless {
      bounds = ARENA_BOUNDS
      heatFloor = 0
      msg("NÚCLEO DESTRUIDO · ASCENSOR ACTIVO")
      return
    }
    particles("pixel", f, pink, PROGRESSION.victoryFragments)
    effect("emp", f, pink, PROGRESSION.victoryBurstTime)
    shake = max(shake, PROGRESSION.victoryShake)
    sound.append("unlock")
    room.clear = true
    toastCosmetics(unlockVictoryCosmetics(save, weapon, runDeaths))
    state = .victory
    victoryTime = PROGRESSION.victoryBurstTime
  }

  func hurt(_ damage: Int = 1, _ ignoreArmor: Bool = false) {
    if state != .play || inv > 0 { return }
    let absorbed = ignoreArmor ? 0 : min(damage, armor)
    armor -= absorbed
    hp -= damage - absorbed
    inv = PROGRESSION.hitInvulnerability
    shake = 8
    damageFlash = 0.32
    sound.append("hurt")
    burst(p, pink)
    if hp <= 0 {
      if hasBackup {
        // Prompt 32: a Backup revive is not a death (it keeps the "win without dying" cosmetic).
        hasBackup = false
        revive()
      } else {
        runDeaths += 1
        save.stats.deaths += 1
        writeSave(save)
        state = .dead
      }
    }
  }
}

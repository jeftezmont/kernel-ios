import Foundation

// Port of src/game/sim.ts (the Game class). Split across Game.swift (state, floors, rooms,
// helpers), Game+Combat.swift (weapons, damage), Game+Loot.swift (items, shop, chests,
// interaction, next floor) and Game+Step.swift (step/tick/ai).

private func dist(_ a: some PointLike, _ b: some PointLike) -> Double { hypot(a.x - b.x, a.y - b.y) }
let STABLE_BREACH = "NULLWALL · ALERTA: UMBRAL DE BRECHAS"
let DOOR_HALF_WIDTH: Double = 68
let ORB_PICKUP_RADIUS: Double = 24
let CREDIT_PICKUP_RADIUS: Double = 20
let KEY_PICKUP_RADIUS: Double = 25
let EXIT = Point(x: W / 2, y: H / 2)

private let tuning = IMPLANT_TUNING
private let vfx = VFX_TUNING

final class Game {
  var rooms: [Room]
  var room: Room
  var level: Int
  var score = 0
  var credits = 0
  var armor = 0
  // Prompt 24 · Power-up slot (key 3 / tap). One consumable at a time; every run starts with one.
  var powerup: PowerUpId? = randomPowerup()
  var powerupsUsed = 0
  var overdrive: Double = 0
  var drone: Double = 0
  var droneCD: Double = 0
  var pendingWeapon: Int?
  var hp: Int = PROGRESSION.playerHp
  var maxHp: Int = PROGRESSION.playerHp
  var emp = 2
  var heat: Double = 0
  var vent: Double = 0
  var inventory: [Int] = [0]
  var stash: [String] = []
  var stashCapacity = 2
  var weapon = 0
  var weaponUpgrades: [Int: WeaponUpgrade] = [:]
  var mods = Set<Int>()
  var p = MutablePoint(x: W / 2, y: H / 2)
  var aim: Double = 0
  var time: Double = 0
  var runTime: Double = 0
  var inv: Double = 0
  var blinkCD: Double = 0
  var fireCD: Double = 0
  var slow: Double = 0
  var ghost: Double = 0
  var breach: Double = 0
  var breaches = 0
  var stop: Double = 0
  var shake: Double = 0
  var shieldShake: Double = 0
  var kick = Point(x: 0, y: 0)
  var tactile = false
  var discRecycle = false
  /// True while any aim assist / auto-fire is on: rooms spawn more mobs to keep the challenge.
  var assisted = false
  var railAiming = false
  var railCharge: Double = 0
  var railCharging = false
  var chargedRailElapsed: Double?
  var weaponHitstop: Double = 0
  var fxSeed: UInt32 = 0x4b45524e
  var damageFlash: Double = 0
  var idle: Double = 0
  var sinceKill: Double = 0
  var id = 0
  var state: GameState = .play
  var foes: [Foe] = []
  var shots: [Shot] = []
  /// Bumped whenever `shots` is replaced by a new array (TS `this.shots = …`), see tick().
  var shotsGeneration = 0
  var fx: [Fx] = []
  var loot: [Credit] = []
  var sound: [String] = []
  var stock: [String] = []
  var sold = Set<Int>()
  var freeReroll = false
  var hasBackup = false
  var keys = 0
  var kills = 0
  var runFragments = 0
  var runDeaths = 0
  var endless = false
  // Prompt 36 · One random event per floor + stacking endless modifiers, combined into runMods.
  var floorEvent: FloorEvent?
  var endlessState = newEndlessState()
  var endlessOffer: [EndlessModifier] = []
  var runMods = eventMods(nil)
  var baseScoreMultiplier: Double = 1
  var roomCrowd = RoomMap<Double>()
  var crowdHp: Double = 1
  var victoryTime: Double = 0
  var encounters: [Encounter] = []
  var roomTrap: RoomTrap?
  var bounds = ARENA_BOUNDS
  var heatFloor: Double = 0
  var cooling = false
  var cosmeticToast = ""
  var cosmeticToastTime: Double = 0
  var usedFragmentRevive = false
  var scoreMultiplier: Double = 1
  var roomEntrance = Point(x: W / 2, y: H / 2)
  var roomSpawns = RoomMap<[SpawnPoint]>()
  var terminalLogs = RoomMap<LoreLog>()
  var roomTraps = RoomMap<RoomTrap>()
  var notice = ""
  var noticeTime: Double = 0
  var introductoryRoom = -1
  var save: Save
  var difficulty: Difficulty

  init(save: Save = readSave(), floorNumber: Int = 1, weapon: Int = 0, difficulty: Difficulty = .medio) {
    self.save = save
    self.difficulty = difficulty
    level = save.checkpoints.contains(floorNumber) ? floorNumber : 1
    floorEvent = rollFloorEvent(level)
    runMods = combineMods(eventMods(floorEvent), endlessMods(endlessState))
    rooms = floor(rnd, level, runMods.extraVault)
    room = rooms[0]
    self.weapon = save.unlocks.weapons.contains(weapon) ? weapon : 0
    inventory = [self.weapon]
    baseScoreMultiplier = (level == 1 ? 1 : PROGRESSION.checkpointScore) * DIFFICULTY[difficulty].score
    scoreMultiplier = baseScoreMultiplier
    refreshRunMods()
    credits = level == 1 ? (save.unlocks.credits ? PROGRESSION.startingCredits : 0)
      : (level - 1) * PROGRESSION.checkpointCredits
    if save.unlocks.heart {
      maxHp += PROGRESSION.extraHeart
      hp = maxHp
    }
    beginFloor()
    save.stats.runs += 1
    save.stats.bestFloor = max(save.stats.bestFloor, level)
    writeSave(save)
  }

  // ─── Stash ───
  func storeItem(_ name: String) {
    if stash.count >= stashCapacity { return }
    let w = weapons.firstIndex(of: name) ?? -1, m = implants.firstIndex(of: name) ?? -1
    if inventory.contains(w) && inventory.count > 1 {
      inventory.remove(at: inventory.firstIndex(of: w)!)
      if weapon == w { weapon = inventory[0] }
    } else if mods.remove(m) != nil {
      if m == IMPLANT.shield {
        maxHp = max(tuning.nullwall.minMaxHp, maxHp - tuning.shield.extraHearts)
        hp = min(maxHp, hp)
      }
    } else { return }
    stash.append(name)
  }

  func retrieveItem(_ index: Int) {
    guard index >= 0 && index < stash.count else { return }
    let name = stash[index]
    let w = weapons.firstIndex(of: name) ?? -1, m = implants.firstIndex(of: name) ?? -1
    if w >= 0 {
      if inventory.count == 3 {
        stash[index] = weapons[weapon]
        if let i = inventory.firstIndex(of: weapon) { inventory[i] = w }
      } else {
        inventory.append(w)
        stash.remove(at: index)
      }
      weapon = w
    } else if m >= 0 {
      mods.insert(m)
      if m == IMPLANT.shield { maxHp += tuning.shield.extraHearts }
      stash.remove(at: index)
    }
  }

  // ─── Run modifiers / endless ───
  func refreshRunMods() {
    runMods = combineMods(eventMods(floorEvent), endlessMods(endlessState))
    scoreMultiplier = baseScoreMultiplier * endlessScoreMultiplier(endlessState)
    setShopPriceScale(runMods.shopPrice)
  }

  func beginFloor() {
    let m = runMods
    if m.noClinic {
      for r in rooms where r.type == .clinic {
        r.type = .chest
        r.cover = []
        r.chests = [createChest(.common)]
      }
    }
    emp = max(0, Int(Double(ENDLESS_TUNING.baseEmp) + Double(m.empDelta)))
    freeReroll = save.unlocks.reroll || m.freeReroll
    if m.startPowerup { grantPowerup() }
    if let event = floorEvent { msg(describeEvent(event).title) }
  }

  var needsEndlessPick: Bool { state == .victory || (endless && state == .clear) }

  @discardableResult
  func prepareEndlessOffer() -> [EndlessModifier] {
    if endlessOffer.isEmpty { endlessOffer = offerModifiers(endlessState, rnd, OfferContext(maxHp: maxHp)) }
    return endlessOffer
  }

  @discardableResult
  func chooseEndless(_ id: String) -> Bool {
    guard let m = modifierById(id), endlessOffer.contains(where: { $0.id == id }) else { return false }
    endlessState = applyPick(endlessState, id)
    let d = Int(Double(m.mods.maxHpDelta)) // one-shot: never re-applied from runMods each floor
    if d != 0 {
      maxHp = max(Int(Double(ENDLESS_TUNING.minMaxHp)), maxHp + d)
      hp = min(hp, maxHp)
    }
    endlessOffer = []
    refreshRunMods()
    return true
  }

  // ─── Getters ───
  var sector: Sector { sectorAt(level) }
  var bossId: BossId { bossAt(level) }
  /// Prompt 36: short label of the current room objective for the HUD/map ("" when none).
  var objective: String { roomObjective(self) }
  var canRevive: Bool {
    state == .dead && !usedFragmentRevive && save.fragments >= PROGRESSION.reviveCost
  }

  @discardableResult
  func awardFragments(_ count: Int) -> Int {
    let n = jsRound(Double(count) * runMods.fragmentGain)
    save.fragments += n
    runFragments += n
    return n
  }

  func toastCosmetics(_ items: Cosmetic?...) { toastCosmetics(items) }
  func toastCosmetics(_ items: [Cosmetic?]) {
    let names = items.compactMap { $0?.name }
    if names.isEmpty { return }
    cosmeticToast = COSMETIC_TOAST + " · " + names.joined(separator: " / ")
    cosmeticToastTime = PROGRESSION.cosmeticToastTime
  }

  func revive() {
    hp = min(maxHp, PROGRESSION.reviveHearts)
    armor = 0
    heat = SHOP_TUNING.backupHeat
    vent = 0; breach = 0; stop = 0; damageFlash = 0
    inv = PROGRESSION.reviveInvulnerability
    clearHostileShots()
    state = .play
    sound.append("pickup")
    msg("SEÑAL RESTAURADA")
  }

  @discardableResult
  func reviveWithFragments() -> Bool {
    if !canRevive { return false }
    usedFragmentRevive = true
    save.fragments -= PROGRESSION.reviveCost
    writeSave(save)
    enter(room, roomEntrance.x, roomEntrance.y, true)
    revive()
    return true
  }

  var nearRipperdoc: Bool { Kernel.nearRipperdoc(roomType: room.type, p: p.point) }

  var nearbyChest: Chest? {
    guard room.clear else { return nil }
    return room.chests.first { !$0.opened && dist(p, $0) < CHEST_TUNING.interactRadius }
  }

  var nearNullwallTerminal: Bool {
    let terminal = NULLWALL_ROOM.terminal
    return room.secret != nil && dist(p, Point(x: terminal.x, y: terminal.y)) < terminal.interactRadius
  }

  var nearbyInteraction: WorldInteraction? {
    if state != .play { return nil }
    var nearest: WorldInteraction?
    var closest = Double.infinity
    func consider(_ target: WorldInteraction, _ point: Point? = nil) {
      let d = dist(p, point ?? Point(x: target.x, y: target.y))
      if d >= closest { return }
      nearest = target
      closest = d
    }
    if room.clear {
      for chest in room.chests {
        if chest.opened || dist(p, chest) >= CHEST_TUNING.interactRadius { continue }
        let price = chest.tier == .vault && chest.free != true && keys == 0 ? CHEST_TUNING.vaultPrice : 0
        consider(WorldInteraction(
          kind: .chest, x: chest.x, y: chest.y, offset: room.type == .combat ? 34 : 48,
          label: price != 0 ? "ABRIR · \(price) CR" : "ABRIR", available: credits >= price, chest: chest))
      }
      if room.type == .boss && dist(p, EXIT) < CHEST_TUNING.interactRadius {
        consider(WorldInteraction(kind: .exit, x: EXIT.x, y: EXIT.y, offset: 50, label: "SALIR"))
      }
    }
    if nearRipperdoc {
      consider(WorldInteraction(kind: .shop, x: W / 2, y: SHOP_TUNING.npcY, offset: 38, label: "HABLAR"), RIPPERDOC_INTERCOM)
    }
    if nearNullwallTerminal {
      let t = NULLWALL_ROOM.terminal
      consider(WorldInteraction(kind: .terminal, x: t.x, y: t.y, offset: NULLWALL_ROOM.visual.terminalHeight / 2 + 7, label: "USAR"))
    }
    if let wall = hiddenNullwallWall {
      let point = nullwallWallPoint(wall.side)
      let alongWall = wall.side % 2 != 0 ? abs(p.y - point.y) : abs(p.x - point.x)
      let depth = wall.side % 2 != 0 ? abs(p.x - point.x) : abs(p.y - point.y)
      if alongWall <= NULLWALL_ROOM.markHalfWidth && depth < DOOR_HALF_WIDTH {
        let available = canOpenNullwallWall
        consider(WorldInteraction(
          kind: .wall, x: point.x, y: point.y, offset: 10,
          label: available ? "USAR" : "USAR · \(jsNumber(NULLWALL_ROOM.minHeat)) °C", available: available, side: wall.side))
      }
    }
    // Orbs, credits, vault keys and fragments are picked up by walking over them (no F prompt).
    return nearest
  }

  func weaponUpgrade(_ weapon: Int? = nil) -> WeaponUpgrade {
    weaponUpgrades[weapon ?? self.weapon] ?? WeaponUpgrade(level: 1, mod: nil)
  }

  func weaponModOptions(_ weapon: Int? = nil) -> [WeaponMod] {
    let w = weapon ?? self.weapon
    let mods = WEAPON_MOD_OPTIONS[w]
    let options: [WeaponModId] = w == 0 && save.unlocks.prisma ? mods + [.prisma] : mods
    return options.map { id in
      let info = WEAPON_MODS[id]
      return WeaponMod(id: id, name: info.name, icon: info.icon, stats: info.stats)
    }
  }

  @discardableResult
  func buyWeaponUpgrade(_ mod: WeaponModId? = nil) -> Bool {
    let level = weaponUpgrade().level
    if level == 3 { return false }
    let next = level == 1 ? 2 : 3
    let price = shopUpgradePrice(next, self.level)
    if credits < price { return false }
    if level == 1 && mod != nil { return false }
    if level == 2 && !weaponModOptions().contains(where: { $0.id == mod }) { return false }
    credits -= price
    weaponUpgrades[weapon] = WeaponUpgrade(level: next, mod: mod)
    return true
  }

  var hot: Bool {
    (heat >= tuning.heat.overclockAt || overdrive > 0) && vent <= 0
  }

  // ─── Power-ups ───
  func grantPowerup(_ id: PowerUpId = randomPowerup()) {
    if powerup != nil {
      credits += POWERUP_TUNING.duplicateCredits
      msg("RANURA 3 LLENA · +\(POWERUP_TUNING.duplicateCredits) CR")
      return
    }
    powerup = id
    msg("POWER-UP · " + POWERUPS[id].name.uppercased())
  }

  @discardableResult
  func usePowerup() -> Bool {
    guard let id = powerup, state == .play else { return false }
    let useless = (id == .escudo && armor >= POWERUP_TUNING.shieldCap) ||
      (id == .sobrecarga && vent > 0) || (id == .purga && (breaching || heat < 15))
    if useless { msg(POWERUPS[id].short.uppercased() + " · AHORA NO HACE FALTA"); return true }
    powerup = nil
    powerupsUsed += 1
    if id == .purga {
      heat = max(heatFloor, heat - POWERUP_TUNING.purge)
      if vent > 0 && heat < tuning.heat.ventFloor { vent = 0 }
    } else if id == .sobrecarga { overdrive = POWERUP_TUNING.overdrive }
    else if id == .escudo { armor = min(POWERUP_TUNING.shieldCap, armor + 1) }
    else {
      drone = POWERUP_TUNING.drone
      droneCD = 0
    }
    burst(p, POWERUPS[id].color)
    sound.append("pickup")
    msg(POWERUPS[id].name.uppercased())
    return true
  }

  func dronePoint() -> Point {
    let a = time * 3
    return Point(x: p.x + cos(a) * POWERUP_TUNING.droneOrbit, y: p.y + sin(a) * POWERUP_TUNING.droneOrbit)
  }

  func droneStep(_ dt: Double) {
    drone = max(0, drone - dt)
    droneCD -= dt
    if droneCD > 0 { return }
    var best: Foe?, bestD = POWERUP_TUNING.droneRange
    for f in foes {
      if f.hp <= 0 || f.spawn > 0 { continue }
      let d = dist(f, p)
      if d < bestD { best = f; bestD = d }
    }
    guard let best else { return }
    droneCD = POWERUP_TUNING.droneRate
    let o = dronePoint()
    projectile(o, atan2(best.y - o.y, best.x - o.x), POWERUP_TUNING.droneSpeed, "drone", Double(8 + 2 * level), 1.2)
  }

  var blinkCooldown: Double {
    mods.contains(IMPLANT.hydraulics) ? tuning.hydraulics.blinkCooldown : PLAYER_TUNING.baseBlinkCooldown
  }
  var breaching: Bool { breach > 0 }
  var redlining: Bool {
    mods.contains(IMPLANT.redline) && heat >= tuning.redline.minHeat && vent <= 0
  }
  func implantDamageMultiplier(_ overclocked: Bool) -> Double {
    if !redlining && !breaching { return 1 }
    // Existing shots retain their Overclock snapshot. The new buffs only
    // apply when the hit lands while the effect is active.
    return (overclocked ? 1 : tuning.heat.overclockDamage) *
      (redlining ? tuning.redline.damageMultiplier : 1) *
      (breaching ? tuning.nullwall.damageMultiplier : 1)
  }
  var visibleRooms: [Room] { rooms.filter { $0.secret?.visible != false } }
  var hiddenNullwallWall: NullwallWall? {
    guard let wall = room.nullwallWall, wall.room.secret?.visible != true else { return nil }
    return wall
  }

  /// Neighbouring rooms in door order (top, right, bottom, left); nil where there is no door.
  func neighbors() -> [Room?] {
    dirs.map { d in
      rooms.first { $0.x == room.x + d.0 && $0.y == room.y + d.1 && $0.secret?.visible != false }
    }
  }

  func msg(_ s: String) {
    if notice == STABLE_BREACH && noticeTime > 0 { return }
    notice = s
    noticeTime = 2.2
  }

  func availableImplant(_ index: Int) -> Bool {
    // Prompt 32: NULLWALL is a chest/vault legendary; it no longer needs a Terminal unlock.
    (index == IMPLANT.nullwall || save.unlocks.implants.contains(index)) &&
      !mods.contains(index) && !stash.contains(implants[index])
  }

  // ─── Effects ───
  @discardableResult
  func effect(_ type: String, _ p: some PointLike, _ color: String, _ life: Double = 0.45, _ label: String = "") -> Fx {
    let f = Fx(x: p.x, y: p.y, type: type, color: color, t: life, life: life, label: label)
    fx.append(f)
    if fx.count > vfx.particleCap {
      // Drop the oldest particle first; keep live effects such as the vent cooldown marker.
      if let oldest = fx.firstIndex(where: { $0.type == "spark" || $0.type == "ember" || $0.type == "pixel" }) {
        fx.remove(at: oldest)
      } else { fx.removeFirst() }
    }
    return f
  }

  func burst(_ p: some PointLike, _ color: String) {
    particles("spark", p, color, 11)
    effect("ring", p, color)
  }

  func fxRandom() -> Double {
    // Keep cosmetic variation out of the RNG that rolls loot and rooms.
    fxSeed = fxSeed &* 1664525 &+ 1013904223
    return Double(fxSeed) / 4294967296.0
  }

  func particles(_ type: String, _ p: some PointLike, _ color: String, _ baseCount: Int, _ direction: Double? = nil) {
    let count = jsRound(Double(baseCount) * (hot ? vfx.particleOverclock : 1) * (tactile ? vfx.mobileCountScale : 1))
    let origin = p.point
    for i in 0..<max(0, count) {
      let a = direction.map { $0 + (fxRandom() * 2 - 1) * vfx.sparkFan } ?? Double(i) * TAU / Double(count)
      let speed = vfx.particleSpeed + fxRandom() * vfx.particleSpeedSpread
      let f = effect(type, origin, color, vfx.particleLife + fxRandom() * vfx.particleLifeSpread)
      f.vx = cos(a) * speed
      f.vy = sin(a) * speed
    }
  }

  func weaponSound(_ key: String) {
    sound.append(hot ? "\(key):hot" : key)
  }

  // ─── Rooms ───
  func enter(_ r: Room, _ x: Double, _ y: Double, _ retry: Bool = false) {
    room = r
    r.seen = true
    roomTrap = roomTraps.get(r)
    if let layout = r.trap, roomTrap == nil || retry {
      let trap = createRoomTrap(layout)
      roomTrap = trap
      roomTraps.set(r, trap)
    }
    roomEntrance = Point(x: x, y: y)
    introductoryRoom = level == 1 && r.type == .combat
      ? (rooms.filter { $0.type == .combat }.firstIndex { $0 === r } ?? -1)
      : -1
    p = MutablePoint(x: x, y: y)
    shots = []
    shotsGeneration += 1
    foes = []
    // Audit: credits left on the floor are banked when you leave the room instead of being lost.
    for credit in loot where credit.v != 0 { credits += credit.v }
    loot = []
    fx = []
    bounds = ARENA_BOUNDS
    cooling = false
    heatFloor = 0
    let boss: BossId? = r.type == .boss && !r.clear ? bossId : nil
    encounters = [createSector2(boss), createSector3(boss), createSector4(boss)]
    if boss == .proxy { encounters.append(createProxy()) }
    crowdHp = roomCrowd.get(r) ?? 1
    let roomMode = !r.clear ? createRoomMode(self, r) : nil
    if let roomMode { encounters.append(roomMode) }
    if r.type == .clinic { r.cover = [RIPPERDOC_COUNTER] }
    railCharge = 0
    railCharging = false
    cancelChargedShot()
    // Rest room before the boss: one heart back, once per floor, and the core cools down.
    if r.type == .rest && !r.rewarded {
      r.rewarded = true
      let healed = hp < maxHp
      if healed { hp += 1 }
      temp(-tuning.heat.overheatAt)
      msg(healed ? "RESPIRO · +1 VIDA · NÚCLEO FRÍO" : "RESPIRO · NÚCLEO FRÍO")
      sound.append("pickup")
    }
    inv = max(inv, 0.65)
    // Audit: a NULLWALL breach un-clears the room for its Hunters; reviving there must not respawn
    // a boss or group that was already beaten.
    if !r.clear && retry && (r.rewarded || (r.type != .combat && r.type != .boss)) { r.clear = true }
    if !r.clear {
      if retry {
        // An unclaimed objective reward (still on the floor) is owed again; a claimed one is not.
        if r.vaultKeys.contains(where: { $0.sure == true }) || r.orbs.contains(where: { $0.sure == true }) { r.modePaid = false }
        r.orbs = []
        r.vaultKeys = []
      }
      if r.type == .boss { spawn(.boss, W / 2, H / 2) }
      else {
        var spawns = roomSpawns.get(r)
        if spawns == nil {
          let baseGroup = combatGroup(), assist = assisted ? ASSIST_MOBS : 1
          let group = scaleGroup(baseGroup, difficulty, assist * runMods.mobCount)
          // Audit: when the room is already at the mob cap, extra mobs from events/modifiers
          // become extra enemy HP instead of silently doing nothing.
          let plain = scaleGroup(baseGroup, difficulty, assist).count
          let wanted = Double(jsRound(Double(plain) * runMods.mobCount))
          roomCrowd.set(r, wanted > Double(group.count) ? wanted / Double(group.count) : 1)
          crowdHp = roomCrowd.get(r)!
          let away = atan2(H / 2 - y, W / 2 - x)
          let list = group.enumerated().map { i, k -> SpawnPoint in
            let a = away + Double(i) * TAU / Double(group.count)
            // Big groups alternate between two rings so they don't stack on one ellipse.
            let ringScale: Double = group.count > 8 && i % 2 != 0 ? 1.5 : 1
            return SpawnPoint(x: W / 2 + cos(a) * rs(230) * ringScale, y: H / 2 + sin(a) * rs(130) * ringScale, k: k)
          }
          roomSpawns.set(r, list)
          spawns = list
        }
        // Prompt 36: an objective mode takes over the scaled group and spawns the rest itself.
        let chosen = roomMode.map { $0.takeGroup(self, spawns!) } ?? spawns!
        for f in chosen { spawn(f.k, f.x, f.y) }
      }
    }
    for encounter in encounters { encounter.start?(self) }
    if r.type == .clinic && stock.isEmpty { rollStock() }
  }

  func combatGroup() -> [Kind] {
    if introductoryRoom >= 0 && introductoryRoom < firstFloorEncounters.count {
      return firstFloorEncounters[introductoryRoom]
    }
    let kinds: [Kind] = [.sentry, .node, .hunter, .aegis]
    let count = min(9, 4 + level)
    let offset = Int(rnd() * Double(kinds.count))
    var group = (0..<count).map { kinds[($0 + offset) % kinds.count] }
    let current = cycleFloor(level)
    var added: [Kind] = []
    for sector in SECTORS {
      guard let enemy = sector.newEnemy, current >= sector.floors[0] else { continue }
      if enemy == .leech {
        let one = LEECH_TUNING.encounterCount[0], two = LEECH_TUNING.encounterCount[1]
        added += Array(repeating: enemy, count: rnd() < 0.5 ? one : two)
      } else { added.append(enemy) }
    }
    // Audit: sector enemies go first so trimming the group on Fácil keeps them.
    let removeFrom = max(0, group.count - added.count)
    group.removeSubrange(removeFrom..<group.count)
    group.insert(contentsOf: added, at: 0)
    return group
  }

  func rollStock() {
    var pool: [String] = implants.enumerated().filter { i, _ in i != IMPLANT.nullwall && availableImplant(i) }.map { $0.1 }
    pool += weapons.enumerated().filter { i, name in
      save.unlocks.weapons.contains(i) && !inventory.contains(i) && !stash.contains(name)
    }.map { $0.1 }
    pool.append(shopNames.repair)
    pool.append(shopNames.emp)
    while pool.count < SHOP_TUNING.stockSize { pool.append(shopNames.emp) }
    stock = (0..<SHOP_TUNING.stockSize).map { _ in pool.remove(at: Int(rnd() * Double(pool.count))) }
    sold.removeAll()
  }

  @discardableResult
  func rerollShop() -> Bool {
    let price = shopRerollPrice(freeReroll: freeReroll, level: level)
    if !nearRipperdoc || credits < price { return false }
    credits -= price
    freeReroll = false
    rollStock()
    return true
  }

  /// The ShopState snapshot the Ripperdoc UI builds its offers from (TS main.ts passes the game).
  var shopState: ShopState {
    ShopState(level: level, credits: credits, hp: hp, maxHp: maxHp, heat: heat, weapon: weapon,
              mk: weaponUpgrade().level, mods: mods, inventory: inventory, stock: stock, sold: sold,
              hasBackup: hasBackup, freeReroll: freeReroll, stashCapacity: stashCapacity, emp: emp)
  }

  @discardableResult
  func spawn(_ k: Kind, _ x0: Double, _ y0: Double) -> Foe {
    var x = x0, y = y0
    // Audit: repeat the nudge, since moving out of one cover box can land inside another.
    var pass = 0, moved = true
    while moved && pass < 6 {
      moved = false
      for b in room.cover where x > b.x - 20 && x < b.x + b.w + 20 && y > b.y - 20 && y < b.y + b.h + 20 {
        y = b.y - 24
        moved = true
      }
      pass += 1
    }
    _ = x
    y = max(ARENA_BOUNDS.top + 30, y)
    let early = introductoryRoom >= 0 && introductoryRoom < 2
    let base = k == .boss
      ? (level == 1 ? ENEMY_TUNING.firstBossHp : BOSS_TUNING[bossId].hp)
      : enemies[k].hp
    let max = jsRoundD((early && k == .sentry ? ENEMY_TUNING.earlySentryHp : floorHp(base, level)) *
      DIFFICULTY[difficulty].hp * (k == .boss ? runMods.bossHp : runMods.enemyHp * crowdHp))
    let shield = k == .aegis ? floorHp(AEGIS_SHIELD.shieldHp, level) : 0
    let foe = Foe(x: x, y: y, id: id, k: k, hp: max, max: max,
                  t: early ? 2.4 + Double(foes.count) * 0.65 : 1.3, spawn: 0.8, shield: shield, shieldMax: shield)
    id += 1
    foes.append(foe)
    return foe
  }

  func solid(_ x: Double, _ y: Double, _ r: Double) -> Bool {
    room.cover.contains { b in x > b.x - r && x < b.x + b.w + r && y > b.y - r && y < b.y + b.h + r }
  }

  func move(_ p: some PointObject, _ dx: Double, _ dy: Double, _ r: Double = 11) {
    if !solid(p.x + dx, p.y, r) { p.x = clamp(p.x + dx, bounds.left + 18, bounds.right - 18) }
    if !solid(p.x, p.y + dy, r) { p.y = clamp(p.y + dy, bounds.top + 18, bounds.bottom - 18) }
  }

  func temp(_ n: Double, _ kill: Bool = false) {
    // A breach replaces the thermal cycle until it closes.
    if breaching { return }
    if vent > 0 {
      if n < 0 {
        heat = max(heatFloor, heat + n)
        if heat < tuning.heat.ventFloor { vent = 0 }
      }
      return
    }
    let siphon = kill && mods.contains(IMPLANT.siphon) && heat >= tuning.siphon.minHeat
    heat = clamp(heat + n - (siphon ? tuning.siphon.coolingPerKill : 0), heatFloor, tuning.heat.overheatAt)
    if heat == tuning.heat.overheatAt {
      if heatFloor >= tuning.heat.overclockAt { return }
      if redlining { hurt(tuning.redline.overheatDamage) }
      if mods.contains(IMPLANT.nullwall) {
        openBreach()
        return
      }
      vent = mods.contains(IMPLANT.coolant) ? tuning.coolant.ventDuration : tuning.heat.ventDuration
      msg("SOBRECALENTAMIENTO")
      sound.append("alarm")
    }
  }

  func countNullwallBreach(_ message: String) {
    breaches += 1
    toastCosmetics(unlockBreachCosmetic(save, breaches))
    writeSave(save)
    msg(breaches == tuning.nullwall.stableBreach ? STABLE_BREACH : message)
  }

  var canOpenNullwallWall: Bool {
    heat >= NULLWALL_ROOM.minHeat || mods.contains(IMPLANT.nullwall)
  }

  func hitNullwall(_ side: WallSide?, _ impact: some PointLike, _ spread: Double = 0) {
    guard let side, let wall = hiddenNullwallWall, wall.side == side else { return }
    let mark = nullwallWallPoint(side)
    let offset = side % 2 != 0 ? abs(impact.y - mark.y) : abs(impact.x - mark.x)
    if offset > NULLWALL_ROOM.markHalfWidth + spread { return }
    if !canOpenNullwallWall { return }
    wall.room.secret?.visible = true
    countNullwallBreach("NULLWALL · ACCESO ABIERTO")
    burst(mark, pink)
    sound.append("unlock")
  }

  func openBreach() {
    let n = tuning.nullwall
    breach = n.duration
    countNullwallBreach("NULLWALL · BRECHA ABIERTA")
    maxHp = max(n.minMaxHp, maxHp - n.maxHeartCost)
    hp = min(hp, maxHp)
    clearHostileShots()
    if room.type != .clinic {
      room.clear = false
      for i in 0..<n.hunters {
        let x = p.x < W / 2 ? W - 110 : 110
        let y = H * Double(i + 1) / Double(n.hunters + 1)
        spawn(.hunter, x, y)
      }
    }
    effect("emp", p, pink, 0.7)
    sound.append("alarm")
  }

  func clearHostileShots() {
    // Invalidate hostile shots already being traversed by the current tick too.
    for s in shots where s.foe { s.life = 0 }
    shots = shots.filter { !$0.foe }
    shotsGeneration += 1
  }
}

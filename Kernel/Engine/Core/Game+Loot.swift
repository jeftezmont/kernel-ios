import Foundation

// sim.ts: items, Ripperdoc purchases, chests, terminal, pickups, interaction and floor changes.

private func dist(_ a: some PointLike, _ b: some PointLike) -> Double { hypot(a.x - b.x, a.y - b.y) }
private let tuning = IMPLANT_TUNING

extension Game {
  @discardableResult
  func grant(_ item: String, _ replace: Int? = nil) -> Bool {
    let wi = weapons.firstIndex(of: item) ?? -1, mi = implants.firstIndex(of: item) ?? -1
    if wi >= 0 && !inventory.contains(wi) {
      if inventory.count >= 3 {
        guard let replace, let slot = inventory.firstIndex(of: replace) else {
          pendingWeapon = wi
          return false
        }
        if stash.count < stashCapacity { stash.append(weapons[replace]) }
        inventory[slot] = wi
      } else { inventory.append(wi) }
      pendingWeapon = nil
      weapon = wi
    } else if mi >= 0 && !mods.contains(mi) {
      mods.insert(mi)
      if mi == IMPLANT.shield {
        maxHp += tuning.shield.extraHearts
        hp += tuning.shield.extraHearts
      }
    } else if item == shopNames.emp { emp += SHOP_TUNING.empCharges }
    else { hp = min(maxHp, hp + SHOP_TUNING.repairHearts) }
    msg(item.uppercased())
    sound.append("pickup")
    return true
  }

  func rollChestImplant() -> String? {
    let normal = implants.enumerated().filter { i, _ in i != IMPLANT.nullwall && availableImplant(i) }.map { $0.1 }
    let index = Int(rnd() * Double(normal.count))
    return index < normal.count ? normal[index] : nil
  }

  @discardableResult
  func buyStock(_ index: Int, _ replace: Int? = nil) -> Bool {
    guard nearRipperdoc, index >= 0, index < stock.count, !sold.contains(index) else { return false }
    let item = stock[index]
    let price = shopStockPrice(item, level)
    if credits < price { return false }
    // Audit: don't charge for an implant you already have installed.
    if let implantIndex = implants.firstIndex(of: item), mods.contains(implantIndex) {
      msg("YA TIENES " + item.uppercased())
      return false
    }
    if !grant(item, replace) { return false }
    credits -= price
    sold.insert(index)
    return true
  }

  @discardableResult
  func buyStash() -> Bool {
    if !nearRipperdoc || credits < shopStashPrice() { return false }
    credits -= shopStashPrice()
    stashCapacity += SHOP_TUNING.stashSlots
    return true
  }

  @discardableResult
  func buyBackup() -> Bool {
    let price = shopBackupPrice(level)
    if !nearRipperdoc || hasBackup || credits < price { return false }
    credits -= price
    hasBackup = true
    return true
  }

  func chestFragments() {
    let lo = CHEST_TUNING.commonFragments[0], hi = CHEST_TUNING.commonFragments[1]
    let amount = lo + Int(rnd() * Double(hi - lo + 1))
    msg("+\(awardFragments(amount)) FRAGMENTOS")
  }

  func openChest(_ chest: Chest) {
    let nullwallChance = availableImplant(IMPLANT.nullwall) && level >= 2 ? tuning.nullwall.implantRollChance : 0
    if chest.tier == .vault {
      if chest.free != true {
        if keys > 0 { keys -= 1 }
        else if credits >= CHEST_TUNING.vaultPrice { credits -= CHEST_TUNING.vaultPrice }
        else { return msg("BÓVEDA CERRADA · NECESITAS UNA LLAVE O \(CHEST_TUNING.vaultPrice) CR") }
      }
      // Wiki · Cofres: the vault always brings a legendary (NULLWALL or Mod Prisma, whichever is
      // still available) and, on top of that, a 25 % chance of a cosmetic.
      var legendaries: [() -> Void] = []
      if availableImplant(IMPLANT.nullwall) { legendaries.append { self.grant(implants[IMPLANT.nullwall]) } }
      if !save.unlocks.prisma {
        legendaries.append {
          self.save.unlocks.prisma = true
          self.msg("MOD PRISMA · DESBLOQUEADO")
        }
      }
      if !legendaries.isEmpty { legendaries[Int(rnd() * Double(legendaries.count))]() }
      else { chestFragments() }
      let cosmetic = rnd() < CHEST_TUNING.vaultCosmeticChance ? dropCosmetic(save, .vault) : nil
      if let cosmetic { toastCosmetics(cosmetic) }
    } else if nullwallChance > 0 && rnd() < nullwallChance {
      grant(implants[IMPLANT.nullwall])
    } else if chest.tier == .rare {
      if rnd() < POWERUP_TUNING.rareChestChance { grantPowerup() }
      if let implant = rollChestImplant() { grant(implant) }
      else { chestFragments() }
    } else if powerup == nil && rnd() < POWERUP_TUNING.commonChestChance {
      grantPowerup()
    } else {
      let roll = Int(rnd() * 3)
      if roll == 0 {
        credits += CHEST_TUNING.commonCredits
        msg("+\(CHEST_TUNING.commonCredits) CR")
      } else if roll == 1 {
        room.orbs.append(Orb(x: chest.x, y: chest.y, kind: .curacion))
        msg("ORBE DE CURACIÓN")
      } else { chestFragments() }
    }
    if chest.tier == .rare && rnd() < CHEST_TUNING.rareCosmeticChance {
      toastCosmetics(dropCosmetic(save, .rare))
    }
    chest.opened = true
    sound.append("pickup")
    writeSave(save)
  }

  func readTerminal() -> LoreLog? {
    guard let secret = room.secret else { return nil }
    var log = terminalLogs.get(room)
    if log == nil {
      let next = LORE_LOGS[save.nextLoreIndex]
      log = next
      terminalLogs.set(room, next)
      save.nextLoreIndex = min(save.nextLoreIndex + 1, LORE_LOGS.count - 1)
      writeSave(save)
    }
    secret.terminalRead = true
    sound.append("pickup")
    return log
  }

  func crossDoor(_ destination: Room, _ side: WallSide) {
    enter(destination,
          side == 1 ? 38 : side == 3 ? W - 38 : W / 2,
          side == 0 ? H - 38 : side == 2 ? 38 : H / 2)
  }

  func canCollectOrb(_ orb: Orb) -> Bool {
    orb.kind != .curacion || hp < maxHp
  }

  func collectOrb(_ orb: Orb) {
    if orb.kind == .vital {
      maxHp += 1
      hp += 1
    } else if orb.kind == .dorado {
      hp = maxHp
      armor = max(armor, 2)
    } else { hp += 1 }
    burst(orb, orb.kind == .vital ? "#ff5387" : orb.kind == .dorado ? "#ffd454" : "#73ffab")
    sound.append("pickup")
    msg(orb.kind == .vital ? "ORBE VITAL · +1 CORAZÓN MÁXIMO"
      : orb.kind == .dorado ? "ORBE DORADO · VIDA COMPLETA Y 2 DE BLINDAJE" : "+1 VIDA")
  }

  func collectCredit(_ credit: Credit) {
    credits += credit.v
    effect("text", credit, lime, 0.65, "+\(credit.v)")
    credit.v = 0
    sound.append("pickup")
  }

  func collectVaultKey() {
    keys += 1
    msg("LLAVE DE BÓVEDA · +1")
    sound.append("pickup")
  }

  var canCollectFragments: Bool {
    guard let secret = room.secret else { return false }
    let f = NULLWALL_ROOM.fragments
    return !secret.fragmentsTaken && dist(p, Point(x: f.x, y: f.y)) < f.pickupRadius
  }

  func collectFragments() {
    guard let secret = room.secret else { return }
    secret.fragmentsTaken = true
    let got = awardFragments(NULLWALL_ROOM.fragments.amount)
    writeSave(save)
    msg("+\(got) FRAGMENTOS")
    sound.append("pickup")
  }

  @discardableResult
  func interact(_ desktop: Bool = false) -> InteractResult? {
    if state != .play { return nil }
    if desktop {
      guard let target = nearbyInteraction else { return nil }
      switch target.kind {
      case .chest:
        if let chest = target.chest { openChest(chest) }
        return nil
      case .shop: return .shop
      case .terminal: return readTerminal().map { .lore($0) }
      case .exit:
        state = .clear
        return nil
      case .wall:
        hitNullwall(target.side, Point(x: target.x, y: target.y))
        return nil
      case .orb:
        if let orb = target.orb {
          collectOrb(orb)
          if let i = room.orbs.firstIndex(where: { $0 === orb }) { room.orbs.remove(at: i) }
        }
        return nil
      case .credit:
        if let credit = target.credit {
          collectCredit(credit)
          if let i = loot.firstIndex(where: { $0 === credit }) { loot.remove(at: i) }
        }
        return nil
      case .vaultKey:
        if let key = target.key {
          collectVaultKey()
          if let i = room.vaultKeys.firstIndex(where: { $0 === key }) { room.vaultKeys.remove(at: i) }
        }
        return nil
      case .fragments:
        collectFragments()
        return nil
      }
    }
    if let chest = nearbyChest {
      openChest(chest)
      return nil
    }
    if nearNullwallTerminal { return readTerminal().map { .lore($0) } }
    if room.type == .boss && room.clear && dist(p, EXIT) < CHEST_TUNING.interactRadius {
      state = .clear
    }
    return nil
  }

  func next() {
    if state == .victory { endless = true }
    level += 1
    floorEvent = rollFloorEvent(level, rnd, floorEvent?.id)
    refreshRunMods()
    rooms = floor(rnd, level, runMods.extraVault)
    stock = []
    sold.removeAll()
    beginFloor()
    save.stats.bestFloor = max(save.stats.bestFloor, level)
    writeSave(save)
    state = .play
    enter(rooms[0], W / 2, H / 2)
  }

  func animateVictory(_ dt: Double) {
    victoryTime = max(0, victoryTime - dt)
    shake = max(0, shake - dt * 22)
    advanceFx(dt)
  }
}

import SwiftUI
import Observation

// Port of the app state machine in src/main.ts: mode (title / play / pause / dead / clear /
// victory), the open panel, start / home / dialog / close / back, the touch input, and frame().
// Touch only: no keyboard bindings, accounts, fullscreen or install hints.

/// main.ts `mode`.
enum AppMode: Equatable { case title, play, pause, dead, clear, victory }

/// main.ts `panel` (the dialog that is open). Literals with a dash become camelCase.
enum Panel: Equatable {
  case none, settings, terminal, vestidor, shop, runStart, victory, endlessPick
  case arsenal, controls, mapa, dead, clear, lore, codice
}

/// Pause family tabs (Prompt 33). "cuenta" is not ported (no accounts).
enum SettingsTab: String { case partida, ajustes, controles }

@Observable
final class KernelModel {
  // Observed UI state
  var mode: AppMode = .title
  var panel: Panel = .none
  var settingsTab: SettingsTab = .partida
  var revision = 0                       // bumped when Game / Save change behind SwiftUI's back
  var best = UIStore.bestFloor
  var record = UIStore.recordScore
  var muted = UIStore.muted { didSet { synth.muted = muted; UIStore.muted = muted } }
  var crt = UIStore.crt { didSet { UIStore.crt = crt } }
  var aimAssist = UIStore.aimAssist { didSet { UIStore.aimAssist = aimAssist; syncAssistFlags() } }
  var autoAim = UIStore.autoAim { didSet { UIStore.autoAim = autoAim; syncAssistFlags() } }
  var tipsOn = tipsEnabled() { didSet { setTipsEnabled(tipsOn) } }
  var startingFloor = 1
  var startingWeapon = 0
  var startingDifficulty: Difficulty = UIBridge.difficulty(raw: UIStore.difficultyRaw) {
    didSet { UIStore.difficultyRaw = UIBridge.raw(startingDifficulty) }
  }
  var currentLore: LoreLog?
  var progression: Save = readSave()
  var showStickHints = false
  var weaponSelectorUntil: Double = 0    // the 3-card selector after a weapon change

  // Per-frame state (not observed: the TimelineView re-reads it every frame)
  @ObservationIgnored var game: Game?
  @ObservationIgnored let synth = Synth()
  @ObservationIgnored lazy var tutorial = Tutorial(autoAimOn: { [weak self] in self?.autoAim ?? false })
  @ObservationIgnored private let clock = Clock()
  @ObservationIgnored private var prev: Double = 0
  @ObservationIgnored var now: Double = 0
  @ObservationIgnored var movimiento = CGVector.zero
  @ObservationIgnored var disparo = CGVector.zero
  @ObservationIgnored var aimHeld = false
  @ObservationIgnored var autoTarget: Foe?
  @ObservationIgnored var toastWeapon = ""
  @ObservationIgnored var weaponToastTime = 0.0
  @ObservationIgnored var stickHintTime = 0.0
  @ObservationIgnored private var transitionPending = false
  @ObservationIgnored private var forceTutorial = false
  /// Called by the touch controls when the game resets input (limpiarEntrada).
  @ObservationIgnored var releaseControls: [() -> Void] = []

  init() {
    synth.muted = muted
  }

  // MARK: - Run lifecycle

  func start() {
    synth.start()
    hideStickHints()
    toastWeapon = ""
    let g = Game(save: progression, floorNumber: startingFloor, weapon: startingWeapon, difficulty: startingDifficulty)
    game = g
    resetAutoAim()
    g.tactile = true
    g.discRecycle = aimAssist
    syncAssistFlags()
    if forceTutorial || !tutorialDone() { tutorial.begin(g, true) } else { tutorial.attach(g, true) }
    forceTutorial = false
    close()
    limpiarEntrada()
    remember()
    revision += 1
  }

  func startTutorial() {
    forceTutorial = true
    startingFloor = 1
    start()
  }

  func home() {
    tutorial.stop()
    game = nil
    close()
    mode = .title
    revision += 1
  }

  func remember() {
    guard let g = game else { return }
    best = max(best, g.level)
    record = max(record, g.score)
    UIStore.bestFloor = best
    UIStore.recordScore = record
  }

  func syncAssistFlags() {
    guard let g = game else { return }
    g.assisted = aimAssist || autoAim
    g.discRecycle = aimAssist
  }

  func limpiarEntrada() {
    game?.cancelChargedShot()
    movimiento = .zero
    disparo = .zero
    aimHeld = false
    releaseControls.forEach { $0() }
  }

  // MARK: - Dialogs (main.ts dialog / close / back)

  func dialog(_ type: Panel, lore log: LoreLog? = nil, tab: SettingsTab? = nil) {
    if type == .settings {
      if let tab { settingsTab = tab } else if panel != .settings { settingsTab = game != nil ? .partida : .ajustes }
      if game == nil && settingsTab == .partida { settingsTab = .ajustes }
    }
    limpiarEntrada()
    weaponSelectorUntil = 0
    if type == .lore { currentLore = log }
    panel = type
    if game != nil && mode == .play { mode = .pause }
    revision += 1
  }

  func close() {
    if panel == .shop, let g = game { ripperdocGoodbye(g) }
    panel = .none
    currentLore = nil
    mode = game != nil ? .play : .title
    clock.reset()
    if let g = game, g.state != .play {
      // A dialog closed over a finished run (e.g. revive failed): keep the end-of-run state.
      mode = UIBridge.appMode(for: g)
    }
    revision += 1
  }

  func back() {
    game?.pendingWeapon = nil
    if panel == .vestidor { dialog(.terminal) }
    else if panel == .endlessPick {
      switch mode {
      case .victory: dialog(.victory)
      case .clear: dialog(.clear)
      default: close()
      }
    }
    else if panel == .dead || panel == .clear || panel == .victory { return }
    else { close() }
  }

  /// Pause button (#pausa-movil / #settings).
  func pausePressed() {
    if mode == .dead || mode == .clear || mode == .victory { return }
    if panel == .arsenal { game?.pendingWeapon = nil }
    if panel == .settings { close() } else { dialog(.settings) }
  }

  func toggleFullMap() {
    if panel == .mapa { return close() }
    if mode == .play, let g = game, UIBridge.isPlaying(g), panel == .none { dialog(.mapa) }
  }

  // MARK: - End-of-run actions

  func next() {
    guard let g = game else { return }
    if g.needsEndlessPick { return dialog(.endlessPick) }
    g.next()
    remember()
    close()
  }

  func chooseEndless(_ id: String) {
    guard let g = game, g.chooseEndless(id) else { return }
    g.next()
    remember()
    close()
  }

  func revive() {
    if let g = game, g.reviveWithFragments() { close() }
  }

  func victoryTerminal() {
    home()
    dialog(.terminal)
  }

  func repeatTutorial() {
    guard let g = game else { return }
    close()
    tutorial.resetTips()
    tutorial.begin(g, true)
  }

  // MARK: - Terminal unlocks (main.ts unlock)

  func unlock(_ id: String) {
    let parts = id.split(separator: "-").map(String.init)
    guard let kind = parts.first else { return }
    let index = parts.count > 1 ? Int(parts[1]) ?? -1 : -1
    if kind == "weapon" || kind == "implant" {
      let isWeapon = kind == "weapon"
      let limit = isWeapon ? weapons.count : implants.count
      let cost = isWeapon ? PROGRESSION.weaponUnlock : PROGRESSION.implantUnlock
      let pool = isWeapon ? progression.unlocks.weapons : progression.unlocks.implants
      guard index >= 0, index < limit, !pool.contains(index), progression.fragments >= cost else { return }
      if isWeapon { progression.unlocks.weapons.append(index) } else { progression.unlocks.implants.append(index) }
      progression.fragments -= cost
    } else {
      switch kind {
      case "credits":
        guard !progression.unlocks.credits, progression.fragments >= PROGRESSION.startingCreditsCost else { return }
        progression.fragments -= PROGRESSION.startingCreditsCost; progression.unlocks.credits = true
      case "reroll":
        guard !progression.unlocks.reroll, progression.fragments >= PROGRESSION.rerollCost else { return }
        progression.fragments -= PROGRESSION.rerollCost; progression.unlocks.reroll = true
      case "heart":
        guard !progression.unlocks.heart, progression.fragments >= PROGRESSION.heartCost else { return }
        progression.fragments -= PROGRESSION.heartCost; progression.unlocks.heart = true
      default: return
      }
    }
    writeSave(progression)
    synth.start()
    synth.play("pickup")
    revision += 1
  }

  // MARK: - In-run actions (main.ts juego / interact / cycleWeapon)

  func interact(fromPrompt: Bool = false) {
    guard let g = game, mode == .play else { return }
    if !fromPrompt && g.nearRipperdoc { return openShop() }
    guard let result = UIBridge.interact(g, fromPrompt) else { return }
    switch result {
    case .shop: openShop()
    case .lore(let log):
      if let i = g.sound.lastIndex(of: "pickup") { g.sound.remove(at: i); synth.play("pickup") }
      dialog(.lore, lore: log)
    }
  }

  func openShop() {
    guard let g = game else { return }
    _ = ripperdocGreeting(g)
    dialog(.shop)
  }

  func juego(_ action: String) {
    guard mode == .play, let g = game else { return }
    if stickHintTime > 0 { hideStickHints() }
    switch action {
    case "salto": g.blink(input())
    case "pem": g.pulse()
    case "powerup": if !g.usePowerup() { g.msg("RANURA 3 VACÍA") }
    case "usar": interact()
    case "arma": dialog(.arsenal)
    default: break
    }
  }

  func cycleWeapon(_ direction: Int) {
    guard let g = game, mode == .play else { return }
    let inv = g.inventory
    guard !inv.isEmpty else { return }
    let i = inv.firstIndex(of: g.weapon) ?? 0
    g.weapon = inv[((i + direction) % inv.count + inv.count) % inv.count]
    weaponSelectorUntil = now + 0.9
  }

  func selectSlot(_ slot: Int) {
    guard mode == .play, let g = game else { return }
    guard slot < g.inventory.count else { g.msg("ESPACIO VACÍO"); return }
    g.weapon = g.inventory[slot]
    weaponSelectorUntil = now + 0.9
  }

  func hideStickHints() {
    stickHintTime = 0
    if showStickHints { DispatchQueue.main.async { self.showStickHints = false } }
  }

  func mute() {
    synth.start()
    muted.toggle()
  }

  // MARK: - Input (main.ts input(), touch branch)

  func input() -> Input {
    guard let g = game else { return Input(dx: 0, dy: 0, aim: Point(0, 0), fire: false) }
    let activo = hypot(disparo.dx, disparo.dy) > 0
    let stick: Double? = activo ? atan2(Double(disparo.dy), Double(disparo.dx)) : nil
    let target: Foe?
    if let stick { target = aimAssist ? coneTarget(g, stick, 0.8) : nil }
    else { target = (aimAssist || autoAim) ? autoAimTarget(g) : nil }
    autoTarget = target
    let a: Double
    if let target { a = atan2(target.y - g.p.y, target.x - g.p.x) }
    else if let stick { a = stick }
    else if hypot(movimiento.dx, movimiento.dy) > 0 { a = atan2(Double(movimiento.dy), Double(movimiento.dx)) }
    else { a = g.aim }
    let aim = target.map { Point($0.x, $0.y) } ?? Point(g.p.x + 10000 * cos(a), g.p.y + 10000 * sin(a))
    let inRange = target.map { autoAimInRange(g, $0) } ?? false
    return Input(dx: Double(movimiento.dx), dy: Double(movimiento.dy), aim: aim,
                 fire: activo || aimHeld || (autoAim && inRange))
  }

  // MARK: - frame() (called by the game screen's TimelineView every display frame)

  func frame(_ t: Double) {
    let dt = prev == 0 ? 0 : min(0.1, t - prev)
    prev = t
    now = t
    guard let g = game else { return }
    tutorial.update(g, dt, mode == .play)
    guard mode == .play, !transitionPending else { return }
    if !UIStore.stickHintsSeen {
      UIStore.stickHintsSeen = true
      stickHintTime = 4
      DispatchQueue.main.async { self.showStickHints = true }
    }
    if stickHintTime > 0 {
      stickHintTime -= dt
      if stickHintTime <= 0 { hideStickHints() }
    }
    weaponToastTime = max(0, weaponToastTime - dt)
    let name = weapons[g.weapon]
    if name != toastWeapon { toastWeapon = name; weaponToastTime = 1.6 }
    let controls = input()
    g.railAiming = controls.fire
    if g.state == .victory {
      g.animateVictory(dt)
    } else {
      clock.advance(dt) { step in g.step(step, controls) }
    }
    var played = Set<String>()
    for key in g.sound where played.insert(key).inserted { synth.play(key) }
    g.sound = []
    synth.tick(dt, heat: g.heat)
    if g.state != .play && (g.state != .victory || g.victoryTime <= 0) {
      transitionPending = true
      DispatchQueue.main.async {
        self.transitionPending = false
        guard let g = self.game, g.state != .play else { return }
        self.mode = UIBridge.appMode(for: g)
        self.remember()
        switch self.mode {
        case .dead: self.dialog(.dead)
        case .clear: self.dialog(.clear)
        case .victory: self.dialog(.victory)
        default: break
        }
      }
    }
  }

  /// visibilitychange / app background: pause like the web.
  func appWentInactive() {
    if mode == .play { dialog(.settings) }
  }
}

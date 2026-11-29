import Foundation
import Combine

// Port of src/game/tutorial.ts
// Prompts 22 + 24 · Tutorial in two parts.
// 1) Basics: a short list of steps that complete when the player does the thing.
// 2) Mechanic tips: shown once, the first time something happens (Overclock, overheat, chests,
//    Ripperdoc, NULLWALL, bosses, low health, a new power-up). Desktop and touch texts differ.
//
// Swift note: the web version builds its own DOM card. Here `Tutorial` is an ObservableObject that
// exposes the card state (hidden, isTip, isDone, isTouch, step, title, text, bar, skipLabel); the
// UI layer draws it and calls `skip()` from its button. Texts are plain strings: the desktop
// `<kbd>` keycaps become "[K]".

private struct Snapshot {
  let x: Double
  let y: Double
  let room: Room
  let kills: Int
  let emp: Int
  let used: Int
  let weapon: Int
}

private struct Ctx {
  let g: Game
  let t: Double
  let at: Snapshot
}

private enum TutorialText {
  case plain(String)
  case byAutoAim((Bool) -> String)
}

private struct Step {
  let title: String
  let desk: () -> String
  let touch: TutorialText
  let done: (Ctx) -> Bool
}

private struct Tip {
  let id: String
  let title: String
  let desk: (Game) -> String
  let touch: (Game) -> String
  let when: (Game) -> Bool
}

private let STORAGE = "kernel-tutorial-done"
private let TIPS_SEEN = "kernel-tips-seen"
private let TIPS_OFF = "kernel-tips-off"
private let TIP_TIME = 7.0

private func kbd(_ k: String) -> String { "[\(k)]" }

/// input.ts keyCaps() with the default bindings (desktop texts only; iOS shows the touch texts).
private func keyCaps(_ action: String) -> String {
  switch action {
  case "blink": return kbd("Espacio")
  case "interact": return kbd("F")
  case "pause": return kbd("Esc")
  default: return kbd(action)
  }
}

private let STEPS: [Step] = [
  Step(
    title: "Moverte",
    desk: { "\(["W", "A", "S", "D"].map(kbd).joined()) o las flechas para moverte por la sala." },
    touch: .plain("Arrastra el pulgar en la mitad izquierda para moverte."),
    done: { c in hypot(c.g.p.x - c.at.x, c.g.p.y - c.at.y) > 100 }
  ),
  Step(
    title: "Salto",
    desk: { "\(keyCaps("blink")) o clic derecho: blink hacia donde te mueves, o hasta tu disco si está en vuelo. Sube 9 °C." },
    touch: .plain("Toca SALTO: blink hacia donde te mueves, o hasta tu disco si está en vuelo (+9 °C)."),
    done: { c in c.g.blinkCD > 0 }
  ),
  Step(
    title: "Puertas",
    desk: { "Camina hacia la puerta iluminada para pasar de sala. No necesitas ninguna tecla." },
    touch: .plain("Sigue la flecha cian y camina hacia la puerta."),
    done: { c in c.g.room !== c.at.room }
  ),
  Step(
    title: "Combate",
    desk: { "Apunta con el mouse y mantén el clic izquierdo para disparar. El disco rebota en las paredes; un kill con rebote da más calor y créditos." },
    touch: .byAutoAim { auto in auto
      ? "Disparas solo al enemigo marcado en lima. Tú esquiva las balas rosas."
      : "Mantén el mando rosa para disparar: la mira se pega al enemigo más cercano (marca lima). Arrástralo hacia otro para cambiar."
    },
    done: { c in c.g.kills > c.at.kills }
  ),
  Step(
    title: "Ranuras 1 · 2 · 3",
    desk: { "\(kbd("1")) cambia de arma · \(kbd("2")) lanza PEM (borra balas cercanas) · \(kbd("3")) usa tu power-up. Prueba el \(kbd("2")) o el \(kbd("3"))." },
    touch: .plain("Abajo: 1 cambia de arma, 2 lanza PEM (borra balas cercanas), 3 usa tu power-up. Toca el 2 o el 3."),
    done: { c in
      c.g.powerupsUsed > c.at.used || c.g.emp < c.at.emp || c.g.weapon != c.at.weapon
        || (c.g.powerup == nil && c.g.emp == 0) || c.t > 20
    }
  ),
  Step(
    title: "Listo",
    desk: { "Te iré dando consejos cuando pase algo nuevo. \(keyCaps("pause")) pausa: Controles, Repetir tutorial y Consejos." },
    touch: .plain("Te iré dando consejos cuando pase algo nuevo. ⏸ pausa: Controles, Repetir tutorial y Consejos."),
    done: { c in c.t > 5 }
  ),
]

private let TIPS: [Tip] = [
  Tip(
    id: "overclock", title: "Overclock",
    desk: { _ in "Pasaste de 50 °C: +35 % de daño, +18 % de velocidad y créditos ×2. Mata seguido para mantenerlo; el calor baja si pasas 2 s sin matar." },
    touch: { _ in "Arriba de 50 °C: +35 % de daño y créditos ×2. Mata seguido para mantenerlo." },
    when: { g in g.heat >= 50 && g.vent <= 0 }
  ),
  Tip(
    id: "overheat", title: "Sobrecalentado",
    desk: { _ in "A 100 °C ventilas 3 s: sin Overclock ni blink. La Purga térmica (\(kbd("3"))) o el implante Refrigeración líquida te sacan antes." },
    touch: { _ in "A 100 °C ventilas 3 s: sin Overclock ni blink. La Purga térmica te saca antes." },
    when: { g in g.vent > 0 }
  ),
  Tip(
    id: "powerup", title: "Power-up",
    desk: { g in
      guard let p = g.powerup else { return "" }
      let info = POWERUPS[p]
      return "En la ranura 3: \(info.name) — \(info.desc). Úsalo con \(kbd("3")). Solo cabe uno; salen de cofres."
    },
    touch: { g in
      guard let p = g.powerup else { return "" }
      let info = POWERUPS[p]
      return "Ranura 3: \(info.name) — \(info.desc). Tócalo para usarlo."
    },
    when: { g in g.powerup != nil && g.kills > 0 }
  ),
  Tip(
    id: "chest", title: "Cofres",
    desk: { _ in "Acércate y presiona \(keyCaps("interact")). Común: créditos, curación, fragmentos o power-up. Raro: implante. Bóveda: llave de élite o 30 CR, siempre un legendario." },
    touch: { _ in "Acércate y toca USAR. Común: créditos, curación o power-up. Raro: implante. Bóveda: llave o 30 CR." },
    when: { g in g.nearbyChest != nil }
  ),
  Tip(
    id: "ripperdoc", title: "Ripperdoc",
    desk: { _ in "Mejora tu arma (Mk II +20 %, Mk III elige un mod), compra implantes, curación y el Backup de conciencia (60 CR), que te revive una vez." },
    touch: { _ in "Mejora tu arma (Mk II, Mk III con mod), compra implantes y el Backup de conciencia, que te revive." },
    when: { g in g.nearRipperdoc }
  ),
  Tip(
    id: "nullwall", title: "Grieta NULLWALL",
    desk: { _ in "Esa marca glitch es una sala secreta. Golpéala con 80 °C o más para abrirla: Bóveda gratis, 5 fragmentos y un terminal de lore." },
    touch: { _ in "Esa grieta es una sala secreta: golpéala con 80 °C o más para abrirla." },
    when: { g in g.nearbyInteraction?.kind == .wall }
  ),
  Tip(
    id: "boss", title: "Jefe",
    desk: { _ in "Cada ataque avisa con un destello neón antes de golpear. Al vencerlo: 10 fragmentos y la salida al siguiente piso." },
    touch: { _ in "Cada ataque avisa con un destello neón. Al vencerlo: 10 fragmentos y el siguiente piso." },
    when: { g in g.foes.contains { $0.k == .boss && $0.hp > 0 && $0.spawn <= 0 } }
  ),
  Tip(
    id: "lowhp", title: "Último corazón",
    desk: { _ in "Los orbes verdes curan y se recogen al pasar. Los fragmentos se conservan al morir; créditos, implantes y mejoras no." },
    touch: { _ in "Los orbes verdes curan. Al morir conservas los fragmentos; lo demás se pierde." },
    when: { g in g.hp == 1 && g.maxHp > 1 }
  ),
]

private func read(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }
private func write(_ key: String, _ value: String) { UserDefaults.standard.set(value, forKey: key) }

func tutorialDone() -> Bool { read(STORAGE) == "on" }
func tipsEnabled() -> Bool { read(TIPS_OFF) != "on" }
func setTipsEnabled(_ on: Bool) { write(TIPS_OFF, on ? "off" : "on") }

/// createTutorial(host, autoAimOn) → Tutorial(autoAimOn:). The card is drawn by the UI from the
/// published properties below.
final class Tutorial: ObservableObject {
  // ── card state (the DOM card of the web version) ──
  /// `card.hidden`
  @Published private(set) var hidden = true
  /// `.is-tip`
  @Published private(set) var isTip = false
  /// `.is-done` (step ticked; next one appears after a short beat)
  @Published private(set) var isDone = false
  /// `.is-touch`
  @Published private(set) var isTouch = false
  /// ".tutorial-step": "2/6" or "CONSEJO".
  @Published private(set) var stepLabel = ""
  /// ".tutorial-title"
  @Published private(set) var title = ""
  /// ".tutorial-text"
  @Published private(set) var text = ""
  /// ".tutorial-bar i" width, 0…1.
  @Published private(set) var bar = 0.0
  /// ".tutorial-skip": "Saltar tutorial" or "Cerrar".
  @Published private(set) var skipLabel = "Saltar tutorial"
  /// `document.body.classList "tutorial-on"`: the basic steps are running.
  @Published private(set) var tutorialOn = false

  private let autoAimOn: () -> Bool
  private var index = -1, t = 0.0, touch = false, flash = 0.0
  private var at: Snapshot?
  private weak var game: Game?
  private var tip: Tip?
  private var tipTime = 0.0
  private var seen: Set<String>

  init(autoAimOn: @escaping () -> Bool = { false }) {
    self.autoAimOn = autoAimOn
    seen = Set((read(TIPS_SEEN) ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty })
  }

  var active: Bool { index >= 0 }

  private func snapshot(_ g: Game) -> Snapshot {
    return Snapshot(x: g.p.x, y: g.p.y, room: g.room, kills: Int(g.kills), emp: Int(g.emp),
                    used: Int(g.powerupsUsed), weapon: Int(g.weapon))
  }

  private func show() {
    let step = STEPS[index]
    isTip = false
    isDone = false
    stepLabel = "\(index + 1)/\(STEPS.count)"
    title = step.title
    if touch {
      switch step.touch {
      case .plain(let s): text = s
      case .byAutoAim(let f): text = f(autoAimOn())
      }
    } else {
      text = step.desk()
    }
    bar = Double(index) / Double(STEPS.count)
    skipLabel = "Saltar tutorial"
  }

  private func showTip(_ g: Game, _ next: Tip) {
    let s = touch ? next.touch(g) : next.desk(g)
    seen.insert(next.id)
    write(TIPS_SEEN, seen.joined(separator: ","))
    if s.isEmpty { return }
    tip = next
    tipTime = 0
    hidden = false
    isTip = true
    isDone = false
    stepLabel = "CONSEJO"
    title = next.title
    text = s
    bar = 0
    skipLabel = "Cerrar"
  }

  private func hide() {
    hidden = true
    tutorialOn = false
  }

  private func finishSteps() {
    index = -1
    hide()
    write(STORAGE, "on")
  }

  /// The card's skip / close button.
  func skip() {
    if tip != nil { tip = nil; hide(); return }
    finishSteps()
  }

  func begin(_ g: Game, _ isTouch: Bool) {
    game = g
    touch = isTouch
    index = 0
    t = 0
    flash = 0
    tip = nil
    at = snapshot(g)
    hidden = false
    self.isTouch = isTouch
    tutorialOn = true
    show()
  }

  /// A run without the basic steps still gets the mechanic tips.
  func attach(_ g: Game, _ isTouch: Bool) {
    game = g
    touch = isTouch
    index = -1
    tip = nil
    hide()
    self.isTouch = isTouch
  }

  func resetTips() {
    seen = []
    write(TIPS_SEEN, "")
  }

  func stop() {
    index = -1
    tip = nil
    hide()
  }

  func update(_ g: Game, _ dt: Double, _ playing: Bool) {
    if g !== game { return }
    if !playing { return }
    if index >= 0, let snap = at {
      t += dt
      if flash > 0 {
        flash -= dt
        if flash <= 0 {
          index += 1
          if index >= STEPS.count { return finishSteps() }
          t = 0
          at = snapshot(g)
          show()
        }
        return
      }
      if STEPS[index].done(Ctx(g: g, t: t, at: snap)) {
        // Short beat so the player sees the step tick before the next one appears.
        flash = 0.7
        isDone = true
        bar = Double(index + 1) / Double(STEPS.count)
      }
      return
    }
    if tip != nil {
      tipTime += dt
      bar = min(1, tipTime / TIP_TIME)
      if tipTime >= TIP_TIME { tip = nil; hide() }
      return
    }
    if !tipsEnabled() || g.state != .play { return }
    if let next = TIPS.first(where: { !seen.contains($0.id) && $0.when(g) }) { showTip(g, next) }
  }
}

import Foundation

// Port of src/game/endless.ts
// Prompt 37 · Endless-mode modifier state: offers, picks, combined mods and score multiplier.
// EndlessState is a plain value (Codable, safe to serialise into a save).

struct EndlessState: Equatable, Codable {
  var picks: [String: Int]
}

/// Optional context so offers skip modifiers that would be pointless right now.
struct OfferContext {
  var maxHp: Int? = nil
}

func newEndlessState() -> EndlessState {
  EndlessState(picks: [:])
}

func modifierById(_ id: String) -> EndlessModifier? {
  ENDLESS_MODIFIERS.first { $0.id == id }
}

func stacksOf(_ state: EndlessState, _ id: String) -> Int {
  state.picks[id] ?? 0
}

private func available(_ m: EndlessModifier, _ state: EndlessState, _ ctx: OfferContext) -> Bool {
  if stacksOf(state, m.id) >= m.maxStacks { return false }
  if m.excludes?.contains(where: { stacksOf(state, $0) > 0 }) == true { return false }
  // A heart curse at 1–2 max hearts would be cruel or a near-instant loss.
  if m.mods.maxHpDelta < 0, let maxHp = ctx.maxHp,
     Double(maxHp) + m.mods.maxHpDelta < Double(ENDLESS_TUNING.heartCurseMinMaxHp) { return false }
  // Fewer PEM charges when the base is already gone is pointless.
  if m.mods.empDelta < 0,
     Double(ENDLESS_TUNING.baseEmp) + endlessMods(state).empDelta + m.mods.empDelta < 0 { return false }
  return true
}

/// Up to 3 distinct modifiers (weighted, without replacement). Always ≥ 2 thanks to the 99-stack ones.
func offerModifiers(_ state: EndlessState, _ random: () -> Double = rnd, _ ctx: OfferContext = OfferContext()) -> [EndlessModifier] {
  var pool = ENDLESS_MODIFIERS.filter { available($0, state, ctx) }
  var out: [EndlessModifier] = []
  while out.count < ENDLESS_TUNING.offerCount && !pool.isEmpty {
    let total = pool.reduce(0) { $0 + ($1.weight ?? 1) }
    var roll = random() * total
    var index = pool.count - 1
    for i in pool.indices {
      roll -= pool[i].weight ?? 1
      if roll < 0 { index = i; break }
    }
    out.append(pool.remove(at: index))
  }
  return out
}

/// Returns a new state with one more stack of `id` (unknown or maxed ids are ignored).
func applyPick(_ state: EndlessState, _ id: String) -> EndlessState {
  guard let m = modifierById(id), stacksOf(state, id) < m.maxStacks else { return state }
  var picks = state.picks
  picks[id] = stacksOf(state, id) + 1
  return EndlessState(picks: picks)
}

/// Combined mods of every pick: multipliers compound per stack, deltas add, booleans OR.
func endlessMods(_ state: EndlessState) -> RunMods {
  var out = NEUTRAL_MODS
  // Stable order (TS iterates insertion order; the result does not depend on it).
  for m in ENDLESS_MODIFIERS {
    let stacks = state.picks[m.id] ?? 0
    if stacks <= 0 { continue }
    for key in RunModsKey.allCases {
      switch MOD_KIND[key]! {
      case .mul:
        let path = RunMods.numberKeys[key]!
        out[keyPath: path] *= pow(m.mods[keyPath: path], Double(stacks))
      case .add:
        let path = RunMods.numberKeys[key]!
        out[keyPath: path] += m.mods[keyPath: path] * Double(stacks)
      case .or:
        let path = RunMods.flagKeys[key]!
        out[keyPath: path] = out[keyPath: path] || m.mods[keyPath: path]
      }
    }
  }
  return out
}

/// 1 + Σ scoreBonus × stacks. Multiply the run's score multiplier by this.
func endlessScoreMultiplier(_ state: EndlessState) -> Double {
  var total = 1.0
  for (id, stacks) in state.picks { total += (modifierById(id)?.scoreBonus ?? 0) * Double(max(0, stacks)) }
  return (total * 100).rounded() / 100
}

struct ActiveModifier {
  let modifier: EndlessModifier
  let stacks: Int
}

/// Active picks in a stable order, for the HUD/map/pause list.
func activeModifiers(_ state: EndlessState) -> [ActiveModifier] {
  ENDLESS_MODIFIERS
    .filter { stacksOf(state, $0.id) > 0 }
    .map { ActiveModifier(modifier: $0, stacks: stacksOf(state, $0.id)) }
}

/// String(Math.round(n * 100) / 100): "1.5", "2", "1.25".
private func fmt(_ n: Double) -> String {
  let v = (n * 100).rounded() / 100
  if v == v.rounded() && abs(v) < 1e15 { return String(Int(v)) }
  return String(v)
}

struct ModifierDescription {
  let title: String
  let line: String
  let stackLabel: String
  let scoreLabel: String
}

/// Strings for a pick card: title, line (+score), and a stack label ("NUEVO" or "2/3").
func describeModifier(_ m: EndlessModifier, _ state: EndlessState) -> ModifierDescription {
  let stacks = stacksOf(state, m.id)
  let stackLabel = m.maxStacks == 1 ? "ÚNICO"
    : stacks == 0 ? "NUEVO"
    : m.maxStacks >= 99 ? "×\(stacks + 1)"
    : "\(stacks + 1)/\(m.maxStacks)"
  let now = endlessScoreMultiplier(state)
  return ModifierDescription(
    title: m.name.uppercased(),
    line: m.line,
    stackLabel: stackLabel,
    scoreLabel: "puntos ×\(fmt(now)) → ×\(fmt(now + m.scoreBonus))"
  )
}

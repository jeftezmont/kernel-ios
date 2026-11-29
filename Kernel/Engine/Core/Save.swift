import Foundation

// Port of src/game/save.ts. localStorage → UserDefaults (same key, same JSON shape).
// Save is a class because the TS code shares one save object between main.ts and the Game.

final class Save: Codable {
  struct Unlocks: Codable, Equatable {
    var weapons: [Int]
    var implants: [Int]
    var credits: Bool
    var reroll: Bool
    var heart: Bool
    var prisma: Bool
  }
  struct Settings: Codable, Equatable {
    var showKeys: Bool
  }
  struct Stats: Codable, Equatable {
    var runs: Int
    var wins: Int
    var kills: Int
    var bestFloor: Int
    var deaths: Int
    var breaches: Int
    var weaponWins: [Int]
  }

  var version: Int = 1
  var nextLoreIndex: Int
  var fragments: Int
  // Audit: lifetime totals, so merging devices can never give spent fragments back.
  var earned: Int
  var spent: Int
  var unlocks: Unlocks
  var cosmetics: [String]
  var equipped: [String: String]
  var checkpoints: [Int]
  var settings: Settings
  var stats: Stats

  init(nextLoreIndex: Int, fragments: Int, earned: Int, spent: Int, unlocks: Unlocks, cosmetics: [String],
       equipped: [String: String], checkpoints: [Int], settings: Settings, stats: Stats) {
    self.nextLoreIndex = nextLoreIndex
    self.fragments = fragments
    self.earned = earned
    self.spent = spent
    self.unlocks = unlocks
    self.cosmetics = cosmetics
    self.equipped = equipped
    self.checkpoints = checkpoints
    self.settings = settings
    self.stats = stats
  }

  /// A JSON-compatible dictionary of this save (same shape as the TS object).
  var json: [String: Any] {
    guard let data = try? JSONEncoder().encode(self),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    return object
  }
}

private let SAVE_KEY = "kernel.save.v1"
private let baseImplants = Array(0..<IMPLANT.siphon)

private func count(_ value: Any?) -> Int {
  guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return 0 }
  let d = n.doubleValue
  guard d.isFinite, d == d.rounded(), d >= 0, d <= 9_007_199_254_740_991 else { return 0 }
  return Int(d)
}
private func record(_ value: Any?) -> [String: Any] { value as? [String: Any] ?? [:] }
private func list(_ value: Any?) -> [Any] { value as? [Any] ?? [] }
private func isTrue(_ value: Any?) -> Bool {
  guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return false }
  return n.boolValue
}
private func listInts(_ value: Any?) -> [Int] {
  list(value).compactMap { v -> Int? in
    guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
    let d = n.doubleValue
    return d == d.rounded() && abs(d) < 1e15 ? Int(d) : nil
  }
}
private func ids(_ value: Any?, _ allowed: [Int]) -> [Int] {
  let present = Set(listInts(value))
  return allowed.filter { present.contains($0) }
}

func readSave() -> Save {
  var raw: Any = [String: Any]()
  if let text = UserDefaults.standard.string(forKey: SAVE_KEY), let data = text.data(using: .utf8),
     let object = try? JSONSerialization.jsonObject(with: data) {
    raw = object
  }
  let save = parseSave(raw)
  fragmentBaseline = save.fragments
  return save
}

/// Prompt 27: validates any save-shaped object (local or from the cloud).
func parseSave(_ raw: Any?) -> Save {
  let data = record(raw), unlocks = record(data["unlocks"]), stats = record(data["stats"])
  var equipped: [String: String] = [:]
  for (key, value) in record(data["equipped"]) { if let s = value as? String { equipped[key] = s } }
  var cosmetics: [String] = []
  for case let id as String in list(data["cosmetics"]) where !cosmetics.contains(id) { cosmetics.append(id) }
  let settings = record(data["settings"])
  let showKeys: Bool = {
    if let n = settings["showKeys"] as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue }
    return true
  }()
  let weaponWins = list(stats["weaponWins"])
  return Save(
    nextLoreIndex: min(count(data["nextLoreIndex"]), LORE_LOGS.count - 1),
    fragments: count(data["fragments"]),
    // Old saves have no totals: everything they hold counts as earned, nothing as spent.
    earned: max(count(data["earned"]), count(data["fragments"]) + count(data["spent"])),
    spent: count(data["spent"]),
    unlocks: Save.Unlocks(
      weapons: [0] + ids(unlocks["weapons"], Array(weapons.indices.dropFirst())),
      implants: baseImplants + ids(unlocks["implants"], Array(implants.indices.dropFirst(IMPLANT.siphon))),
      credits: isTrue(unlocks["credits"]),
      reroll: isTrue(unlocks["reroll"]),
      heart: isTrue(unlocks["heart"]),
      prisma: isTrue(unlocks["prisma"])),
    cosmetics: cosmetics,
    equipped: equipped,
    checkpoints: [1] + ids(data["checkpoints"], PROGRESSION.checkpointFloors),
    settings: Save.Settings(showKeys: showKeys),
    stats: Save.Stats(
      runs: count(stats["runs"]), wins: count(stats["wins"]), kills: count(stats["kills"]),
      bestFloor: count(stats["bestFloor"]), deaths: count(stats["deaths"]), breaches: count(stats["breaches"]),
      weaponWins: weapons.indices.map { i in count(i < weaponWins.count ? weaponWins[i] : nil) }))
}

// Prompt 27: listeners (cloud sync) are told every time progress is written.
private var saveListeners: [Int: (Save) -> Void] = [:]
private var nextSaveListener = 0
@discardableResult
func onSaveWritten(_ fn: @escaping (Save) -> Void) -> () -> Void {
  let id = nextSaveListener
  nextSaveListener += 1
  saveListeners[id] = fn
  return { saveListeners.removeValue(forKey: id) }
}

/// The balance last seen by writeSave; changes since then are counted as earned or spent.
private var fragmentBaseline: Int? = nil
func setFragmentBaseline(_ fragments: Int) { fragmentBaseline = fragments }

func writeSave(_ save: Save) {
  if let baseline = fragmentBaseline {
    let delta = save.fragments - baseline
    if delta > 0 { save.earned += delta }
    else if delta < 0 { save.spent -= delta }
  }
  fragmentBaseline = save.fragments
  if let data = try? JSONEncoder().encode(save), let text = String(data: data, encoding: .utf8) {
    UserDefaults.standard.set(text, forKey: SAVE_KEY)
  }
  for key in saveListeners.keys.sorted() { saveListeners[key]?(save) }
}

/// Prompt 27: merges two saves so nothing is ever lost between devices:
/// unlocks and cosmetics are joined, counters take the higher value, settings follow `mine`.
func mergeSaves(_ mine: Save, _ theirs: Save) -> Save {
  func union<T: Hashable>(_ a: [T], _ b: [T]) -> [T] {
    var seen = Set<T>(), out: [T] = []
    for v in a + b where seen.insert(v).inserted { out.append(v) }
    return out
  }
  var equipped = theirs.equipped
  for (k, v) in mine.equipped { equipped[k] = v }
  let earned = max(mine.earned, theirs.earned), spent = max(mine.spent, theirs.spent)
  let merged: [String: Any] = [
    "version": 1,
    "nextLoreIndex": max(mine.nextLoreIndex, theirs.nextLoreIndex),
    // Balance = most earned − most spent: a purchase on one device is never undone by a stale one.
    "earned": earned,
    "spent": spent,
    "fragments": max(0, earned - spent),
    "unlocks": [
      "weapons": union(mine.unlocks.weapons, theirs.unlocks.weapons),
      "implants": union(mine.unlocks.implants, theirs.unlocks.implants),
      "credits": mine.unlocks.credits || theirs.unlocks.credits,
      "reroll": mine.unlocks.reroll || theirs.unlocks.reroll,
      "heart": mine.unlocks.heart || theirs.unlocks.heart,
      "prisma": mine.unlocks.prisma || theirs.unlocks.prisma,
    ] as [String: Any],
    "cosmetics": union(mine.cosmetics, theirs.cosmetics),
    "equipped": equipped,
    "checkpoints": union(mine.checkpoints, theirs.checkpoints),
    "settings": ["showKeys": mine.settings.showKeys],
    "stats": [
      "runs": max(mine.stats.runs, theirs.stats.runs),
      "wins": max(mine.stats.wins, theirs.stats.wins),
      "kills": max(mine.stats.kills, theirs.stats.kills),
      "bestFloor": max(mine.stats.bestFloor, theirs.stats.bestFloor),
      "deaths": max(mine.stats.deaths, theirs.stats.deaths),
      "breaches": max(mine.stats.breaches, theirs.stats.breaches),
      "weaponWins": mine.stats.weaponWins.enumerated().map { i, n in
        max(n, i < theirs.stats.weaponWins.count ? theirs.stats.weaponWins[i] : 0)
      },
    ] as [String: Any],
  ]
  // Round-trip through JSON so Bool/Int bridging matches what parseSave expects.
  if let data = try? JSONSerialization.data(withJSONObject: merged),
     let object = try? JSONSerialization.jsonObject(with: data) {
    return parseSave(object)
  }
  return parseSave(merged)
}

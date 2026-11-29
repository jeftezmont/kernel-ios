import Foundation

// Local settings (main.ts localStorage keys, same names under UserDefaults). No accounts, no cloud.

enum UIStore {
  static let d = UserDefaults.standard
  static func string(_ key: String) -> String? { d.string(forKey: key) }
  static func set(_ key: String, _ value: String) { d.set(value, forKey: key) }

  /// "kernel-floor" / "kernel-score": best floor and best score on this device.
  static var bestFloor: Int {
    get { Int(string("kernel-floor") ?? "") ?? 0 }
    set { set("kernel-floor", String(newValue)) }
  }
  static var recordScore: Int {
    get { Int(string("kernel-score") ?? "") ?? 0 }
    set { set("kernel-score", String(newValue)) }
  }
  /// "kernel-muted": "on" when muted.
  static var muted: Bool {
    get { string("kernel-muted") == "on" }
    set { set("kernel-muted", newValue ? "on" : "off") }
  }
  /// "kernel-crt": scanline overlay, on unless "off".
  static var crt: Bool {
    get { string("kernel-crt") != "off" }
    set { set("kernel-crt", newValue ? "on" : "off") }
  }
  /// autoAim.ts: aim assist, on by default on touch.
  static var aimAssist: Bool {
    get { string("kernel-aim-assist") != "off" }
    set { set("kernel-aim-assist", newValue ? "on" : "off") }
  }
  /// autoAim.ts: auto-fire, off by default.
  static var autoAim: Bool {
    get { string("kernel-auto-aim") == "on" }
    set { set("kernel-auto-aim", newValue ? "on" : "off") }
  }
  /// difficulty.ts: "facil" | "medio" | "dificil", default "medio".
  static var difficultyRaw: String {
    get { let v = string("kernel-difficulty"); return v == "facil" || v == "dificil" ? v! : "medio" }
    set { set("kernel-difficulty", newValue) }
  }
  /// First run shows the stick labels for 4 s.
  static var stickHintsSeen: Bool {
    get { string("kernel-stick-hints") == "seen" }
    set { set("kernel-stick-hints", newValue ? "seen" : "") }
  }
}

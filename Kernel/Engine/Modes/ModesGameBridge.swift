import Foundation

// The few Game calls Engine/Modes makes whose Swift signatures depend on Engine/Core's sim port.
// Every call site in Engine/Modes goes through these, so aligning with Core is a one-file change.
// Names and argument order follow sim.ts.

@inline(__always) func mgSound(_ g: Game, _ name: String) { g.sound.push(name) }

@inline(__always) func mgEffect(_ g: Game, _ type: String, _ at: some PointLike, _ color: String,
                                _ life: Double? = nil, _ label: String? = nil) {
  _ = g.effect(type, at, color, life ?? 0.45, label ?? "")
}

@inline(__always) func mgMove(_ g: Game, _ e: some PointObject, _ dx: Double, _ dy: Double, _ radius: Double? = nil) {
  if let radius { g.move(e, dx, dy, radius) } else { g.move(e, dx, dy) }
}

@discardableResult
@inline(__always) func mgSpawn(_ g: Game, _ k: Kind, _ x: Double, _ y: Double) -> Foe { g.spawn(k, x, y) }

@inline(__always) func mgHurt(_ g: Game) { g.hurt() }

@inline(__always) func mgBurst(_ g: Game, _ at: some PointLike, _ color: String) { g.burst(at, color) }

@inline(__always) func mgMsg(_ g: Game, _ s: String) { g.msg(s) }

@inline(__always) func mgTemp(_ g: Game, _ delta: Double) { g.temp(delta) }

import SwiftUI

// Port of src/game/proxy.ts: PROXY // MIRROR (floor 2 boss). Teleports between four nodes,
// leaves decoys behind and, in phase 2, locks a cross laser on its position.

private let proxyTuning = PROXY_TUNING
private let proxyNodes: [Point] = proxyTuning.nodeY.flatMap { y in proxyTuning.nodeX.map { x in Point(x: x * W, y: y * H) } }

private func pick(_ items: inout [Int]) -> Int {
  items.remove(at: Int(rnd() * Double(items.count)))
}

func createProxy() -> Encounter {
  let tuning = proxyTuning
  let nodes = proxyNodes
  var node = 0, destination = -1
  var teleport = tuning.teleport[0], flicker: Double = 0
  var laserClock = tuning.laser.period, laserTime: Double = 0
  var lockedCross: Point?

  func spawnImage(_ g: Game, _ p: Point) {
    let copy = g.spawn(.proxyDecoy, p.x, p.y)
    copy.hp = tuning.decoyHp
    copy.max = tuning.decoyHp
    copy.spawn = 0
    copy.t = tuning.attacks.period
  }

  func drawImage(_ c: inout GraphicsContext, _ f: Foe, _ g: Game, _ touch: Bool) {
    let real = f.k == .boss
    let color = f.flash > 0 ? "#ffffff" : pink
    var layer = c
    if !touch { layer.addFilter(.shadow(color: cssColor(pink), radius: 6)) }
    hex(&layer, f, tuning.radius, color, f.angle, lineWidth: 2)
    circle(&layer, f, tuning.radius + 10, "#682849", lineWidth: 2)
    hex(&layer, f, tuning.radius * 0.46, real ? "#ff80aa" : "#ff628e", g.time, 4, lineWidth: real ? 1 + tuning.outline : 1)
    if real && g.mods.contains(IMPLANT.cornea) {
      let text = Text("SEÑAL REAL").font(.custom("IBM Plex Mono", size: 12)).foregroundColor(cssColor(cyan))
      layer.draw(text, at: CGPoint(x: f.x, y: f.y - tuning.radius - 17), anchor: .bottom)
    }
  }

  return Encounter(
    start: { g in
      guard let f = g.foes.first(where: { $0.k == .boss }) else { return }
      node = Int(rnd() * Double(nodes.count))
      f.x = nodes[node].x
      f.y = nodes[node].y
      f.t = tuning.attacks.period
    },
    ai: { g, f, dt in
      if f.k != .boss && f.k != .proxyDecoy { return false }
      f.angle = aimAt(f, g.p)
      let core = g.foes.first { $0.k == .boss }
      if f.k == .boss {
        if f.hp < f.max * tuning.phaseAt && f.phase == 1 {
          f.phase = 2
          teleport = min(teleport, tuning.teleport[1])
          g.burst(f, pink)
          g.sound.append("alarm")
        }
        if flicker > 0 {
          flicker -= dt
          if flicker <= 0 {
            let old = f.point
            node = destination
            f.x = nodes[node].x
            f.y = nodes[node].y
            g.effect("ring", old, pink)
            g.effect("ring", f, pink)
            for clone in g.foes where clone.k == .proxyDecoy { clone.hp = 0 }
            var others = nodes.indices.filter { $0 != node }
            for _ in 0..<tuning.decoys { spawnImage(g, nodes[pick(&others)]) }
            teleport = tuning.teleport[f.phase - 1] - tuning.telegraph
          }
        } else {
          teleport -= dt
          if teleport <= 0 {
            var candidates = nodes.indices.filter { $0 != node }
            destination = pick(&candidates)
            flicker = tuning.telegraph
            g.sound.append("warn")
          }
        }
        if f.phase == 2 {
          laserClock -= dt
          if laserClock <= 0 {
            laserClock += tuning.laser.period
            laserTime = tuning.laser.warning + tuning.laser.active
            lockedCross = f.point
            g.sound.append("warn")
          }
          if let cross = lockedCross {
            laserTime -= dt
            if laserTime <= 0 { lockedCross = nil }
            else if laserTime <= tuning.laser.active &&
              min(abs(cross.x - g.p.x), abs(cross.y - g.p.y)) < tuning.laser.width {
              g.hurt(tuning.laser.damage)
            }
          }
        }
        if distance(f, g.p) < tuning.radius { g.hurt() }
      }
      if f.t <= 0 && (f.k == .boss || core?.phase == 2) {
        let attacks = tuning.attacks
        fan(g, f, f.angle, attacks.count, attacks.spread, attacks.speed * (f.k == .boss ? 1 : tuning.decoySpeedFactor))
        f.t = attacks.period
      }
      return true
    },
    radius: { f in f.k == .boss || f.k == .proxyDecoy ? tuning.radius : nil },
    onKill: { g, f in
      if f.k != .proxyDecoy { return nil }
      for i in 0..<tuning.glitchPixels {
        let angle = Double(i) * TAU / Double(tuning.glitchPixels)
        let fx = g.effect("pixel", f, i % 2 != 0 ? cyan : pink, tuning.glitchLife)
        fx.vx = cos(angle) * 130
        fx.vy = sin(angle) * 130
      }
      return KillReward.none
    },
    drawBack: { c, g, _ in
      for point in nodes { circle(&c, point, tuning.radius + 17, "#622645", lineWidth: 1, dash: [4, 8]) }
      if flicker > 0 && Int((g.time * 24).rounded(.down)) % 2 != 0 && destination >= 0 {
        hex(&c, nodes[destination], tuning.radius, "#ff75ac", g.time * 4, lineWidth: 3)
      }
    },
    drawFoe: { c, g, f, touch in
      if f.k != .boss && f.k != .proxyDecoy { return false }
      drawImage(&c, f, g, touch)
      return true
    },
    drawFront: { c, g, touch in
      guard let cross = lockedCross else { return }
      let x = cross.x, y = cross.y
      let active = laserTime <= tuning.laser.active
      var layer = c
      if !touch { layer.addFilter(.shadow(color: cssColor(pink), radius: 10)) }
      var path = Path()
      for edge in [Point(x: g.bounds.left, y: y), Point(x: g.bounds.right, y: y), Point(x: x, y: g.bounds.top), Point(x: x, y: g.bounds.bottom)] {
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: edge.cg)
      }
      layer.stroke(path, with: .color(cssColor(active ? "#fff1f7" : "#ff80a9")),
                   style: StrokeStyle(lineWidth: active ? tuning.laser.width * 1.5 : 2, dash: active ? [] : [12, 10]))
    }
  )
}

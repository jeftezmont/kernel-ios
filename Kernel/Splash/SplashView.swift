import SwiftUI

/// Animated ISNOM splash (landscape): the wordmark is traced in neon, fills in, glitches once,
/// shows "AI LABS · PRESENTA", then fades to the game. Tap anywhere to skip.
struct SplashView: View {
  var onFinish: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var start = Date()
  @State private var finished = false

  /// Seconds for the full sequence (shorter with Reduce Motion).
  private var duration: Double { reduceMotion ? 1.6 : 3.4 }

  var body: some View {
    TimelineView(.animation) { timeline in
      let t = timeline.date.timeIntervalSince(start)
      Canvas(rendersAsynchronously: false) { c, size in
        drawBackground(c, size: size, t: t)
        if reduceMotion { drawCalm(c, size: size, t: t) } else { drawSequence(c, size: size, t: t) }
      }
      .onChange(of: t >= duration) { _, done in if done { finish() } }
    }
    .background(Neon.bg)
    .ignoresSafeArea()
    .contentShape(Rectangle())
    .onTapGesture { finish() }
    .accessibilityElement()
    .accessibilityLabel("ISNOM AI Labs presenta KERNEL")
    .accessibilityAddTraits(.isButton)
    .accessibilityHint("Toca para saltar")
    .statusBarHidden()
    .persistentSystemOverlays(.hidden)
  }

  private func finish() {
    guard !finished else { return }
    finished = true
    onFinish()
  }

  // MARK: - Layout

  private func logoRect(_ size: CGSize) -> CGRect {
    let w = min(size.width * 0.62, 760)
    let h = w * ISNOMLogo.size.height / ISNOMLogo.size.width
    return CGRect(x: (size.width - w) / 2, y: size.height * 0.44 - h / 2, width: w, height: h)
  }

  // MARK: - Drawing

  /// Dark field with the KERNEL grid and scanlines; the grid brightens as the logo lands.
  private func drawBackground(_ c: GraphicsContext, size: CGSize, t: Double) {
    let step: CGFloat = size.width > 1000 ? 48 : 36
    var grid = Path()
    var x: CGFloat = (size.width.truncatingRemainder(dividingBy: step)) / 2
    while x < size.width { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)); x += step }
    var y: CGFloat = (size.height.truncatingRemainder(dividingBy: step)) / 2
    while y < size.height { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)); y += step }
    let glow = 0.05 + 0.07 * ease(clamp((t - 0.9) / 0.6, 0, 1)) * (1 - fadeOut(t))
    c.stroke(grid, with: .color(Neon.cyan.opacity(glow)), lineWidth: 0.5)

    // Vignette
    let center = CGPoint(x: size.width / 2, y: size.height * 0.45)
    c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
      Gradient(colors: [.clear, Neon.bg.opacity(0.85)]),
      center: center, startRadius: size.height * 0.2, endRadius: size.width * 0.7))

    // Scanlines
    var scan = Path()
    var sy: CGFloat = 0
    while sy < size.height { scan.addRect(CGRect(x: 0, y: sy, width: size.width, height: 1)); sy += 3 }
    c.fill(scan, with: .color(.black.opacity(0.22)))
  }

  /// Full sequence: trace → fill → glitch → tagline → fade.
  private func drawSequence(_ c: GraphicsContext, size: CGSize, t: Double) {
    let rect = logoRect(size)
    let logo = ISNOMLogo.path(fitting: rect)
    let out = fadeOut(t)
    var c = c
    c.opacity = 1 - out

    // 1 · Trace the outline in neon (0.15 → 1.35 s).
    let trace = ease(clamp((t - 0.15) / 1.2, 0, 1))
    if trace > 0 {
      let line = logo.trimmedPath(from: 0, to: trace)
      var glow = c
      glow.addFilter(.blur(radius: rect.height * 0.06))
      glow.stroke(line, with: .color(Neon.cyan.opacity(0.9)), lineWidth: 3)
      c.stroke(line, with: .color(Neon.cyan), lineWidth: 1.4)
      // Spark at the pen tip while tracing.
      if trace < 1, let tip = line.currentPoint {
        let r: CGFloat = 4
        var spark = c
        spark.addFilter(.blur(radius: 6))
        spark.fill(Path(ellipseIn: CGRect(x: tip.x - r * 2, y: tip.y - r * 2, width: r * 4, height: r * 4)), with: .color(Neon.cyan))
        c.fill(Path(ellipseIn: CGRect(x: tip.x - r / 2, y: tip.y - r / 2, width: r, height: r)), with: .color(.white))
      }
    }

    // 2 · Fill in (1.1 → 1.7 s) with a soft cyan bloom behind it.
    let fill = ease(clamp((t - 1.1) / 0.6, 0, 1))
    if fill > 0 {
      var bloom = c
      bloom.opacity *= fill * 0.55
      bloom.addFilter(.blur(radius: rect.height * 0.22))
      bloom.fill(logo, with: .color(Neon.cyan), style: FillStyle(eoFill: true))
      var solid = c
      solid.opacity *= fill
      solid.fill(logo, with: .linearGradient(
        Gradient(colors: [.white, Color(hex: "#bffff7"), Neon.cyan]),
        startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)),
        style: FillStyle(eoFill: true))
    }

    // 3 · One glitch burst (1.75 → 2.05 s): RGB split and sliced offsets.
    let g = t - 1.75
    if g > 0 && g < 0.3 {
      let k = sin(g / 0.3 * .pi)
      let shift = rect.width * 0.012 * k
      var pink = c
      pink.blendMode = .plusLighter
      pink.opacity *= 0.7 * k
      pink.translateBy(x: -shift, y: 0)
      pink.fill(logo, with: .color(Neon.pink), style: FillStyle(eoFill: true))
      var lime = c
      lime.blendMode = .plusLighter
      lime.opacity *= 0.5 * k
      lime.translateBy(x: shift, y: 0)
      lime.fill(logo, with: .color(Neon.cyan), style: FillStyle(eoFill: true))
      // Sliced bands that jump sideways.
      let bands = 5
      for b in 0..<bands {
        let seed = Double(b) * 12.9898 + floor(g * 30) * 78.233
        let r = sin(seed) * 43758.5453
        let noise = r - floor(r)
        guard noise > 0.45 else { continue }
        let bandH = rect.height / CGFloat(bands)
        let band = CGRect(x: rect.minX - 40, y: rect.minY + CGFloat(b) * bandH, width: rect.width + 80, height: bandH * 0.6)
        var slice = c
        slice.clip(to: Path(band))
        slice.translateBy(x: CGFloat(noise - 0.7) * rect.width * 0.06 * k, y: 0)
        slice.fill(Path(band), with: .color(Neon.bg))
        slice.fill(logo, with: .color(.white), style: FillStyle(eoFill: true))
      }
    }

    // 4 · Tagline (1.9 → 2.6 s): "AI LABS" types in, "PRESENTA" fades.
    drawTagline(c, size: size, rect: rect, t: t)

    // Thin horizon line under the logo that sweeps open with the fill.
    let sweep = ease(clamp((t - 1.3) / 0.7, 0, 1))
    if sweep > 0 {
      let y = rect.maxY + rect.height * 0.55
      let half = rect.width * 0.5 * sweep
      var l = Path()
      l.move(to: CGPoint(x: rect.midX - half, y: y))
      l.addLine(to: CGPoint(x: rect.midX + half, y: y))
      c.stroke(l, with: .linearGradient(Gradient(colors: [.clear, Neon.cyan.opacity(0.8), .clear]),
                                         startPoint: CGPoint(x: rect.midX - half, y: y), endPoint: CGPoint(x: rect.midX + half, y: y)),
               lineWidth: 1)
    }
  }

  private func drawTagline(_ c: GraphicsContext, size: CGSize, rect: CGRect, t: Double) {
    let fontSize = max(11, min(16, rect.height * 0.16))
    let word = "AI LABS"
    let typed = Int(clamp((t - 1.9) / 0.35, 0, 1) * Double(word.count))
    guard typed > 0 else { return }
    let shown = String(word.prefix(typed)).map(String.init).joined(separator: " ")
    let y = rect.maxY + rect.height * 0.9
    c.draw(Text(shown)
            .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
            .foregroundStyle(Neon.cyan),
           at: CGPoint(x: rect.midX, y: y), anchor: .center)
    let p = ease(clamp((t - 2.25) / 0.35, 0, 1))
    if p > 0 {
      var sub = c
      sub.opacity *= p
      sub.draw(Text("P R E S E N T A")
                .font(.system(size: fontSize * 0.72, design: .monospaced))
                .foregroundStyle(Neon.dim),
               at: CGPoint(x: rect.midX, y: y + fontSize * 1.8), anchor: .center)
    }
  }

  /// Reduce Motion: the filled logo and tagline fade in and out, no tracing or glitch.
  private func drawCalm(_ c: GraphicsContext, size: CGSize, t: Double) {
    let rect = logoRect(size)
    let logo = ISNOMLogo.path(fitting: rect)
    var c = c
    c.opacity = ease(clamp(t / 0.4, 0, 1)) * (1 - clamp((t - 1.2) / 0.4, 0, 1))
    c.fill(logo, with: .color(.white), style: FillStyle(eoFill: true))
    c.draw(Text("A I   L A B S").font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Neon.cyan),
           at: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.9), anchor: .center)
  }

  // MARK: - Timing helpers

  private func fadeOut(_ t: Double) -> Double { ease(clamp((t - (duration - 0.55)) / 0.55, 0, 1)) }
  private func ease(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
}

#Preview(traits: .landscapeLeft) {
  SplashView {}
}

import SwiftUI

/// Landscape title screen (index.html #title + header + stats strip): animated title art full screen,
/// KERNEL wordmark and JUGAR on the left, numbered entries on the right, stats strip at the bottom.
struct MainMenuView: View {
  @Bindable var model: KernelModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { geo in
      let s = UIScale(size: geo.size)
      ZStack {
        // Background art (Render agent's renderTitle), still when Reduce Motion is on.
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { ctx in
          Canvas { c, size in
            renderTitle(c, size: size, time: reduceMotion ? 1.2 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000))
          }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        LinearGradient(colors: [UITone.bgDeep.opacity(0.85), UITone.bgDeep.opacity(0.15), .clear],
                       startPoint: .leading, endPoint: .trailing)
          .ignoresSafeArea()
          .allowsHitTesting(false)
        if model.crt { ScanlinesOverlay(opacity: 0.12).ignoresSafeArea() }

        VStack(spacing: 0) {
          header(s)
          HStack(alignment: .center, spacing: s.isPad ? 48 : 20) {
            hero(s, geo.size)
            Spacer(minLength: 0)
            menuEntries(s)
          }
          .frame(maxHeight: .infinity)
          statsStrip(s)
        }
        .padding(.horizontal, s.isPad ? 40 : 16)
        .padding(.top, s.isCompact ? 16 : 24)
        .padding(.bottom, s.isCompact ? 8 : 16)
      }
    }
  }

  // MARK: header (brand + sound)
  private func header(_ s: UIScale) -> some View {
    HStack(spacing: 11) {
      KernelGlyph().fill(UITone.c).frame(width: 26, height: 28)
      Text("KERNEL").font(.system(size: 22, weight: .bold).italic()).tracking(-1.5).foregroundStyle(UITone.ink)
      Rectangle().fill(Color(hex: "#35404c")).frame(width: 1, height: 20)
      Text("SISTEMA ARCADE").font(.mono(11)).tracking(1.7).foregroundStyle(Color(hex: "#92a3ae"))
      Spacer()
      // Compact pill, vertically centred on the brand row (a full-height button touched the top edge).
      Button { model.mute() } label: {
        HStack(spacing: 8) {
          Image(systemName: model.muted ? "speaker.slash" : "speaker.wave.2")
          Text(model.muted ? "SIN SONIDO" : "CON SONIDO")
        }
        .font(.mono(11, .semibold))
        .padding(.horizontal, 14)
        .frame(height: 38)
        .foregroundStyle(model.muted ? UITone.mut : UITone.ink)
        .neonGlass(Neon.cyan.opacity(0.5), in: Capsule())
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(model.muted ? "Activar sonido" : "Silenciar sonido")
    }
  }

  // MARK: wordmark + JUGAR
  private func hero(_ s: UIScale, _ size: CGSize) -> some View {
    let titleSize = min(size.height * 0.27, size.width * 0.14, 150)
    return VStack(alignment: .leading, spacing: 0) {
      Eyebrow(text: "SISTEMA DE COMBATE VECTORIAL")
      Text("KERNEL")
        .font(.system(size: titleSize, weight: .black).italic())
        .tracking(-titleSize * 0.095)
        .foregroundStyle(Color(hex: "#edf7fa"))
        .shadow(color: Color(hex: "#5cc7d4"), radius: 0, x: -2, y: 2)
        .shadow(color: Color(hex: "#983954"), radius: 0, x: 3, y: 2)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.vertical, titleSize * 0.06)
        .accessibilityAddTraits(.isHeader)
      Text("COMBATE CENITAL · LLUVIA DE BALAS")
        .font(.mono(s.isPad ? 15 : 11)).tracking(2.2).foregroundStyle(Color(hex: "#b7c7d1"))
      Button { model.dialog(.runStart) } label: {
        HStack(spacing: 12) {
          Triangle().fill(Color(hex: "#071b1c")).frame(width: 8, height: 10)
          Text("JUGAR")
        }
        .padding(.horizontal, 14)
      }
      .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: s.isPad ? 60 : 50))
      .padding(.top, s.isCompact ? 12 : 24)
      .accessibilityLabel("Jugar")
    }
  }

  // MARK: numbered entries (Tutorial, Terminal, Códice, Ajustes)
  private func menuEntries(_ s: UIScale) -> some View {
    let entries: [(String, String, String, () -> Void)] = [
      ("Tutorial", "Aprende a moverte y disparar", "graduationcap", { model.startTutorial() }),
      ("Terminal", "Desbloqueos y Vestidor", "terminal", { model.dialog(.terminal) }),
      ("Códice", "Registros, armas y power-ups", "book.closed", { model.dialog(.codice) }),
      ("Ajustes", "Controles, sonido y CRT", "slider.horizontal.3", { model.dialog(.settings, tab: .ajustes) }),
    ]
    return VStack(spacing: s.isCompact ? 6 : 10) {
      ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
        Button(action: e.3) {
          HStack(spacing: 12) {
            Text("\(i + 1)")
              .font(.mono(12, .semibold))
              .frame(width: 22, height: 22)
              .overlay(Rectangle().strokeBorder(lineWidth: 1))
              .foregroundStyle(UITone.c)
            VStack(alignment: .leading, spacing: 2) {
              Text(e.0).font(.mono(s.isPad ? 17 : 14, .bold)).foregroundStyle(UITone.ink)
              if !s.isCompact {
                Text(e.1).font(.mono(10)).foregroundStyle(UITone.mut).lineLimit(1)
              }
            }
            Spacer(minLength: 8)
            Image(systemName: e.2).font(.system(size: 15)).foregroundStyle(UITone.mut)
          }
          .padding(.horizontal, 12)
          .frame(width: s.isPad ? 320 : 240)
          .frame(minHeight: s.isCompact ? 44 : (s.isPad ? 64 : 52))
          .neonGlass(Neon.cyan.opacity(0.4), in: RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(UITone.line.opacity(0.8), lineWidth: 1))
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(e.0)
        .accessibilityHint(e.1)
      }
    }
  }

  // MARK: stats strip (MEJOR PISO / PUNTUACIÓN MÁXIMA / ARMA INICIAL)
  private func statsStrip(_ s: UIScale) -> some View {
    HStack(spacing: 0) {
      stat("MEJOR PISO") { Text(uiPad(model.best, 2)).font(.mono(s.isCompact ? 18 : 22, .medium)) }
      divider
      stat("PUNTUACIÓN MÁXIMA") { Text(uiPad(model.record, 6)).font(.mono(s.isCompact ? 18 : 22, .medium)) }
      divider
      stat("ARMA INICIAL") {
        HStack(spacing: 8) {
          ItemIconView(id: weapons[model.startingWeapon], color: UITone.c, size: 22)
          Text(weapons[model.startingWeapon]).font(.mono(s.isCompact ? 13 : 16, .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
      }
      divider
      stat("FRAGMENTOS") { Text("\(model.progression.fragments) ◆").font(.mono(s.isCompact ? 16 : 20, .medium)).foregroundStyle(Neon.lime) }
    }
    // The dividers are height-flexible; without this the strip grows to fill the screen on iPad.
    .fixedSize(horizontal: false, vertical: true)
    .foregroundStyle(UITone.ink)
    .padding(.vertical, s.isCompact ? 8 : 14)
    .background(UITone.statsBg.opacity(0.92))
    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(UITone.statsEdge, lineWidth: 1))
    .clipShape(RoundedRectangle(cornerRadius: 4))
  }

  private var divider: some View { Rectangle().fill(Color(hex: "#2b3641")).frame(width: 1).padding(.vertical, -4) }

  private func stat<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.mono(10)).tracking(1.7).foregroundStyle(UITone.label).lineLimit(1).minimumScaleFactor(0.7)
      value()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .accessibilityElement(children: .combine)
  }
}

/// The KERNEL "K" mark from the header SVG (viewBox 0 0 36 32).
/// The KERNEL "K" from the app icon (Icon Composer layer 02-k.svg), fitted to the frame keeping its
/// proportions.
struct KernelGlyph: Shape {
  private static let data = "M286.903 368.406 L286.903 721.098 A43.689 43.689 0 0 0 330.594 764.79 L386.268 764.79 A42.877 42.877 0 0 0 429.145 721.912 L429.145 523.982 L595.799 749.952 A36.515 36.515 0 0 0 625.18 764.79 L716.294 764.79 A32.803 32.803 0 0 0 749.097 731.987 L749.097 658.224 A29.448 29.448 0 0 0 734.036 632.522 L462.4 480.35 L725.33 480.35 A23.765 23.765 0 0 0 749.097 456.585 L749.097 299.558 A32.351 32.351 0 0 0 716.746 267.209 L625.562 267.209 A34.873 34.873 0 0 0 602.132 276.25 L403.34 456.501 L342.027 353.27 A29.64 29.64 0 0 0 286.903 368.406 Z"
  private static let base: Path = SVGPath.parse(data)

  func path(in r: CGRect) -> Path {
    let b = Self.base.boundingRect
    let s = min(r.width / b.width, r.height / b.height)
    let w = b.width * s, h = b.height * s
    return Self.base.applying(
      CGAffineTransform(translationX: r.midX - w / 2, y: r.midY - h / 2)
        .scaledBy(x: s, y: s)
        .translatedBy(x: -b.minX, y: -b.minY))
  }
}

struct Triangle: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
    p.closeSubpath()
    return p
  }
}

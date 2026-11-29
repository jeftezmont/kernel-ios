import SwiftUI

// UI theme for the KERNEL port: the web's dark neon look (src/style.css, src/mobile.css).
// Brand colours come from Shared/Core.swift (`Neon`); these are the extra UI tokens.

enum UITone {
  static let c = Color(hex: "#53f8ed")        // --c (primary accent in the DOM)
  static let mut = Color(hex: "#91a0ad")      // --mut
  static let cyanHot = Color(hex: "#00f0ff")  // --cyan
  static let pinkHot = Color(hex: "#ff347b")  // --pink
  static let ink = Color(hex: "#ebf0f4")      // --ink
  static let line = Color(hex: "#34505c")     // --line
  static let panel2 = Color(hex: "#0b131b")   // --panel-2
  static let card = Color(hex: "#0e1720")
  static let cardEdge = Color(hex: "#3a5661")
  static let bar = Color(hex: "#0a121b")
  static let rule = Color(hex: "#233540")
  static let tabEdge = Color(hex: "#2c3e48")
  static let tabText = Color(hex: "#9fb2bc")
  static let body = Color(hex: "#b6c6cf")
  static let statsBg = Color(hex: "#0c1118")
  static let statsEdge = Color(hex: "#28343f")
  static let label = Color(hex: "#90a1ae")
  static let heatWarm = Color(hex: "#ffc456")
  static let heatCool = Color(hex: "#79dfff")
  static let heatHot = Color(hex: "#ff537f")
  static let heartLit = Color(hex: "#ff4a7d")
  static let heartEmpty = Color(hex: "#4f3247")
  static let shield = Color(hex: "#ffcf5c")
  static let bgDeep = Color(hex: "#05070b")
  static let pageBg = Color(hex: "#070a0f")
}

/// IBM Plex Mono stands in as the system monospaced design.
extension Font {
  static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
    let f = Font.system(size: size, weight: weight, design: .monospaced)
    return italic ? f.italic() : f
  }
}

/// iPad gets larger touch targets and type; iPhone stays compact.
struct UIScale {
  let size: CGSize
  var isPad: Bool { min(size.width, size.height) >= 700 }
  var isCompact: Bool { size.height < 400 }
  /// General multiplier for HUD and controls.
  var k: CGFloat { isPad ? 1.3 : (isCompact ? 0.92 : 1) }
  var target: CGFloat { isPad ? 56 : 44 }
}

// MARK: - Backgrounds

/// Grid + scanlines like the web's `.viewport` and `.scan`.
struct GridBackground: View {
  var spacing: CGFloat = 44
  var body: some View {
    Canvas { c, size in
      var grid = Path()
      var x: CGFloat = 0
      while x <= size.width { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)); x += spacing }
      var y: CGFloat = 0
      while y <= size.height { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)); y += spacing }
      c.stroke(grid, with: .color(Neon.cyan.opacity(0.06)), lineWidth: 1)
    }
    .allowsHitTesting(false)
  }
}

struct ScanlinesOverlay: View {
  var opacity: Double = 0.16
  var body: some View {
    Canvas { c, size in
      var y: CGFloat = 0
      var p = Path()
      while y < size.height { p.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)); y += 3 }
      c.fill(p, with: .color(.black.opacity(opacity)))
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

// MARK: - Buttons

enum NeonButtonKind { case primary, normal, quiet, danger, lime }

struct NeonButtonStyle: ButtonStyle {
  var kind: NeonButtonKind = .normal
  var minHeight: CGFloat = 50
  var fullWidth = false
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    let pressed = configuration.isPressed
    return configuration.label
      .font(.mono(13, kind == .primary ? .heavy : .semibold))
      .tracking(1.1)
      .foregroundStyle(fg)
      .padding(.horizontal, kind == .quiet ? 4 : 16)
      .frame(minHeight: minHeight)
      .frame(maxWidth: fullWidth ? .infinity : nil)
      .modifier(NeonButtonSurface(kind: kind, pressed: pressed, fill: bg(pressed), edge: edge))
      .shadow(color: kind == .primary ? Neon.cyan.opacity(0.15) : .clear, radius: 12)
      .opacity(enabled ? 1 : 0.4)
      .contentShape(Rectangle())
  }

  private var fg: Color {
    switch kind {
    case .primary: return Color(hex: "#051718")
    case .quiet: return Color(hex: "#b4c0cd")
    case .danger: return Neon.pink
    case .lime: return Color(hex: "#d5e6c4")
    case .normal: return UITone.ink
    }
  }
  private func bg(_ pressed: Bool) -> Color {
    switch kind {
    case .primary: return pressed ? Color(hex: "#a5fff8") : UITone.c
    case .quiet: return .clear
    case .lime: return Color(hex: "#111b0e")
    default: return pressed ? Color(hex: "#13222c") : Color(hex: "#0a121b")
    }
  }
  private var edge: Color {
    switch kind {
    case .danger: return Neon.pink.opacity(0.7)
    case .lime: return Color(hex: "#3a5530")
    default: return UITone.line
    }
  }
}

/// Fires on touch-down (the web binds SALTO / PEM / power-up to pointerdown, not click).
struct TouchDownButton<Label: View>: View {
  let action: () -> Void
  @ViewBuilder let label: (Bool) -> Label
  @GestureState private var pressed = false
  @State private var fired = false

  var body: some View {
    label(pressed)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .updating($pressed) { _, s, _ in s = true }
          .onChanged { _ in if !fired { fired = true; action() } }
          .onEnded { _ in fired = false }
      )
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { action() }
  }
}

// MARK: - Menu shell (Prompt 33): top bar with title or numbered tabs + X

struct ShellTab: Identifiable, Equatable {
  let id: String
  let label: String
  var count: Int? = nil
}

struct MenuShell<Content: View, Trailing: View>: View {
  var title: String
  var tabs: [ShellTab] = []
  var current: String = ""
  var onTab: (String) -> Void = { _ in }
  var onClose: (() -> Void)?
  @ViewBuilder var trailing: () -> Trailing
  @ViewBuilder var content: () -> Content

  var body: some View {
    // Mobile sheet: a centred card over the dimmed game / menu, title or tabs centred in its bar,
    // a round X on the right. It keeps a margin from every edge, so it never sits under the
    // Dynamic Island or the rounded corners.
    GeometryReader { geo in
      let compact = geo.size.height < 500
      VStack(spacing: 0) {
        header(compact)
        content()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(width: min(geo.size.width - 24, 820))
      // Same margin above and below: measured on the whole screen (the home-indicator inset
      // at the bottom used to push the sheet up).
      .frame(height: geo.size.height - (compact ? 24 : 64))
      .background(UITone.bgDeep)
      .clipShape(RoundedRectangle(cornerRadius: UIRadius.sheet, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: UIRadius.sheet, style: .continuous).strokeBorder(UITone.line, lineWidth: 1))
      .shadow(color: .black.opacity(0.55), radius: 28, y: 8)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .ignoresSafeArea(.container, edges: .vertical)
  }

  private func header(_ compact: Bool) -> some View {
    ZStack {
      if tabs.isEmpty {
        Text(title)
          .font(.mono(compact ? 15 : 18, .bold))
          .tracking(0.4)
          .foregroundStyle(UITone.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
          .padding(.horizontal, 60)
          .accessibilityAddTraits(.isHeader)
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 4) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { i, tab in
              TabChip(index: i + 1, label: tab.label, on: tab.id == current, count: tab.count) { onTab(tab.id) }
            }
          }
          .padding(4)
          .neonGlass(in: Capsule(), interactive: false)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 60)
      }
      HStack(spacing: 8) {
        Spacer(minLength: 0)
        trailing()
        if let onClose {
          Button(action: onClose) {
            Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 40, height: 40)
          }
          .buttonStyle(CloseButtonStyle())
          .accessibilityLabel("Cerrar")
        }
      }
    }
    .padding(.horizontal, 12)
    .frame(minHeight: compact ? 54 : 64)
    .background(UITone.bar)
    .overlay(alignment: .bottom) { Rectangle().fill(UITone.rule).frame(height: 1) }
  }
}

/// Corner radii for the mobile menus.
enum UIRadius {
  static let sheet: CGFloat = 22
  static let control: CGFloat = 12
}

extension MenuShell where Trailing == EmptyView {
  init(title: String, tabs: [ShellTab] = [], current: String = "", onTab: @escaping (String) -> Void = { _ in },
       onClose: (() -> Void)?, @ViewBuilder content: @escaping () -> Content) {
    self.title = title; self.tabs = tabs; self.current = current; self.onTab = onTab; self.onClose = onClose
    self.trailing = { EmptyView() }; self.content = content
  }
}

struct CloseButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(configuration.isPressed ? UITone.pinkHot : UITone.ink)
      .neonGlass(in: Circle())
      .contentShape(Circle())
  }
}

struct TabChip: View {
  let index: Int
  let label: String
  let on: Bool
  var count: Int? = nil
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Text("\(index)")
          .font(.mono(11, .bold))
          .frame(width: 20, height: 20)
          .background(Circle().fill(on ? Color(hex: "#051718").opacity(0.18) : .clear))
          .overlay(Circle().strokeBorder(lineWidth: 1).opacity(on ? 0 : 0.6))
        Text(label).font(.mono(13, .semibold)).lineLimit(1)
        if let count { Text("\(count)").font(.mono(10)).opacity(0.7) }
      }
      .padding(.horizontal, 14)
      .frame(minHeight: 40)
      .foregroundStyle(on ? Color(hex: "#051718") : UITone.tabText)
      .background(Capsule().fill(on ? Neon.cyan : .clear))
      .contentShape(Capsule())
      .animation(.easeOut(duration: 0.15), value: on)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
    .accessibilityAddTraits(on ? [.isSelected] : [])
  }
}

/// A toggle row styled like the web's `label.selector` with a checkbox.
struct NeonToggleRow: View {
  let label: String
  @Binding var isOn: Bool
  var body: some View {
    Button { isOn.toggle() } label: {
      HStack(spacing: 12) {
        ZStack {
          Rectangle().strokeBorder(isOn ? UITone.c : UITone.line, lineWidth: 1)
          if isOn { Rectangle().fill(UITone.c).padding(5) }
        }
        .frame(width: 22, height: 22)
        Text(label).font(.mono(14)).foregroundStyle(UITone.ink)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .frame(minHeight: 52)
      .background(UITone.panel2)
      .clipShape(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(UITone.rule, lineWidth: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
    .accessibilityValue(isOn ? "Activado" : "Desactivado")
  }
}

/// Segmented choice row (stands in for the web's <select>).
struct NeonChoiceRow<ID: Hashable>: View {
  let label: String
  let options: [(id: ID, title: String)]
  @Binding var selection: ID
  var body: some View {
    // Mobile segmented control: label centred above, options as equal-width segments inside a
    // rounded track (scrolls sideways only when there are many, e.g. several unlocked weapons).
    VStack(alignment: .center, spacing: 8) {
      Text(label.uppercased()).font(.mono(10, .semibold)).tracking(1.7).foregroundStyle(UITone.label)
      if options.count <= 4 {
        HStack(spacing: 4) { ForEach(options, id: \.id) { segment($0) } }
          .padding(4)
          .neonGlass(in: RoundedRectangle(cornerRadius: UIRadius.control + 4, style: .continuous), interactive: false)
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 4) { ForEach(options, id: \.id) { segment($0, fixed: true) } }
            .padding(4)
        }
        .neonGlass(in: RoundedRectangle(cornerRadius: UIRadius.control + 4, style: .continuous), interactive: false)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func segment(_ option: (id: ID, title: String), fixed: Bool = false) -> some View {
    let on = option.id == selection
    return Button { selection = option.id } label: {
      Text(option.title)
        .font(.mono(13, on ? .bold : .medium))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 12)
        .frame(maxWidth: fixed ? nil : .infinity, minHeight: 44)
        .foregroundStyle(on ? Neon.cyan : UITone.ink)
        // Selected: tint + cyan outline. Solid cyan is reserved for the primary action (JUGAR).
        .background(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).fill(on ? Neon.cyan.opacity(0.14) : .clear))
        .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(on ? Neon.cyan : .clear, lineWidth: 1.5))
        .contentShape(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
        .animation(.easeOut(duration: 0.15), value: on)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(on ? [.isSelected] : [])
  }
}

/// "eyebrow" line: ── TEXT
struct Eyebrow: View {
  let text: String
  var color: Color = UITone.c
  var body: some View {
    HStack(spacing: 10) {
      Rectangle().fill(color).frame(width: 28, height: 2)
      Text(text).font(.mono(12, .semibold)).tracking(1.7).foregroundStyle(color)
    }
  }
}

/// Pixel heart / shield from the web HUD (`.heart`, `.shield` clip-paths).
struct PixelHeart: Shape {
  func path(in r: CGRect) -> Path {
    let pts: [(CGFloat, CGFloat)] = [
      (0, 18), (14, 18), (14, 4), (40, 4), (40, 18), (58, 18), (58, 4), (86, 4), (86, 18), (100, 18),
      (100, 53), (86, 53), (86, 68), (71, 68), (71, 82), (57, 82), (57, 96), (43, 96), (43, 82),
      (29, 82), (29, 68), (14, 68), (14, 53), (0, 53),
    ]
    var p = Path()
    for (i, q) in pts.enumerated() {
      let pt = CGPoint(x: r.minX + q.0 / 100 * r.width, y: r.minY + q.1 / 100 * r.height)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
  }
}

struct PixelShield: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    let pts: [(CGFloat, CGFloat)] = [(5, 8), (95, 8), (88, 65), (50, 98), (12, 65)]
    for (i, q) in pts.enumerated() {
      let pt = CGPoint(x: r.minX + q.0 / 100 * r.width, y: r.minY + q.1 / 100 * r.height)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
  }
}

struct HeartIcon: View {
  var empty = false
  var size: CGFloat = 20
  var body: some View {
    PixelHeart()
      .fill(empty
            ? AnyShapeStyle(UITone.heartEmpty)
            : AnyShapeStyle(LinearGradient(stops: [
                .init(color: Color(hex: "#ffa7c3"), location: 0), .init(color: Color(hex: "#ffa7c3"), location: 0.24),
                .init(color: Color(hex: "#ff4a7d"), location: 0.24), .init(color: Color(hex: "#ff4a7d"), location: 0.72),
                .init(color: Color(hex: "#c62f61"), location: 0.72), .init(color: Color(hex: "#c62f61"), location: 1),
              ], startPoint: .top, endPoint: .bottom)))
      .frame(width: size, height: size)
  }
}

struct ShieldIcon: View {
  var size: CGFloat = 20
  var body: some View {
    PixelShield()
      .fill(LinearGradient(stops: [
        .init(color: Color(hex: "#ffe59a"), location: 0), .init(color: Color(hex: "#ffe59a"), location: 0.5),
        .init(color: Color(hex: "#ffa931"), location: 0.5), .init(color: Color(hex: "#ffa931"), location: 1),
      ], startPoint: .leading, endPoint: .trailing))
      .frame(width: size, height: size)
  }
}

/// JS `String(n).padStart(width, "0")` for numbers shown in the HUD.
func uiPad(_ value: Int, _ width: Int) -> String {
  let s = String(value)
  return s.count >= width ? s : String(repeating: "0", count: width - s.count) + s
}

extension View {
  /// Mobile panels and controls: clip to a rounded rectangle and stroke its edge.
  func roundedEdge<S: ShapeStyle>(_ style: S, lineWidth: CGFloat = 1, radius: CGFloat = UIRadius.control) -> some View {
    clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(style, lineWidth: lineWidth))
  }
}

/// Rounded group that stacks `SwitchRow`s like an iOS settings list.
struct SettingsGroup<Content: View>: View {
  @ViewBuilder var content: () -> Content
  var body: some View {
    VStack(spacing: 0) { content() }
      .neonGlass(in: RoundedRectangle(cornerRadius: UIRadius.control + 4, style: .continuous), interactive: false)
  }
}

/// One setting: label (and an optional hint) on the left, a neon switch on the right; the whole
/// row is the tap target.
struct SwitchRow: View {
  let label: String
  var detail: String? = nil
  @Binding var isOn: Bool
  var last = false
  var body: some View {
    Button { withAnimation(.easeOut(duration: 0.15)) { isOn.toggle() } } label: {
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 3) {
          Text(label).font(.mono(14, .semibold)).foregroundStyle(UITone.ink)
          if let detail { Text(detail).font(.mono(11)).foregroundStyle(UITone.mut) }
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 8)
        NeonSwitch(on: isOn)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: detail == nil ? 50 : 58)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .overlay(alignment: .bottom) {
      if !last { Rectangle().fill(UITone.rule).frame(height: 1).padding(.leading, 16) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(isOn ? "Activado" : "Desactivado")
    .accessibilityAddTraits(.isButton)
  }
}

struct NeonSwitch: View {
  let on: Bool
  var body: some View {
    ZStack(alignment: on ? .trailing : .leading) {
      Capsule().fill(on ? Neon.cyan.opacity(0.9) : Color(hex: "#1b2731"))
      Circle().fill(on ? Color(hex: "#051718") : Color(hex: "#8da0ab")).padding(3)
    }
    .frame(width: 50, height: 30)
    .overlay(Capsule().strokeBorder(on ? Neon.cyan : UITone.line, lineWidth: 1))
  }
}

// MARK: - Liquid Glass (iOS 26+): Apple's glass material with a faint neon tint. Neon edges and
// glows stay on top so the controls keep KERNEL's look; the glass lets the game show through.

extension View {
  /// Liquid Glass in `shape`, tinted with a little of `tint`; `interactive` makes it react to touch.
  func neonGlass<S: Shape>(_ tint: Color? = nil, strength: Double = 0.22, in shape: S, interactive: Bool = true) -> some View {
    glassEffect(Glass.regular.tint(tint?.opacity(strength)).interactive(interactive), in: shape)
  }
}

/// Surface of `NeonButtonStyle`: the primary action stays solid cyan (the one obvious button on a
/// screen); every other button is Liquid Glass with a neon edge.
struct NeonButtonSurface: ViewModifier {
  let kind: NeonButtonKind
  let pressed: Bool
  let fill: Color
  let edge: Color
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous)
    if kind == .primary {
      content
        .background(shape.fill(fill))
        .clipShape(shape)
        .scaleEffect(pressed ? 0.98 : 1)
    } else if kind == .quiet {
      content.contentShape(shape)
    } else {
      content
        .neonGlass(tint, in: shape)
        .overlay(shape.strokeBorder(edge.opacity(0.7), lineWidth: 1))
    }
  }
  private var tint: Color? {
    switch kind {
    case .danger: return Neon.pink
    case .lime: return Neon.lime
    default: return Neon.cyan.opacity(0.5)
    }
  }
}

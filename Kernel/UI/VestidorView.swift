import SwiftUI

// Port of src/render/vestidor.ts, touch layout: numbered tabs Casco / Chamarra / Módulo / Color /
// Skins, the piece list on the left, the animated pilot (Render's drawPilot) in the middle,
// status + buy / equip on the right. Fragments (◆ FRAG) pay for pieces.

struct VestidorView: View {
  @Bindable var model: KernelModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var view = "casco"
  @State private var selected = cosmeticLoadout(nil).casco
  @State private var notice = ""

  private let views: [(String, String)] = [("casco", "Casco"), ("chamarra", "Chamarra"), ("modulo", "Módulo"), ("color", "Color"), ("skins", "Skins")]

  var body: some View {
    let _ = model.revision
    let save = model.progression
    let item = COSMETIC_BY_ID[selected] ?? COSMETICS[0]
    MenuShell(title: "Vestidor", tabs: views.map { ShellTab(id: $0.0, label: $0.1) }, current: view,
              onTab: openView, onClose: { model.back() }, trailing: {
      Text("◆ \(save.fragments) FRAG").font(.mono(12, .bold)).foregroundStyle(Neon.lime)
        .accessibilityLabel("\(save.fragments) fragmentos")
    }) {
      HStack(alignment: .top, spacing: 12) {
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: view == "color" ? 120 : 200), spacing: 6)], spacing: 6) {
            ForEach(pieces, id: \.id) { piece in chip(piece, save) }
          }
        }
        .frame(maxWidth: .infinity)
        VStack(spacing: 10) {
          preview(item, save)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GridBackground(spacing: 22).opacity(0.8))
            .overlay(Rectangle().strokeBorder(UITone.rule, lineWidth: 1))
          Text(item.layer == .skin ? weapons[item.weapon ?? 0] : item.name).font(.mono(13, .bold)).foregroundStyle(UITone.ink)
          footer(item, save)
        }
        .frame(maxWidth: .infinity)
      }
      .padding(12)
    }
    .onAppear { openView(view) }
  }

  private var pieces: [Cosmetic] {
    switch view {
    case "color": return NEON_COLORS
    case "skins": return COSMETICS.filter { $0.layer == .skin }
    default: return COSMETICS.filter { $0.layer.rawValue == view }
    }
  }

  private func openView(_ v: String) {
    view = v
    notice = ""
    let l = cosmeticLoadout(model.progression)
    switch v {
    case "casco": selected = l.casco
    case "chamarra": selected = l.chamarra
    case "modulo": selected = l.modulo
    case "color": selected = l.color
    default: selected = l.skin ?? "disco-prisma"
    }
  }

  private func chip(_ piece: Cosmetic, _ save: Save) -> some View {
    let owned = ownedCosmetic(save, piece)
    let on = piece.id == selected
    let condition = owned ? (piece.price == 0 ? "Gratis" : "Disponible") : piece.price.map { "\($0) FRAG" } ?? piece.source
    let rarityColor: Color = piece.rarity == .legendaria ? Neon.amber : piece.rarity == .rara ? Color(hex: "#bc72ff") : UITone.mut
    return Button { selected = piece.id; notice = "" } label: {
      HStack(spacing: 10) {
        if let hex = piece.hex {
          Circle().fill(Color(hex: hex)).frame(width: 22, height: 22).shadow(color: Color(hex: hex), radius: 4)
        } else {
          Canvas { c, size in
            var g = c
            g.translateBy(x: size.width / 2, y: size.height / 2)
            g.scaleBy(x: 0.7, y: 0.7)
            var l = cosmeticLoadout(nil)
            switch piece.layer {
            case .casco: l.casco = piece.id
            case .chamarra: l.chamarra = piece.id
            case .modulo: l.modulo = piece.id
            default: break
            }
            if piece.layer == .skin {
              g.scaleBy(x: 0.8, y: 0.8)
              drawWeaponInHand(g, piece.weapon ?? 0, 0.6, false, piece.id)
            } else {
              drawPilot(g, loadout: l, options: PilotOptions(heat: 45, time: 1, trail: false))
            }
          }
          .frame(width: 48, height: 38)
        }
        VStack(alignment: .leading, spacing: 1) {
          Text(piece.name).font(.mono(12, .bold)).foregroundStyle(owned ? UITone.ink : UITone.mut).lineLimit(1)
          Text(piece.rarity.rawValue).font(.mono(9)).foregroundStyle(rarityColor)
          Text(condition).font(.mono(9)).foregroundStyle(UITone.mut).lineLimit(2)
        }
        Spacer(minLength: 0)
        if !owned { Image(systemName: "lock").font(.system(size: 11)).foregroundStyle(UITone.mut) }
      }
      .padding(.horizontal, 8)
      .frame(minHeight: 56)
      .background(on ? Neon.cyan.opacity(0.08) : UITone.panel2)
      .overlay(Rectangle().strokeBorder(on ? Neon.cyan : UITone.rule, lineWidth: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(piece.name), \(condition)")
    .accessibilityAddTraits(on ? [.isSelected] : [])
  }

  private func preview(_ item: Cosmetic, _ save: Save) -> some View {
    TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { ctx in
      let time = reduceMotion ? 0.65 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
      Canvas { c, size in
        var l = cosmeticLoadout(save)
        switch item.layer {
        case .casco: l.casco = item.id
        case .chamarra: l.chamarra = item.id
        case .modulo: l.modulo = item.id
        case .color: l.color = item.id
        case .skin: l.skin = item.id
        }
        var g = c
        g.translateBy(x: size.width / 2, y: size.height * 0.5)
        let k = min(size.width, size.height) / 90
        if item.layer == .skin {
          g.scaleBy(x: k * 0.9, y: k * 0.9)
          drawWeaponInHand(g, item.weapon ?? 0, time, false, item.id)
        } else {
          g.scaleBy(x: k, y: k * 0.86)
          g.rotate(by: .radians(time * TAU / 10 - 0.55))
          drawPilot(g, loadout: l, options: PilotOptions(heat: 50 + 50 * sin(time), time: time, moving: true))
        }
      }
    }
    .accessibilityLabel("Vista previa de \(item.name)")
  }

  private func footer(_ item: Cosmetic, _ save: Save) -> some View {
    let owned = ownedCosmetic(save, item)
    let loadout = cosmeticLoadout(save)
    let equippedId: String? = {
      switch item.layer {
      case .casco: return loadout.casco
      case .chamarra: return loadout.chamarra
      case .modulo: return loadout.modulo
      case .color: return loadout.color
      case .skin: return loadout.skin
      }
    }()
    let equipped = equippedId == item.id
    let afford = item.price.map { save.fragments >= $0 } ?? false
    let status = !notice.isEmpty ? notice : equipped ? "Equipado" : owned ? "Disponible"
      : (item.price.map { !afford ? "Te faltan \($0 - save.fragments) FRAG" : nil } ?? nil) ?? item.source
    let action = owned ? (equipped && item.layer == .skin ? "Quitar skin" : "Equipar")
      : item.price.map { "Comprar · \($0) FRAG" } ?? "Equipar"
    return VStack(spacing: 6) {
      Text(status).font(.mono(11)).foregroundStyle(equipped ? Neon.lime : UITone.body)
        .multilineTextAlignment(.center).accessibilityAddTraits(.updatesFrequently)
      Button(action) { confirm(item) }
        .buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48, fullWidth: true))
        .disabled((!owned && !afford) || (equipped && item.layer != .skin))
    }
  }

  private func confirm(_ item: Cosmetic) {
    let save = model.progression
    notice = ""
    if !ownedCosmetic(save, item) {
      if buyCosmetic(save, item) { notice = COSMETIC_TOAST }
    } else if equipCosmetic(save, item) {
      notice = save.equipped[item.layer.rawValue] != nil ? "Equipado" : "Skin retirada"
    }
    if !notice.isEmpty {
      writeSave(save)
      model.synth.start()
      model.synth.play("pickup")
    }
    model.revision += 1
  }
}

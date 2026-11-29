import SwiftUI

// Port of src/render/ripperdoc.ts (touch landscape: list and detail side by side) and
// main.ts shopPurchase(). Tabs: 1 Stock, 2 Taller, 3 Equipo.

private struct ShopChoice: Identifiable {
  let id: String          // option id (mod id or weapon index as text)
  let name: String
  let detail: [String]
}

private enum Purchase {
  case ok, insufficient, unavailable
  case choice(title: String, options: [ShopChoice])
}

struct RipperdocView: View {
  @Bindable var model: KernelModel
  @State private var tab = "stock"
  @State private var selected: ShopId?
  @State private var outcome: (id: ShopId, status: Purchase)?
  @State private var choice: (purchase: ShopId, title: String, options: [ShopChoice])?
  @State private var inspected: Int?

  var body: some View {
    let _ = model.revision
    if let g = model.game {
      let state = UIBridge.shopState(g)
      let offers = shopOffers(state)
      let groupOffers = offers.filter { group($0.id) == tab }
      let current = offers.first { $0.id == selected } ?? groupOffers.first ?? offers.first
      ZStack {
        MenuShell(title: "Ripperdoc",
                  tabs: [ShellTab(id: "stock", label: "Stock"), ShellTab(id: "taller", label: "Taller"), ShellTab(id: "equipo", label: "Equipo")],
                  current: tab, onTab: openTab, onClose: { model.close() }, trailing: { vitals(state) }) {
          VStack(spacing: 8) {
            loadout(state)
            if tab == "equipo" {
              equipo(state)
            } else {
              HStack(alignment: .top, spacing: 12) {
                ScrollView {
                  VStack(spacing: 6) {
                    ForEach(groupOffers, id: \.id) { offer in card(offer, state, selected: offer.id == current?.id) }
                  }
                }
                .frame(maxWidth: .infinity)
                if let current { detail(current, state, g).frame(maxWidth: .infinity) }
              }
            }
            HStack {
              Text(ripperdocLine(g)).font(.mono(11).italic()).foregroundStyle(Color(hex: "#ffe0bf")).lineLimit(1)
              Spacer()
              let price = shopRerollPrice(state)
              Button(state.freeReroll ? "Renovar stock gratis" : "Renovar stock · \(price) CR") {
                if g.rerollShop() { outcome = nil; model.revision += 1 }
              }
              .buttonStyle(NeonButtonStyle(minHeight: 44))
              .disabled(state.credits < price)
            }
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
        }
        if let choice { choiceBox(choice, g) }
      }
    }
  }

  private func group(_ id: ShopId) -> String {
    if case .stock = id { return "stock" }
    return "taller"
  }

  private func openTab(_ t: String) {
    tab = t
    outcome = nil
    selected = nil
    if t == "equipo", let g = model.game, inspected == nil { inspected = g.mods.sorted().first }
  }

  private func ripperdocLine(_ g: Game) -> String {
    switch outcome?.status {
    case .ok?: return "Instalado. Vuelve cuando quieras, choomba."
    case .insufficient?: return "CR insuficientes"
    case .unavailable?: return "No disponible"
    default: return "¿Qué te instalo hoy, choomba?"
    }
  }

  // MARK: header

  private func vitals(_ s: ShopState) -> some View {
    HStack(spacing: 10) {
      Text("\(s.credits) CR").font(.mono(13, .bold)).foregroundStyle(Neon.amber).accessibilityLabel("\(s.credits) créditos")
      Text("♥ \(s.hp)/\(s.maxHp)").font(.mono(12)).foregroundStyle(Neon.pink).accessibilityLabel("\(s.hp) de \(s.maxHp) corazones")
      Text("\(Int(ceil(s.heat))) °C").font(.mono(12)).foregroundStyle(UITone.heatWarm)
    }
  }

  private func loadout(_ s: ShopState) -> some View {
    HStack(spacing: 8) {
      ItemIconView(id: weapons[s.weapon], color: UITone.c, size: 22)
      Text(weapons[s.weapon]).font(.mono(12)).foregroundStyle(UITone.ink)
      Text(markName(s.mk)).font(.mono(12, .bold)).foregroundStyle(UITone.c)
      Spacer()
      ForEach(s.mods.sorted(), id: \.self) { m in
        Button { tab = "equipo"; inspected = m } label: {
          ItemIconView(id: implants[m], color: Neon.lime, size: 22).frame(width: 36, height: 36)
            .overlay(Rectangle().strokeBorder(inspected == m && tab == "equipo" ? Neon.lime : UITone.rule, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(implants[m])
      }
    }
  }

  // MARK: list + detail

  private func rarityColor(_ r: Rarity) -> Color {
    switch r {
    case .común: return UITone.c
    case .raro: return Color(hex: "#bc72ff")
    case .legendario: return Neon.amber
    }
  }

  private func card(_ offer: ShopOffer, _ s: ShopState, selected on: Bool) -> some View {
    let poor = offer.status == nil && s.credits < offer.price
    return Button {
      if selected == offer.id { buy(offer.id) } else { selected = offer.id; outcome = nil }
    } label: {
      HStack(spacing: 10) {
        ShopIcon(name: offer.icon, color: rarityColor(offer.rarity))
        VStack(alignment: .leading, spacing: 2) {
          Text(offer.name).font(.mono(13, .bold)).foregroundStyle(UITone.ink).lineLimit(1)
          Text(offer.stats.first ?? "").font(.mono(10)).foregroundStyle(UITone.mut).lineLimit(1)
        }
        Spacer(minLength: 4)
        VStack(alignment: .trailing, spacing: 2) {
          Text("\(offer.price) CR").font(.mono(12, .bold)).foregroundStyle(poor ? Neon.pink : Neon.amber)
          if let st = offer.status { Text(st.rawValue).font(.mono(9, .semibold)).foregroundStyle(UITone.mut) }
          else { Text(offer.rarity.rawValue).font(.mono(9)).foregroundStyle(rarityColor(offer.rarity)) }
        }
      }
      .padding(.horizontal, 10)
      .frame(minHeight: 56)
      .background(on ? Color(hex: "#1b1622") : UITone.panel2)
      .overlay(Rectangle().strokeBorder(on ? Color(hex: "#ffaa62") : UITone.rule, lineWidth: 1))
      .opacity(offer.status != nil ? 0.55 : 1)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(offer.name), \(offer.price) créditos")
    .accessibilityHint(on ? "Toca de nuevo para instalar" : "Toca para ver detalles")
  }

  private func detail(_ item: ShopOffer, _ s: ShopState, _ g: Game) -> some View {
    let feedback = outcome?.id == item.id ? outcome?.status : nil
    return ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          ShopIcon(name: item.icon, color: rarityColor(item.rarity))
          VStack(alignment: .leading) {
            Text(item.name).font(.mono(16, .bold)).foregroundStyle(UITone.ink)
            Text(item.rarity.rawValue).font(.mono(10)).foregroundStyle(rarityColor(item.rarity))
          }
        }
        Text(item.flavor).font(.mono(11).italic()).foregroundStyle(UITone.mut).fixedSize(horizontal: false, vertical: true)
        Text("ESTADÍSTICAS").font(.mono(10, .semibold)).tracking(1.4).foregroundStyle(UITone.label)
        ForEach(item.stats, id: \.self) { line in
          Text("· " + line).font(.mono(11)).foregroundStyle(UITone.body).fixedSize(horizontal: false, vertical: true)
        }
        ForEach(Array((item.comparisons ?? []).enumerated()), id: \.offset) { _, row in
          let amount = statNumber(row.after - row.before)
          let delta = row.after > row.before ? "+" + amount : amount
          HStack {
            Text(row.label).font(.mono(10)).foregroundStyle(UITone.mut)
            Spacer()
            Text("\(statNumber(row.before))\(row.unit) → \(statNumber(row.after))\(row.unit)").font(.mono(10)).foregroundStyle(UITone.ink)
            Text("(\(delta)\(row.unit))").font(.mono(10, .bold))
              .foregroundStyle(amount == "0" ? UITone.mut : row.better ? Neon.lime : Neon.pink)
          }
        }
        if let st = item.status {
          Text(st.rawValue).font(.mono(13, .bold)).foregroundStyle(UITone.mut).frame(maxWidth: .infinity, minHeight: 48)
            .overlay(Rectangle().strokeBorder(UITone.rule, lineWidth: 1))
        } else {
          Button { buy(item.id) } label: {
            HStack { Text("Instalar"); Spacer(); Text("\(item.price) CR") }
          }
          .buttonStyle(NeonButtonStyle(kind: s.credits < item.price ? .normal : .primary, minHeight: 48, fullWidth: true))
        }
        if let feedback {
          Text(feedbackText(feedback)).font(.mono(12, .bold))
            .foregroundStyle(isOk(feedback) ? Neon.lime : Neon.pink)
            .frame(maxWidth: .infinity)
        }
      }
      .padding(12)
      .background(UITone.panel2)
      .overlay(Rectangle().strokeBorder(Color(hex: "#795364"), lineWidth: 1))
    }
  }

  private func isOk(_ p: Purchase) -> Bool { if case .ok = p { return true }; return false }
  private func feedbackText(_ p: Purchase) -> String {
    switch p {
    case .ok: return "INSTALADO"
    case .insufficient: return "CR insuficientes"
    default: return "No disponible"
    }
  }

  // MARK: Equipo (installed implant stats)

  private func equipo(_ s: ShopState) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        if s.mods.isEmpty { BodyText("Ningún implante instalado.", color: UITone.mut) }
        ForEach(s.mods.sorted(), id: \.self) { m in
          let stats = implantStats(m, s, true)
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              ItemIconView(id: implants[m], color: Neon.lime, size: 22)
              Text(implants[m]).font(.mono(13, .bold)).foregroundStyle(UITone.ink)
              Spacer()
              Text("INSTALADO").font(.mono(9, .semibold)).foregroundStyle(Neon.lime)
            }
            ForEach(stats.stats, id: \.self) { Text("· " + $0).font(.mono(11)).foregroundStyle(UITone.body) }
          }
          .padding(10)
          .background(UITone.panel2)
          .overlay(Rectangle().strokeBorder(inspected == m ? Neon.lime.opacity(0.6) : UITone.rule, lineWidth: 1))
        }
      }
    }
  }

  // MARK: choice box (Mk III mod, weapon to replace)

  private func choiceBox(_ c: (purchase: ShopId, title: String, options: [ShopChoice]), _ g: Game) -> some View {
    ZStack {
      Color.black.opacity(0.7).ignoresSafeArea().onTapGesture { choice = nil }
      VStack(alignment: .leading, spacing: 8) {
        Text(c.title).font(.mono(16, .bold)).foregroundStyle(UITone.ink)
        ForEach(c.options) { option in
          Button { buy(c.purchase, option: option.id) } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(option.name).font(.mono(13, .bold)).foregroundStyle(UITone.ink)
              ForEach(option.detail, id: \.self) { Text($0).font(.mono(10)).foregroundStyle(UITone.mut) }
            }
            .padding(10).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(UITone.panel2).overlay(Rectangle().strokeBorder(UITone.line, lineWidth: 1))
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
        Button("Cancelar") { choice = nil }.buttonStyle(NeonButtonStyle(minHeight: 44, fullWidth: true))
      }
      .padding(16)
      .frame(maxWidth: 460)
      .background(UITone.card)
      .overlay(Rectangle().strokeBorder(UITone.cardEdge, lineWidth: 1))
    }
  }

  // MARK: purchase (main.ts shopPurchase)

  private func buy(_ id: ShopId, option: String? = nil) {
    guard let g = model.game else { return }
    let offers = shopOffers(UIBridge.shopState(g))
    guard let item = offers.first(where: { $0.id == id }), item.status == nil else { return }
    let result: Purchase = g.credits < item.price ? .insufficient : purchase(g, id, option)
    selected = id
    if case .choice(let title, let options) = result {
      choice = (id, title, options)
      return
    }
    choice = nil
    outcome = (id, result)
    if case .ok = result {
      g.sound.removeAll { $0 == "pickup" }
      model.synth.play("pickup")
      if !shopOffers(UIBridge.shopState(g)).contains(where: { $0.id == id }) { selected = nil }
    }
    model.revision += 1
  }

  private func purchase(_ g: Game, _ item: ShopId, _ choice: String?) -> Purchase {
    switch item {
    case .upgrade:
      let level = g.weaponUpgrade(g.weapon).level
      if level == 3 { return .unavailable }
      if g.credits < shopUpgradePrice(level == 1 ? 2 : 3, g.level) { return .insufficient }
      let options = g.weaponModOptions(g.weapon)
      let mod = options.first { $0.id.rawValue == choice }
      if level == 2 && mod == nil {
        return .choice(title: "Elige un mod Mk III",
                       options: options.map { ShopChoice(id: $0.id.rawValue, name: $0.name, detail: $0.stats) })
      }
      return g.buyWeaponUpgrade(mod?.id) ? .ok : .unavailable
    case .stash, .backup:
      let price = item == .stash ? shopStashPrice() : shopBackupPrice(g.level)
      if g.credits < price { return .insufficient }
      let bought = item == .stash ? g.buyStash() : g.buyBackup()
      return bought ? .ok : .unavailable
    case .stock(let index):
      guard index < g.stock.count else { return .unavailable }
      let name = g.stock[index]
      if g.credits < shopStockPrice(name, g.level) { return .insufficient }
      let replace = choice.flatMap { Int($0) }
      if weapons.contains(name) && g.inventory.count >= 3 && replace == nil {
        return .choice(title: "Elige el arma que quieres sustituir",
                       options: g.inventory.map { ShopChoice(id: String($0), name: weapons[$0], detail: []) })
      }
      return g.buyStock(index, replace) ? .ok : .unavailable
    }
  }
}

/// Shop icons: the four utilities have their own glyph (ripperdoc.ts utilityIcons), the rest are
/// weapons / implants (ItemIconView).
struct ShopIcon: View {
  let name: String
  let color: Color
  var body: some View {
    Group {
      switch name {
      case shopNames.repair: Image(systemName: "heart.text.square")
      case shopNames.emp: Image(systemName: "bolt")
      case shopNames.stash: Image(systemName: "archivebox")
      case shopNames.backup: Image(systemName: "externaldrive")
      default: ItemIconView(id: name, color: color, size: 26)
      }
    }
    .font(.system(size: 20))
    .foregroundStyle(color)
    .frame(width: 40, height: 40)
    .overlay(Rectangle().strokeBorder(color.opacity(0.35), lineWidth: 1))
  }
}

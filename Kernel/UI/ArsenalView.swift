import SwiftUI

// Port of src/render/arsenal.ts, touch layout (Prompt 33): INVENTARIO with numbered tabs
// Armas / Implantes / Baúl, credits in the bar, the shared menu shell. Slots: 1 arma, 2 PEM, 3 power-up
// are on the HUD strip; this screen manages the three weapon slots, implants and the stash.

struct ArsenalView: View {
  @Bindable var model: KernelModel
  @State private var tab = "armas"

  var body: some View {
    let _ = model.revision
    if let g = model.game {
      let swap = g.pendingWeapon != nil
      let free = max(0, g.stashCapacity - g.stash.count)
      let full = free == 0
      let tabs = swap ? [] : [
        ShellTab(id: "armas", label: "Armas", count: g.inventory.count),
        ShellTab(id: "implantes", label: "Implantes", count: g.mods.count),
        ShellTab(id: "baul", label: "Baúl", count: g.stash.count),
      ]
      MenuShell(title: "INVENTARIO", tabs: tabs, current: tab, onTab: { tab = $0 }, onClose: { model.back() }, trailing: {
        HStack(spacing: 4) {
          Image(systemName: "diamond.fill").font(.system(size: 10))
          Text("\(g.credits)").bold()
          Text("CR")
        }
        .font(.mono(12)).foregroundStyle(Neon.amber)
        .padding(.horizontal, 10).frame(minHeight: 36)
        .roundedEdge(UITone.line, lineWidth: 1)
        .accessibilityLabel("\(g.credits) créditos")
      }) {
        VStack(spacing: 8) {
          if let pending = g.pendingWeapon { pendingBanner(pending, full: full) }
          ScrollView {
            if swap {
              HStack(alignment: .top, spacing: 16) {
                equipped(g, swap: true, full: full)
                stash(g, swap: true, free: free, full: full)
              }
            } else {
              switch tab {
              case "implantes": mods(g, full: full)
              case "baul": stash(g, swap: false, free: free, full: full)
              default: equipped(g, swap: false, full: full)
              }
            }
          }
          .frame(maxWidth: 900)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
      }
    }
  }

  private func colTitle(_ left: String, _ right: String) -> some View {
    HStack {
      Text(left.uppercased()).foregroundStyle(UITone.ink)
      Spacer()
      Text(right).foregroundStyle(UITone.mut)
    }
    .font(.mono(10.5, .semibold)).tracking(1)
    .padding(.bottom, 4)
  }

  private func pendingBanner(_ w: Int, full: Bool) -> some View {
    HStack(spacing: 12) {
      ItemIconView(id: weapons[w], color: Neon.lime, size: 30).frame(width: 46, height: 46)
        .roundedEdge(Neon.lime.opacity(0.4), lineWidth: 1)
      VStack(alignment: .leading, spacing: 2) {
        Text("ARMA NUEVA · EN EL SUELO").font(.mono(8.5, .semibold)).tracking(1.4).foregroundStyle(Neon.lime)
        Text(weapons[w]).font(.mono(17, .bold, italic: true)).foregroundStyle(UITone.ink)
        Text(full ? "Elige una para descartar" : "Elige una para el baúl").font(.mono(11)).foregroundStyle(UITone.mut)
      }
      Spacer()
      Button("Dejarla en el suelo") { model.back() }.buttonStyle(NeonButtonStyle(kind: .quiet, minHeight: 48))
    }
    .padding(.horizontal, 12).padding(.vertical, 5)
    .background(Color(hex: "#101b0b"))
    .roundedEdge(Neon.lime.opacity(0.35), lineWidth: 1)
    .frame(maxWidth: 900)
  }

  // MARK: Armas
  private func equipped(_ g: Game, swap: Bool, full: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      colTitle("Equipadas · \(g.inventory.count) de 3", swap ? (full ? "Elige cuál se pierde" : "Elige cuál se guarda") : "Toca para equipar")
      ForEach(0..<3, id: \.self) { slot in
        slotRow(g, slot, swap: swap, full: full)
      }
    }
  }

  @ViewBuilder private func slotRow(_ g: Game, _ slot: Int, swap: Bool, full: Bool) -> some View {
    let w: Int? = slot < g.inventory.count ? g.inventory[slot] : nil
    let active = w == g.weapon
    HStack(spacing: 10) {
      Text("\(slot + 1)").font(.mono(11, .bold)).frame(width: 20, height: 20)
        .foregroundStyle(active ? Color(hex: "#051718") : UITone.mut)
        .background(active ? UITone.c : .clear)
        .roundedEdge(active ? UITone.c : UITone.line, lineWidth: 1)
      Group {
        if let w { ItemIconView(id: weapons[w], color: active ? UITone.cyanHot : Color(hex: "#6f8f9a"), size: 28) }
        else { Color.clear }
      }
      .frame(width: 44, height: 44)
      .roundedEdge(UITone.rule, lineWidth: 1)
      VStack(alignment: .leading, spacing: 2) {
        Text(w.map { weapons[$0] } ?? "Espacio vacío").font(.mono(14, .bold)).foregroundStyle(w == nil ? UITone.mut : UITone.ink)
        if w == nil { Text("Recoge un arma o sácala del baúl.").font(.mono(10)).foregroundStyle(UITone.mut) }
        else if let w { MkPips(level: g.weaponUpgrade(w).level, icon: g.weaponUpgrade(w).mod.map { WEAPON_MODS[$0].icon }) }
      }
      Spacer(minLength: 6)
      if let w {
        if swap {
          Button(full ? "Descartar" : "Al baúl →") { slotAction(g, w) }
            .buttonStyle(NeonButtonStyle(kind: full ? .danger : .normal, minHeight: 48))
        } else {
          if active {
            Text("EN MANO").font(.mono(11, .bold)).foregroundStyle(UITone.c)
              .frame(minWidth: 76, minHeight: 48).roundedEdge(UITone.c.opacity(0.5), lineWidth: 1)
          } else {
            Button("Equipar") { slotAction(g, w) }.buttonStyle(NeonButtonStyle(kind: .primary, minHeight: 48))
          }
          if !full && g.inventory.count > 1 {
            Button("Al baúl") { store(g, weapons[w]) }.buttonStyle(NeonButtonStyle(kind: .lime, minHeight: 48))
          }
        }
      }
    }
    .padding(.horizontal, 8)
    .frame(minHeight: 60)
    .background(active ? Color(hex: "#0d2129") : UITone.panel2)
    .clipShape(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(active ? UITone.cyanHot.opacity(0.5) : UITone.rule, style: StrokeStyle(lineWidth: 1, dash: w == nil ? [4, 3] : [])))
  }

  /// main.ts "slot-<w>": equip (never mid-swap), then close.
  private func slotAction(_ g: Game, _ w: Int) {
    if g.inventory.contains(w), g.pendingWeapon == nil { g.weapon = w }
    model.close()
  }

  private func store(_ g: Game, _ name: String) {
    g.storeItem(name)
    model.revision += 1
  }

  // MARK: Implantes
  @ViewBuilder private func mods(_ g: Game, full: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      colTitle("Implantes instalados · \(g.mods.count)", g.mods.isEmpty ? "" : (full ? "Baúl lleno" : "Toca «Al baúl» para guardar"))
      if g.mods.isEmpty {
        BodyText("Ningún implante instalado.", color: UITone.mut)
      } else {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 6)], spacing: 6) {
          ForEach(g.mods.sorted(), id: \.self) { m in
            HStack(spacing: 8) {
              ItemIconView(id: implants[m], color: Neon.lime, size: 22)
              Text(implants[m]).font(.mono(11)).foregroundStyle(UITone.ink).lineLimit(2)
              Spacer(minLength: 4)
              if !full {
                Button("Al baúl") { store(g, implants[m]) }.buttonStyle(NeonButtonStyle(kind: .lime, minHeight: 44))
              }
            }
            .padding(.leading, 8)
            .frame(minHeight: 52)
            .background(UITone.panel2)
            .roundedEdge(UITone.rule, lineWidth: 1)
          }
        }
      }
    }
  }

  // MARK: Baúl
  private func stash(_ g: Game, swap: Bool, free: Int, full: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      colTitle("Baúl · \(g.stash.count) de \(g.stashCapacity)", full ? "LLENO" : "\(free) \(free == 1 ? "libre" : "libres")")
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], spacing: 6) {
        ForEach(Array(g.stash.enumerated()), id: \.offset) { i, name in
          let weapon = weapons.contains(name)
          let label = weapon && g.inventory.count == 3 ? "Cambiar por \(weapons[g.weapon])" : "Equipar"
          Button {
            if !swap { g.retrieveItem(i); model.revision += 1 }
          } label: {
            VStack(spacing: 5) {
              Text(weapon ? "ARMA" : "IMPLANTE").font(.mono(8.5, .semibold)).tracking(1).foregroundStyle(UITone.mut)
              ItemIconView(id: name, color: weapon ? UITone.c : Neon.lime, size: 30)
              Text(name).font(.mono(12, .bold, italic: true)).foregroundStyle(UITone.ink).multilineTextAlignment(.center).lineLimit(2)
              Spacer(minLength: 0)
              if !swap {
                Text(label).font(.mono(9.5)).foregroundStyle(weapon ? UITone.c : Color(hex: "#c2ed8d"))
                  .frame(maxWidth: .infinity).padding(.top, 5)
                  .overlay(alignment: .top) { Rectangle().fill(UITone.rule).frame(height: 1) }
              }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(UITone.panel2)
            .roundedEdge(UITone.line, lineWidth: 1)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("\(name). \(swap ? "" : label)")
        }
        ForEach(0..<free, id: \.self) { _ in
          Text("Vacío").font(.mono(11)).foregroundStyle(UITone.mut)
            .frame(maxWidth: .infinity, minHeight: 112)
            .clipShape(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: UIRadius.control, style: .continuous).strokeBorder(UITone.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }
      }
      HStack(spacing: 10) {
        Image(systemName: "lock").foregroundStyle(UITone.mut)
        VStack(alignment: .leading, spacing: 1) {
          Text("Comprar espacio · 15 CR").font(.mono(11, .semibold)).foregroundStyle(Color(hex: "#c2ed8d"))
          Text("Disponible en la clínica").font(.mono(10)).foregroundStyle(UITone.mut)
        }
      }
      .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
      .roundedEdge(UITone.rule, lineWidth: 1)
      BodyText(swap ? (full ? "El arma que elijas se pierde. Amplía el baúl en la clínica por 15 créditos." : "Podrás recuperarla después desde el baúl.")
               : "La clínica vende espacios por 15 créditos.", color: UITone.mut)
    }
  }
}

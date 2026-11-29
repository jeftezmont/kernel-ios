import SwiftUI

// Port of src/render/lore.ts (terminal log with a 45 chars/s typewriter) and the Códice, the
// in-app stand-in for the web wiki: found logs, weapon files, implants and power-ups.

struct LoreLogView: View {
  let log: LoreLog
  let onClose: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var started = Date()
  @State private var revealedAt: Date?
  @State private var forced = false

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: forced || reduceMotion)) { ctx in
      let total = log.text.count
      let shown = forced || reduceMotion ? total : min(total, Int(ctx.date.timeIntervalSince(started) * 45))
      let done = shown >= total
      MenuShell(title: "> " + log.title, onClose: onClose) {
        VStack(alignment: .leading, spacing: 16) {
          ScrollView {
            Text("\(Text(String(log.text.prefix(shown))).foregroundColor(Neon.lime))\(Text(String(log.text.dropFirst(shown))).foregroundColor(.clear))")
              .font(.mono(15))
              .lineSpacing(6)
              .frame(maxWidth: 720, alignment: .leading)
              .frame(maxWidth: .infinity)
              .accessibilityLabel(log.text)
          }
          Button(done ? "Cerrar" : "Mostrar texto completo") { activate(done: done) }
            .buttonStyle(NeonButtonStyle(kind: done ? .primary : .normal, minHeight: 48))
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .contentShape(Rectangle())
        .onTapGesture { activate(done: done) }
      }
    }
  }

  private func activate(done: Bool) {
    if !done {
      forced = true
      revealedAt = Date()
    } else if Date().timeIntervalSince(revealedAt ?? .distantPast) > 0.6 {
      // Audit: a stray second tap right after skipping the typewriter must not close the log unread.
      onClose()
    }
  }
}

struct CodiceView: View {
  @Bindable var model: KernelModel
  @State private var tab = "registros"
  @State private var reading: LoreLog?

  var body: some View {
    if let log = reading {
      LoreLogView(log: log) { reading = nil }
    } else {
      MenuShell(title: "CÓDICE",
                tabs: [ShellTab(id: "registros", label: "Registros"), ShellTab(id: "armas", label: "Armas"),
                       ShellTab(id: "implantes", label: "Implantes"), ShellTab(id: "powerups", label: "Power-ups")],
                current: tab, onTab: { tab = $0 }, onClose: { model.close() }) {
        DialogBody(maxWidth: 820) {
          switch tab {
          case "armas": armas
          case "implantes": implantes
          case "powerups": powerups
          default: registros
          }
        }
      }
    }
  }

  @ViewBuilder private var registros: some View {
    let found = model.progression.nextLoreIndex
    BodyText("Terminales de la operadora cero. Rompe la NULLWALL con 80 °C o más para encontrar más.", color: UITone.mut)
    ForEach(Array(LORE_LOGS.enumerated()), id: \.element.id) { i, log in
      let open = i < found
      Button { if open { reading = log } } label: {
        HStack(spacing: 10) {
          Image(systemName: open ? "doc.text" : "lock").foregroundStyle(open ? Neon.lime : UITone.mut)
          Text(open ? log.title : "LOG \(uiPad(log.id, 2))/\(uiPad(LORE_LOGS.count, 2)) · cifrado")
            .font(.mono(13)).foregroundStyle(open ? UITone.ink : UITone.mut)
          Spacer()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .background(UITone.panel2)
        .overlay(Rectangle().strokeBorder(open ? Neon.lime.opacity(0.35) : UITone.rule, lineWidth: 1))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(!open)
    }
  }

  @ViewBuilder private var armas: some View {
    ForEach(weapons.indices, id: \.self) { i in
      entry(icon: weapons[i], title: weapons[i], text: weaponFiles[i].skill, quote: weaponFiles[i].lore,
            locked: !model.progression.unlocks.weapons.contains(i))
    }
  }

  @ViewBuilder private var implantes: some View {
    ForEach(implants.indices, id: \.self) { i in
      entry(icon: implants[i], title: implants[i], text: nil, quote: nil, locked: false)
    }
  }

  @ViewBuilder private var powerups: some View {
    BodyText("Una sola ranura (3). Salen de cofres.", color: UITone.mut)
    ForEach(POWERUP_IDS, id: \.self) { id in
      HStack(alignment: .top, spacing: 12) {
        Circle().fill(UIBridge.powerupColor(id)).frame(width: 10, height: 10).padding(.top, 4)
        VStack(alignment: .leading, spacing: 3) {
          Text(UIBridge.powerupName(id)).font(.mono(14, .bold)).foregroundStyle(UIBridge.powerupColor(id))
          BodyText(UIBridge.powerupDesc(id))
        }
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(UITone.panel2)
      .overlay(Rectangle().strokeBorder(UITone.rule, lineWidth: 1))
    }
  }

  private func entry(icon: String, title: String, text: String?, quote: String?, locked: Bool) -> some View {
    HStack(alignment: .top, spacing: 12) {
      ItemIconView(id: icon, color: locked ? UITone.mut : UITone.c, size: 30)
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(title).font(.mono(14, .bold)).foregroundStyle(UITone.ink)
          if locked { Text("BLOQUEADA · TERMINAL").font(.mono(9, .semibold)).foregroundStyle(UITone.mut) }
        }
        if let text { BodyText(text) }
        if let quote { Text(quote).font(.mono(11).italic()).foregroundStyle(UITone.mut).fixedSize(horizontal: false, vertical: true) }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(UITone.panel2)
    .overlay(Rectangle().strokeBorder(UITone.rule, lineWidth: 1))
  }
}

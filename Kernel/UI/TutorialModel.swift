import SwiftUI

// The tutorial logic is the Engine's port of src/game/tutorial.ts (`Tutorial`, Engine/Modes).
// The UI draws its card (touch version) from the published state, read every frame by the HUD.

/// The tutorial / tip card, top centre of the arena.
struct TutorialCardView: View {
  let tutorial: Tutorial
  /// Frame time: `tutorial` is a class mutated during the frame, so without a changing value
  /// SwiftUI would consider the card unchanged and never redraw it.
  var tick: Double = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Text(tutorial.stepLabel).font(.mono(10, .semibold)).tracking(1.4)
          .foregroundStyle(tutorial.isTip ? Neon.amber : UITone.c)
        Text(tutorial.title).font(.mono(13, .bold)).foregroundStyle(tutorial.isDone ? Neon.lime : UITone.ink)
        Spacer(minLength: 8)
        Button(tutorial.skipLabel) { tutorial.skip() }
          .font(.mono(11, .semibold))
          .foregroundStyle(UITone.mut)
          .frame(minHeight: 36)
          .buttonStyle(.plain)
      }
      Text(tutorial.text).font(.mono(12)).foregroundStyle(UITone.body).fixedSize(horizontal: false, vertical: true)
      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Rectangle().fill(UITone.rule)
          Rectangle().fill(tutorial.isTip ? Neon.amber : (tutorial.isDone ? Neon.lime : UITone.c))
            .frame(width: geo.size.width * tutorial.bar)
        }
      }
      .frame(height: 2)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .frame(maxWidth: 440)
    .background(Color(hex: "#0a1920").opacity(0.92))
    .overlay(Rectangle().strokeBorder(tutorial.isTip ? Neon.amber.opacity(0.5) : UITone.line, lineWidth: 1))
    .accessibilityElement(children: .contain)
  }
}

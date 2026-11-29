import Foundation

// Port of src/game/clock.ts: fixed 60 Hz simulation steps.

final class FixedClock {
  private var remainder: Double = 0

  func reset() {
    remainder = 0
  }

  func advance(_ elapsed: Double, _ update: (Double) -> Void) {
    remainder += min(elapsed, 0.1)
    while remainder >= STEP {
      update(STEP)
      remainder -= STEP
    }
  }
}

typealias Clock = FixedClock

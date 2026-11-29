import Foundation

// Port of src/data/sectorRooms.ts
// Prompt 37 · Sector room geometry + floor-generation tuning.
// Covers are axis-aligned boxes written in the web game's 1080×600 arena; `box` scales them by
// ROOM_SCALE (uniformly, thickness included, so joins and proportions stay exact). In 1080×600
// terms, rules every template follows:
// - 70 px free along every wall;
// - the four door approaches (140 px corridors from each wall centre to the middle) stay walkable,
//   so all cover lives in the four quadrants x∈[70,470]∪[610,1010] × y∈[70,230]∪[370,530];
// - the centre is therefore always open (combatRewardPosition keeps the centre);
// - layouts are mirrored, so disc/rail bounces read as deliberate angles.

/// Same shape as levels/floor.ts `Box`.
private typealias Cover = Box

/// A cover box in 1080×600 coordinates, scaled to the iOS room.
private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Box {
  Box(x: rs(x), y: rs(y), w: rs(w), h: rs(h))
}

// Mirror a top-left-quadrant box into all four quadrants.
private func mirror4(_ boxes: Cover...) -> [Cover] {
  boxes.flatMap { b in [
    b,
    Box(x: W - b.x - b.w, y: b.y, w: b.w, h: b.h),
    Box(x: b.x, y: H - b.y - b.h, w: b.w, h: b.h),
    Box(x: W - b.x - b.w, y: H - b.y - b.h, w: b.w, h: b.h),
  ] }
}

// Point-symmetric copy (180° rotation): asymmetric quadrants, still fair.
private func rotate2(_ boxes: Cover...) -> [Cover] {
  boxes.flatMap { b in [b, Box(x: W - b.x - b.w, y: H - b.y - b.h, w: b.w, h: b.h)] }
}

/// keyof typeof SECTOR_ROOM_TEMPLATES
enum SectorRoomTemplate: String, CaseIterable, Codable {
  case fwLanes, fwGates, fwBrackets, fwStairs
  case clIslands, clPools, clArchipelago, clBasins
  case fkSplit, fkHalves, fkProngs, fkOffset
  case rtGrid, rtColumns, rtCorners, rtDiagonal
}

let SECTOR_ROOM_TEMPLATES: [SectorRoomTemplate: [Box]] = [
  // S1 · Firewall (floors 1–2): enclosed lanes that teach movement and dashing.
  .fwLanes: mirror4(box(120, 140, 330, 26)),
  .fwGates: mirror4(box(180, 96, 24, 112), box(340, 118, 24, 112)),
  .fwBrackets: mirror4(box(130, 104, 210, 24), box(130, 104, 24, 100)),
  .fwStairs: rotate2(
    box(110, 186, 100, 28), box(230, 140, 100, 28), box(350, 94, 100, 28),
    box(630, 186, 100, 28), box(750, 140, 100, 28), box(870, 94, 100, 28)
  ),
  // S2 · Coolant (floors 3–4): islands and pools, chunky shapes to circle around.
  .clIslands: mirror4(box(220, 124, 100, 56), box(246, 98, 48, 108)),
  .clPools: mirror4(box(150, 110, 230, 84)),
  .clArchipelago: mirror4(box(120, 96, 54, 54), box(262, 160, 54, 54), box(392, 96, 54, 54)),
  .clBasins: mirror4(box(160, 96, 24, 120), box(160, 192, 190, 24), box(326, 96, 24, 120)),
  // S3 · Fork (floors 5–6): split arenas, dividers hugging the central crossing.
  .fkSplit: mirror4(box(436, 90, 30, 140)),
  .fkHalves: mirror4(box(110, 198, 300, 30)),
  .fkProngs: mirror4(box(420, 96, 30, 134), box(196, 204, 224, 24)),
  .fkOffset: rotate2(
    box(380, 86, 30, 144), box(110, 200, 210, 30),
    box(640, 86, 30, 144), box(800, 110, 160, 30)
  ),
  // S4 · Root (floors 7–8): tight pillars for line-of-sight play.
  .rtGrid: mirror4(box(130, 96, 40, 40), box(260, 170, 40, 40), box(390, 96, 40, 40)),
  .rtColumns: mirror4(box(150, 110, 26, 76), box(290, 140, 26, 76), box(420, 110, 26, 76)),
  .rtCorners: mirror4(box(424, 186, 40, 40), box(200, 116, 40, 40)),
  .rtDiagonal: rotate2(
    box(120, 90, 36, 36), box(220, 136, 36, 36), box(320, 182, 36, 36),
    box(650, 182, 36, 36), box(760, 136, 36, 36), box(880, 90, 36, 36)
  ),
]

// Template names per sector, indexed by sector position (0 = Firewall … 3 = Root).
let SECTOR_TEMPLATE_SETS: [[SectorRoomTemplate]] = [
  [.fwLanes, .fwGates, .fwBrackets, .fwStairs],
  [.clIslands, .clPools, .clArchipelago, .clBasins],
  [.fkSplit, .fkHalves, .fkProngs, .fkOffset],
  [.rtGrid, .rtColumns, .rtCorners, .rtDiagonal],
]

struct FloorGenTuning {
  struct Variants {
    let ring8: Double
    let ring8Trunk: Double
    let ring10: Double
  }
  struct ModeWeights {
    let waves: Double
    let survive: Double
    let core: Double
  }
  /// At least this share of a floor's combat rooms uses its sector's templates (rounded up).
  let sectorTemplateShare: Double
  /// Grid footprint the minimap can show (cells).
  let maxWidth: Int
  let maxHeight: Int
  let attempts: Int
  /// Branching floors (2+): ring = loop holding both routes, fork at its start, rest room at the join.
  /// ring8 = 3×3 loop (short 2 / long 4 → 6 combat); ring8Trunk adds a combat fork room (7 combat);
  /// ring10 = 3×4 loop (short 2 / long 5 combat + the rare chest inline → 7 combat).
  let variants: Variants
  /// Mode rooms ≈ one in three combat rooms (+ this chance of one extra).
  let extraModeChance: Double
  let firstFloorSafeRooms: Int
  let modeWeights: ModeWeights
  let coldWeight: [Int: Double]
  /// Weight multiplier for a mode already used on this floor (spreads them out).
  let repeatPenalty: Double
}

let FLOOR_GEN = FloorGenTuning(
  sectorTemplateShare: 0.6,
  maxWidth: 7,
  maxHeight: 6,
  attempts: 200,
  variants: .init(ring8: 0.3, ring8Trunk: 0.3, ring10: 0.4),
  extraModeChance: 0.3,
  firstFloorSafeRooms: 3,
  modeWeights: .init(waves: 1, survive: 1, core: 1),
  coldWeight: [1: 1.6, 2: 0.6, 3: 0.6],
  repeatPenalty: 0.3
)

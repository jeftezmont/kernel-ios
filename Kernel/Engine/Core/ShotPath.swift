import Foundation

// Port of src/game/shotPath.ts. Same wall margin and cover padding as projectile collision.

struct WallTrace {
  var distance: Double
  var flipX: Bool
  var flipY: Bool
  var side: WallSide?
}

func traceWall(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, _ range: Double, _ cover: [Box],
               _ bounds: Bounds = Bounds(left: 0, right: W, top: 0, bottom: H)) -> WallTrace {
  let wallX = dx != 0 ? ((dx < 0 ? bounds.left + 13 : bounds.right - 13) - x) / dx : Double.infinity
  let wallY = dy != 0 ? ((dy < 0 ? bounds.top + 13 : bounds.bottom - 13) - y) / dy : Double.infinity
  var distance = min(wallX, wallY), flipX = wallX <= wallY, flipY = wallY <= wallX
  var side: WallSide? = flipX ? (dx < 0 ? 3 : 1) : (dy < 0 ? 0 : 2)
  for b in cover {
    let left = b.x - 3, right = b.x + b.w + 3, top = b.y - 3, bottom = b.y + b.h + 3
    if (dx == 0 && (x < left || x > right)) || (dy == 0 && (y < top || y > bottom)) { continue }
    let nearX = dx != 0 ? ((dx > 0 ? left : right) - x) / dx : -Double.infinity
    let nearY = dy != 0 ? ((dy > 0 ? top : bottom) - y) / dy : -Double.infinity
    let farX = dx != 0 ? ((dx > 0 ? right : left) - x) / dx : Double.infinity
    let farY = dy != 0 ? ((dy > 0 ? bottom : top) - y) / dy : Double.infinity
    let entry = max(nearX, nearY)
    if entry < 0 || entry > min(farX, farY) || entry > distance { continue }
    distance = entry
    flipX = nearX >= nearY
    flipY = nearY >= nearX
    side = nil
  }
  return distance <= range
    ? WallTrace(distance: max(0, distance), flipX: flipX, flipY: flipY, side: side)
    : WallTrace(distance: range, flipX: false, flipY: false, side: nil)
}

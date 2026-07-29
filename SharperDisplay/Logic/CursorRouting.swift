import CoreGraphics

enum CursorRouting {
    static func cgPoint(fromCocoa point: CGPoint, mainDisplayHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: mainDisplayHeight - point.y)
    }

    static func display(at point: CGPoint, in frames: [CGDirectDisplayID: CGRect]) -> CGDirectDisplayID? {
        if let hit = frames.first(where: { $0.value.contains(point) })?.key {
            return hit
        }
        return frames.min { lhs, rhs in
            distance(from: point, to: lhs.value) < distance(from: point, to: rhs.value)
        }?.key
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }
}

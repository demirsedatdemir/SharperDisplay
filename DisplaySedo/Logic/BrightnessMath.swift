import Foundation

enum BrightnessMath {
    static let minimum = 0.15
    static let maximum = 1.0
    static let step = 1.0 / 16.0

    static func clamp(_ level: Double) -> Double {
        min(max(level, minimum), maximum)
    }

    static func stepped(_ level: Double, direction: Int) -> Double {
        let epsilon = step / 100
        let position = clamp(level) / step
        let target = direction >= 0 ? (position + epsilon).rounded(.up) : (position - epsilon).rounded(.down)
        return clamp(target * step)
    }

    static func percentage(_ level: Double) -> Int {
        Int((clamp(level) * 100).rounded())
    }
}

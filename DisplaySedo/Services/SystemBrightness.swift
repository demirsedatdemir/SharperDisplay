import CoreGraphics

protocol SystemBrightnessControlling {
    func canControl(_ displayID: CGDirectDisplayID) -> Bool
    func level(of displayID: CGDirectDisplayID) -> Double?
    @discardableResult
    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) -> Bool
}

final class SystemBrightness: SystemBrightnessControlling {
    func canControl(_ displayID: CGDirectDisplayID) -> Bool {
        DisplayServicesCanChangeBrightness(displayID) != 0
    }

    func level(of displayID: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard DisplayServicesGetBrightness(displayID, &value) == 0 else { return nil }
        return Double(value)
    }

    @discardableResult
    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) -> Bool {
        let clamped = min(max(level, 0), 1)
        return DisplayServicesSetBrightness(displayID, Float(clamped)) == 0
    }
}

import CoreGraphics

protocol OSDPresenting {
    func showBrightness(_ level: Double, on displayID: CGDirectDisplayID)
}

final class OSDService: OSDPresenting {
    private let brightnessImage: Int64 = 1
    private let priority: UInt32 = 0x1F4
    private let fadeMilliseconds: UInt32 = 1500
    private let chiclets: UInt32 = 16

    func showBrightness(_ level: Double, on displayID: CGDirectDisplayID) {
        guard let manager = OSDManager.sharedManager() as? OSDManager else { return }
        let clamped = min(max(level, 0), 1)
        let filled = UInt32((clamped * Double(chiclets)).rounded())
        manager.showImage(
            brightnessImage,
            onDisplayID: displayID,
            priority: priority,
            msecUntilFade: fadeMilliseconds,
            filledChiclets: filled,
            totalChiclets: chiclets,
            locked: false
        )
    }
}

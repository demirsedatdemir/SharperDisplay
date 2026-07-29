import CoreGraphics

struct DisplayInfo: Equatable, Identifiable {
    let id: CGDirectDisplayID
    let uuid: String
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    let isVirtual: Bool
    var isBuiltin: Bool = false
}

struct ModeInfo: Equatable {
    let pointWidth: Int
    let pointHeight: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let refreshRate: Double
    let cgMode: CGDisplayMode?

    var isHiDPI: Bool { pixelWidth > pointWidth }

    static func == (lhs: ModeInfo, rhs: ModeInfo) -> Bool {
        lhs.pointWidth == rhs.pointWidth
            && lhs.pointHeight == rhs.pointHeight
            && lhs.pixelWidth == rhs.pixelWidth
            && lhs.pixelHeight == rhs.pixelHeight
            && lhs.refreshRate == rhs.refreshRate
    }
}

struct HiDPIOption: Equatable, Identifiable {
    let pointWidth: Int
    let pointHeight: Int

    var id: String { "\(pointWidth)x\(pointHeight)" }
}

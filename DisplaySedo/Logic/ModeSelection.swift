import Foundation

enum ModeSelection {
    static func hiDPIModes(in modes: [ModeInfo]) -> [ModeInfo] {
        modes.filter(\.isHiDPI)
    }

    static func bestMode(pointWidth: Int, pointHeight: Int, in modes: [ModeInfo]) -> ModeInfo? {
        hiDPIModes(in: modes)
            .filter { $0.pointWidth == pointWidth && $0.pointHeight == pointHeight }
            .max { $0.refreshRate < $1.refreshRate }
    }
}

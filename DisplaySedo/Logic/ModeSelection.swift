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

    static func nativePanelSize(in modes: [ModeInfo]) -> (width: Int, height: Int)? {
        let native = modes.filter { !$0.isHiDPI }
        let source = native.isEmpty ? modes : native
        guard let best = source.max(by: { ($0.pixelWidth, $0.pixelHeight) < ($1.pixelWidth, $1.pixelHeight) }) else {
            return nil
        }
        return (best.pixelWidth, best.pixelHeight)
    }

    static func nativeScanoutMode(in modes: [ModeInfo]) -> ModeInfo? {
        guard let size = nativePanelSize(in: modes) else { return nil }
        return modes
            .filter { !$0.isHiDPI && $0.pixelWidth == size.width && $0.pixelHeight == size.height }
            .max { $0.refreshRate < $1.refreshRate }
    }

    static func candidateResolutions(panelWidth: Int, panelHeight: Int) -> [HiDPIOption] {
        let aspect = Double(panelWidth) / Double(panelHeight)
        let steps: [(Int, Int)]
        if abs(aspect - 16.0 / 9.0) < 0.01 {
            steps = [(1280, 720), (1600, 900), (1920, 1080), (2048, 1152), (2560, 1440), (3840, 2160)]
        } else if abs(aspect - 16.0 / 10.0) < 0.01 {
            steps = [(1280, 800), (1440, 900), (1680, 1050), (1920, 1200), (2560, 1600)]
        } else {
            steps = [0.5, 2.0 / 3.0, 0.75, 1.0].map { fraction in
                (Int((Double(panelWidth) * fraction / 2).rounded()) * 2,
                 Int((Double(panelHeight) * fraction / 2).rounded()) * 2)
            }
        }
        return steps
            .filter { $0.0 <= panelWidth && $0.1 <= panelHeight }
            .map { HiDPIOption(pointWidth: $0.0, pointHeight: $0.1) }
            .sorted { $0.pointWidth > $1.pointWidth }
    }
}

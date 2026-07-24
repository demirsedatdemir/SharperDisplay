import AppKit
import CoreGraphics

protocol DisplayServicing {
    func activeDisplays() -> [DisplayInfo]
    func modes(for displayID: CGDirectDisplayID) -> [ModeInfo]
    func currentMode(for displayID: CGDirectDisplayID) -> ModeInfo?
    func setMode(_ mode: ModeInfo, on displayID: CGDirectDisplayID) throws
}

enum DisplayServiceError: Error {
    case modeUnavailable
    case configurationFailed
}

extension DisplayServiceError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .modeUnavailable: "Seçilen mod bu ekranda kullanılamıyor"
        case .configurationFailed: "Ekran yapılandırması başarısız oldu"
        }
    }
}

final class DisplayService: DisplayServicing {
    static let virtualVendorID: UInt32 = 0x5344

    func activeDisplays() -> [DisplayInfo] {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            let allModes = modes(for: id)
            return DisplayInfo(
                id: id,
                uuid: Self.uuid(for: id),
                name: Self.name(for: id),
                pixelWidth: allModes.map(\.pixelWidth).max() ?? 0,
                pixelHeight: allModes.map(\.pixelHeight).max() ?? 0,
                isVirtual: CGDisplayVendorNumber(id) == Self.virtualVendorID
            )
        }
    }

    func modes(for displayID: CGDirectDisplayID) -> [ModeInfo] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        guard let list = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else { return [] }
        return list.filter { $0.isUsableForDesktopGUI() }.map(ModeInfo.init(cg:))
    }

    func currentMode(for displayID: CGDirectDisplayID) -> ModeInfo? {
        CGDisplayCopyDisplayMode(displayID).map(ModeInfo.init(cg:))
    }

    func setMode(_ mode: ModeInfo, on displayID: CGDirectDisplayID) throws {
        guard let cgMode = mode.cgMode else { throw DisplayServiceError.modeUnavailable }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else {
            throw DisplayServiceError.configurationFailed
        }
        guard CGConfigureDisplayWithDisplayMode(config, displayID, cgMode, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayServiceError.configurationFailed
        }
        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            throw DisplayServiceError.configurationFailed
        }
    }

    private static func uuid(for id: CGDirectDisplayID) -> String {
        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else {
            return String(id)
        }
        return CFUUIDCreateString(nil, cfUUID) as String
    }

    private static func name(for id: CGDirectDisplayID) -> String {
        let match = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == id
        }
        return match?.localizedName ?? "Ekran \(id)"
    }
}

extension ModeInfo {
    init(cg: CGDisplayMode) {
        self.init(
            pointWidth: cg.width,
            pointHeight: cg.height,
            pixelWidth: cg.pixelWidth,
            pixelHeight: cg.pixelHeight,
            refreshRate: cg.refreshRate,
            cgMode: cg
        )
    }
}

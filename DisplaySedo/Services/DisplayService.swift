import AppKit
import CoreGraphics

protocol DisplayServicing {
    func activeDisplays() -> [DisplayInfo]
    func modes(for displayID: CGDirectDisplayID) -> [ModeInfo]
    func currentMode(for displayID: CGDirectDisplayID) -> ModeInfo?
    func setMode(_ mode: ModeInfo, on displayID: CGDirectDisplayID) throws
    func displayOrigins() -> [CGDirectDisplayID: CGPoint]
    func displayFrames() -> [CGDirectDisplayID: CGRect]
    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws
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
        DisplayConfiguration.onlineDisplayIDs().map { id in
            let panel = ModeSelection.nativePanelSize(in: modes(for: id))
            return DisplayInfo(
                id: id,
                uuid: Self.uuid(for: id),
                name: Self.name(for: id),
                pixelWidth: panel?.width ?? 0,
                pixelHeight: panel?.height ?? 0,
                isVirtual: CGDisplayVendorNumber(id) == Self.virtualVendorID,
                isBuiltin: CGDisplayIsBuiltin(id) != 0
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
        let result = DisplayConfiguration.perform { config in
            CGConfigureDisplayWithDisplayMode(config, displayID, cgMode, nil)
        }
        guard result == .success else { throw DisplayServiceError.configurationFailed }
    }

    func displayOrigins() -> [CGDirectDisplayID: CGPoint] {
        displayFrames().mapValues(\.origin)
    }

    func displayFrames() -> [CGDirectDisplayID: CGRect] {
        var frames: [CGDirectDisplayID: CGRect] = [:]
        for id in DisplayConfiguration.onlineDisplayIDs() {
            frames[id] = CGDisplayBounds(id)
        }
        return frames
    }

    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        guard !origins.isEmpty else { return }
        let result = DisplayConfiguration.perform { config in
            for (id, origin) in origins {
                let error = CGConfigureDisplayOrigin(config, id, Int32(origin.x), Int32(origin.y))
                guard error == .success else { return error }
            }
            return .success
        }
        guard result == .success else { throw DisplayServiceError.configurationFailed }
    }

    private static func uuid(for id: CGDirectDisplayID) -> String {
        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else {
            return String(id)
        }
        return CFUUIDCreateString(nil, cfUUID) as String
    }

    private static func name(for id: CGDirectDisplayID) -> String {
        if let dictionary = CoreDisplay_DisplayCreateInfoDictionary(id)?.takeRetainedValue() as NSDictionary?,
           let names = dictionary["DisplayProductName"] as? [String: String],
           let name = names["tr_TR"] ?? names["en_US"] ?? names.first?.value {
            return name
        }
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

import CoreGraphics
import Foundation

protocol VirtualDisplayServicing {
    var isAvailable: Bool { get }
    func createDisplay(name: String, pointWidth: Int, pointHeight: Int, refreshRate: Double) throws -> CGDirectDisplayID
    func mirror(physical: CGDirectDisplayID, onto virtualID: CGDirectDisplayID) throws
    func unmirror(physical: CGDirectDisplayID) throws
    func destroyDisplay(_ id: CGDirectDisplayID)
}

enum VirtualDisplayError: Error {
    case unavailable
    case creationFailed
    case mirrorFailed
}

extension VirtualDisplayError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unavailable: "Sanal ekran bu macOS sürümünde desteklenmiyor"
        case .creationFailed: "Sanal ekran oluşturulamadı"
        case .mirrorFailed: "Ekran aynalama başarısız oldu"
        }
    }
}

final class VirtualDisplayService: VirtualDisplayServicing {
    private var retainedDisplays: [CGDirectDisplayID: CGVirtualDisplay] = [:]
    private var serialCounter: UInt = 0

    var isAvailable: Bool {
        NSClassFromString("CGVirtualDisplay") != nil
    }

    func createDisplay(name: String, pointWidth: Int, pointHeight: Int, refreshRate: Double) throws -> CGDirectDisplayID {
        guard isAvailable else { throw VirtualDisplayError.unavailable }
        serialCounter += 1
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.name = name
        descriptor.queue = DispatchQueue.main
        descriptor.maxPixelsWide = UInt(pointWidth * 2)
        descriptor.maxPixelsHigh = UInt(pointHeight * 2)
        descriptor.sizeInMillimeters = CGSize(width: 600, height: 340)
        descriptor.whitePoint = CGPoint(x: 0.3128, y: 0.3292)
        descriptor.redPrimary = CGPoint(x: 0.6797, y: 0.3203)
        descriptor.greenPrimary = CGPoint(x: 0.2109, y: 0.7109)
        descriptor.bluePrimary = CGPoint(x: 0.1494, y: 0.0615)
        descriptor.vendorID = UInt(DisplayService.virtualVendorID)
        descriptor.productID = UInt(pointWidth)
        descriptor.serialNum = serialCounter
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { throw VirtualDisplayError.creationFailed }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 1
        guard let mode = CGVirtualDisplayMode(width: UInt(pointWidth * 2), height: UInt(pointHeight * 2), refreshRate: refreshRate) else {
            throw VirtualDisplayError.creationFailed
        }
        settings.modes = [mode]
        guard display.apply(settings) else { throw VirtualDisplayError.creationFailed }
        retainedDisplays[display.displayID] = display
        return display.displayID
    }

    func mirror(physical: CGDirectDisplayID, onto virtualID: CGDirectDisplayID) throws {
        try configureMirror(physical: physical, target: virtualID)
    }

    func unmirror(physical: CGDirectDisplayID) throws {
        try configureMirror(physical: physical, target: kCGNullDirectDisplay)
    }

    private func configureMirror(physical: CGDirectDisplayID, target: CGDirectDisplayID) throws {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else {
            throw VirtualDisplayError.mirrorFailed
        }
        guard CGConfigureDisplayMirrorOfDisplay(config, physical, target) == .success else {
            CGCancelDisplayConfiguration(config)
            throw VirtualDisplayError.mirrorFailed
        }
        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            throw VirtualDisplayError.mirrorFailed
        }
    }

    func destroyDisplay(_ id: CGDirectDisplayID) {
        retainedDisplays.removeValue(forKey: id)
    }
}

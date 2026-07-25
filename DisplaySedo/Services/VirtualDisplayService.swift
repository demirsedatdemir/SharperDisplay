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
        for attempt in 0..<3 {
            if attempt > 0 { usleep(300_000) }
            serialCounter += 1
            if let display = buildDisplay(name: name, pointWidth: pointWidth, pointHeight: pointHeight, refreshRate: refreshRate, serial: serialCounter) {
                retainedDisplays[display.displayID] = display
                return display.displayID
            }
        }
        throw VirtualDisplayError.creationFailed
    }

    private func buildDisplay(name: String, pointWidth: Int, pointHeight: Int, refreshRate: Double, serial: UInt) -> CGVirtualDisplay? {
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
        descriptor.serialNum = serial
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { return nil }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 1
        guard let mode = CGVirtualDisplayMode(width: UInt(pointWidth * 2), height: UInt(pointHeight * 2), refreshRate: refreshRate) else {
            return nil
        }
        settings.modes = [mode]
        guard display.apply(settings) else { return nil }
        return display
    }

    func mirror(physical: CGDirectDisplayID, onto virtualID: CGDirectDisplayID) throws {
        for attempt in 0..<4 {
            if attempt > 0 { usleep(500_000) }
            if configureMirror(physical: physical, target: virtualID) == .success {
                return
            }
        }
        throw VirtualDisplayError.mirrorFailed
    }

    func unmirror(physical: CGDirectDisplayID) throws {
        guard configureMirror(physical: physical, target: kCGNullDirectDisplay) == .success else {
            throw VirtualDisplayError.mirrorFailed
        }
    }

    private func configureMirror(physical: CGDirectDisplayID, target: CGDirectDisplayID) -> CGError {
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success else { return begin }
        let configure = CGConfigureDisplayMirrorOfDisplay(config, physical, target)
        guard configure == .success else {
            CGCancelDisplayConfiguration(config)
            return configure
        }
        return CGCompleteDisplayConfiguration(config, .permanently)
    }

    func destroyDisplay(_ id: CGDirectDisplayID) {
        retainedDisplays.removeValue(forKey: id)
    }
}

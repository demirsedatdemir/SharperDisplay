import CoreGraphics
import Foundation

protocol VirtualDisplayServicing {
    var isAvailable: Bool { get }
    func createDisplay(name: String, pointSizes: [HiDPIOption], refreshRate: Double) throws -> CGDirectDisplayID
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

    var isAvailable: Bool {
        NSClassFromString("CGVirtualDisplay") != nil
    }

    func createDisplay(name: String, pointSizes: [HiDPIOption], refreshRate: Double) throws -> CGDirectDisplayID {
        guard isAvailable else { throw VirtualDisplayError.unavailable }
        guard !pointSizes.isEmpty else { throw VirtualDisplayError.creationFailed }
        for attempt in 0..<3 {
            if attempt > 0 { usleep(300_000) }
            if let display = buildDisplay(name: name, pointSizes: pointSizes, refreshRate: refreshRate) {
                retainedDisplays[display.displayID] = display
                return display.displayID
            }
        }
        throw VirtualDisplayError.creationFailed
    }

    private func buildDisplay(name: String, pointSizes: [HiDPIOption], refreshRate: Double) -> CGVirtualDisplay? {
        let maxWidth = pointSizes.map(\.pointWidth).max() ?? 0
        let maxHeight = pointSizes.map(\.pointHeight).max() ?? 0
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.name = name
        descriptor.queue = DispatchQueue.global(qos: .userInteractive)
        descriptor.maxPixelsWide = UInt(maxWidth * 2)
        descriptor.maxPixelsHigh = UInt(maxHeight * 2)
        let diagonal = Double(maxWidth * maxWidth + maxHeight * maxHeight).squareRoot()
        let ratio = (24.0 * 25.4) / diagonal
        descriptor.sizeInMillimeters = CGSize(width: Double(maxWidth) * ratio, height: Double(maxHeight) * ratio)
        descriptor.whitePoint = CGPoint(x: 0.950, y: 1.000)
        descriptor.redPrimary = CGPoint(x: 0.454, y: 0.242)
        descriptor.greenPrimary = CGPoint(x: 0.353, y: 0.674)
        descriptor.bluePrimary = CGPoint(x: 0.157, y: 0.084)
        descriptor.vendorID = UInt(DisplayService.virtualVendorID)
        descriptor.productID = UInt(min(maxWidth, 0xFFFF))
        descriptor.serialNum = UInt.random(in: 1...UInt(UInt32.max))
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { return nil }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 1
        let modes = pointSizes.compactMap {
            CGVirtualDisplayMode(width: UInt($0.pointWidth * 2), height: UInt($0.pointHeight * 2), refreshRate: refreshRate)
        }
        guard modes.count == pointSizes.count else { return nil }
        settings.modes = modes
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

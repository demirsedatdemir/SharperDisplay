import CoreGraphics
import Foundation
import IOKit

enum BrightnessBackend: String {
    case hardware
    case software
}

protocol BrightnessServicing {
    func backend(for displayID: CGDirectDisplayID) -> BrightnessBackend
    func setLevel(_ level: Double, on displayID: CGDirectDisplayID)
    func reset(_ displayID: CGDirectDisplayID)
}

final class BrightnessService: BrightnessServicing {
    private let hardware = HardwareBrightness()
    private var backends: [CGDirectDisplayID: BrightnessBackend] = [:]

    func backend(for displayID: CGDirectDisplayID) -> BrightnessBackend {
        if let known = backends[displayID] { return known }
        let resolved: BrightnessBackend = hardware.isAvailable(for: displayID) ? .hardware : .software
        backends[displayID] = resolved
        return resolved
    }

    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) {
        let clamped = BrightnessMath.clamp(level)
        if backend(for: displayID) == .hardware, hardware.setLevel(clamped, on: displayID) {
            return
        }
        backends[displayID] = .software
        applyGamma(clamped, on: displayID)
    }

    func reset(_ displayID: CGDirectDisplayID) {
        if backend(for: displayID) == .hardware {
            _ = hardware.setLevel(1.0, on: displayID)
        }
        applyGamma(1.0, on: displayID)
    }

    private func applyGamma(_ level: Double, on displayID: CGDirectDisplayID) {
        let value = Float(level)
        CGSetDisplayTransferByFormula(displayID, 0, value, 1, 0, value, 1, 0, value, 1)
    }
}

private enum DDC {
    static let chipAddress: UInt32 = 0x37
    static let dataAddress: UInt32 = 0x51
    static let sourceAddress: UInt8 = 0x51
    static let destinationAddress: UInt8 = 0x6E
    static let brightnessCode: UInt8 = 0x10
    static let setLength: UInt8 = 0x84
    static let setOpcode: UInt8 = 0x03
    static let getLength: UInt8 = 0x82
    static let getOpcode: UInt8 = 0x01
    static let replyOpcode: UInt8 = 0x02
    static let replyDelay: UInt32 = 40_000
    static let replyLength = 12
    static let edidIdentityRange = 8..<16
}

private final class HardwareBrightness {
    private var services: [CGDirectDisplayID: IOAVService] = [:]
    private var maxima: [CGDirectDisplayID: UInt16] = [:]
    private var unsupported: Set<CGDirectDisplayID> = []

    func isAvailable(for displayID: CGDirectDisplayID) -> Bool {
        guard !unsupported.contains(displayID) else { return false }
        guard let service = service(for: displayID) else {
            unsupported.insert(displayID)
            return false
        }
        guard let reading = read(vcp: DDC.brightnessCode, from: service) else {
            unsupported.insert(displayID)
            return false
        }
        maxima[displayID] = reading.maxValue
        return true
    }

    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) -> Bool {
        guard let service = service(for: displayID) else { return false }
        let maxValue = maxima[displayID] ?? 100
        let target = UInt16((Double(maxValue) * BrightnessMath.clamp(level)).rounded())
        return write(vcp: DDC.brightnessCode, value: target, to: service)
    }

    private func service(for displayID: CGDirectDisplayID) -> IOAVService? {
        if let cached = services[displayID] { return cached }
        guard let edid = Self.edid(for: displayID) else { return nil }
        guard let match = Self.externalServices().first(where: { Self.matches(edid: edid, serviceEDID: $0.edid) }) else { return nil }
        services[displayID] = match.service
        return match.service
    }

    private static func matches(edid: [UInt8], serviceEDID: [UInt8]) -> Bool {
        let range = DDC.edidIdentityRange
        guard edid.count >= range.upperBound, serviceEDID.count >= range.upperBound else { return false }
        return Array(edid[range]) == Array(serviceEDID[range])
    }

    private static func edid(for displayID: CGDirectDisplayID) -> [UInt8]? {
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        guard vendor != 0xFFFFFFFF else { return nil }
        var header = [UInt8](repeating: 0, count: 16)
        header[8] = UInt8((vendor >> 8) & 0xFF)
        header[9] = UInt8(vendor & 0xFF)
        header[10] = UInt8(model & 0xFF)
        header[11] = UInt8((model >> 8) & 0xFF)
        header[12] = UInt8(serial & 0xFF)
        header[13] = UInt8((serial >> 8) & 0xFF)
        header[14] = UInt8((serial >> 16) & 0xFF)
        header[15] = UInt8((serial >> 24) & 0xFF)
        return header
    }

    private static func externalServices() -> [(service: IOAVService, edid: [UInt8])] {
        var results: [(IOAVService, [UInt8])] = []
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else {
            return results
        }
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            defer { entry = IOIteratorNext(iterator) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard location == "External", let service = IOAVServiceCreateWithService(kCFAllocatorDefault, entry) else { continue }
            var edidRef: Unmanaged<CFData>?
            guard IOAVServiceCopyEDID(service, &edidRef) == KERN_SUCCESS,
                  let data = edidRef?.takeRetainedValue() as Data?
            else { continue }
            results.append((service, [UInt8](data)))
        }
        IOObjectRelease(iterator)
        return results
    }

    private func write(vcp: UInt8, value: UInt16, to service: IOAVService) -> Bool {
        let payload: [UInt8] = [DDC.setLength, DDC.setOpcode, vcp, UInt8(value >> 8), UInt8(value & 0xFF)]
        return send(payload, checksumSeed: DDC.destinationAddress ^ DDC.sourceAddress, to: service)
    }

    private func read(vcp: UInt8, from service: IOAVService) -> (current: UInt16, maxValue: UInt16)? {
        let payload: [UInt8] = [DDC.getLength, DDC.getOpcode, vcp]
        guard send(payload, checksumSeed: DDC.destinationAddress, to: service) else { return nil }
        usleep(DDC.replyDelay)
        var reply = [UInt8](repeating: 0, count: DDC.replyLength)
        guard IOAVServiceReadI2C(service, DDC.chipAddress, DDC.dataAddress, &reply, UInt32(reply.count)) == KERN_SUCCESS,
              reply[2] == DDC.replyOpcode, reply[4] == vcp
        else { return nil }
        let maxValue = UInt16(reply[6]) << 8 | UInt16(reply[7])
        let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
        guard maxValue > 0 else { return nil }
        return (current, maxValue)
    }

    private func send(_ payload: [UInt8], checksumSeed: UInt8, to service: IOAVService) -> Bool {
        var packet = payload
        packet.append(payload.reduce(checksumSeed, ^))
        return IOAVServiceWriteI2C(service, DDC.chipAddress, DDC.dataAddress, &packet, UInt32(packet.count)) == KERN_SUCCESS
    }
}

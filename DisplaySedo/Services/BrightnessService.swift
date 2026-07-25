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
        guard let reading = read(vcp: 0x10, from: service) else {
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
        return write(vcp: 0x10, value: target, to: service)
    }

    private func service(for displayID: CGDirectDisplayID) -> IOAVService? {
        if let cached = services[displayID] { return cached }
        guard let edid = Self.edid(for: displayID) else { return nil }
        guard let match = Self.externalServices().first(where: { Self.matches(edid: edid, serviceEDID: $0.edid) }) else { return nil }
        services[displayID] = match.service
        return match.service
    }

    private static func matches(edid: [UInt8], serviceEDID: [UInt8]) -> Bool {
        guard edid.count >= 16, serviceEDID.count >= 16 else { return false }
        return Array(edid[8..<16]) == Array(serviceEDID[8..<16])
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
        var packet: [UInt8] = [0x84, 0x03, vcp, UInt8(value >> 8), UInt8(value & 0xFF)]
        var checksum: UInt8 = 0x6E ^ 0x51
        for byte in packet { checksum ^= byte }
        packet.append(checksum)
        return IOAVServiceWriteI2C(service, 0x37, 0x51, &packet, UInt32(packet.count)) == KERN_SUCCESS
    }

    private func read(vcp: UInt8, from service: IOAVService) -> (current: UInt16, maxValue: UInt16)? {
        var request: [UInt8] = [0x82, 0x01, vcp]
        var checksum: UInt8 = 0x6E
        for byte in request { checksum ^= byte }
        request.append(checksum)
        guard IOAVServiceWriteI2C(service, 0x37, 0x51, &request, UInt32(request.count)) == KERN_SUCCESS else {
            return nil
        }
        usleep(40000)
        var reply = [UInt8](repeating: 0, count: 12)
        guard IOAVServiceReadI2C(service, 0x37, 0x51, &reply, UInt32(reply.count)) == KERN_SUCCESS,
              reply[2] == 0x02, reply[4] == vcp
        else { return nil }
        let maxValue = UInt16(reply[6]) << 8 | UInt16(reply[7])
        let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
        guard maxValue > 0 else { return nil }
        return (current, maxValue)
    }
}

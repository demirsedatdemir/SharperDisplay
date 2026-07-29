import AppKit
import ApplicationServices
import CoreGraphics
import os

enum MediaKey {
    case brightnessUp
    case brightnessDown
}

@MainActor
final class MediaKeyMonitor {
    private static let systemDefinedType: UInt32 = 14
    private static let auxControlSubtype: Int16 = 8
    private static let brightnessUpKeyCodes: Set<Int64> = [144, 105]
    private static let brightnessDownKeyCodes: Set<Int64> = [145, 107]
    private static let log = Logger(subsystem: "com.sedo.SharperDisplay", category: "keys")

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let handler: (MediaKey) -> Bool

    init(handler: @escaping (MediaKey) -> Bool) {
        self.handler = handler
    }

    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        guard isTrusted else {
            Self.log.notice("event tap not started: process is not AX trusted")
            return false
        }
        let mask = CGEventMask(1 << Self.systemDefinedType) | CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<MediaKeyMonitor>.fromOpaque(context).takeUnretainedValue()
                return MainActor.assumeIsolated { monitor.process(type: type, event: event) }
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.log.error("CGEvent.tapCreate failed despite AX trust (stale permission?)")
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        runLoopSource = source
        Self.log.notice("event tap active")
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
    }

    private func process(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }
        if type == .keyDown {
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            let key: MediaKey
            if Self.brightnessUpKeyCodes.contains(code) {
                key = .brightnessUp
            } else if Self.brightnessDownKeyCodes.contains(code) {
                key = .brightnessDown
            } else {
                return Unmanaged.passUnretained(event)
            }
            let consumed = handler(key)
            Self.log.notice("remapped brightness key \(code) consumed=\(consumed)")
            return consumed ? nil : Unmanaged.passUnretained(event)
        }
        guard type.rawValue == Self.systemDefinedType,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == Self.auxControlSubtype
        else { return Unmanaged.passUnretained(event) }
        let data = nsEvent.data1
        let keyCode = Int32((data & 0xFFFF_0000) >> 16)
        let keyFlags = data & 0x0000_FFFF
        let isKeyDown = ((keyFlags & 0xFF00) >> 8) == 0x0A
        guard isKeyDown else { return Unmanaged.passUnretained(event) }
        let key: MediaKey
        switch keyCode {
        case 2: key = .brightnessUp
        case 3: key = .brightnessDown
        default: return Unmanaged.passUnretained(event)
        }
        let consumed = handler(key)
        Self.log.notice("brightness key \(keyCode) consumed=\(consumed)")
        return consumed ? nil : Unmanaged.passUnretained(event)
    }
}

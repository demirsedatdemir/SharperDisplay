import Foundation

protocol KeyRemapping {
    @discardableResult
    func install() -> Bool
    @discardableResult
    func remove() -> Bool
}

final class KeyRemapService: KeyRemapping {
    private let mapping = """
    {"UserKeyMapping":[\
    {"HIDKeyboardModifierMappingSrc":0xFF00000020,"HIDKeyboardModifierMappingDst":0x700000068},\
    {"HIDKeyboardModifierMappingSrc":0xC0000006F,"HIDKeyboardModifierMappingDst":0x700000068},\
    {"HIDKeyboardModifierMappingSrc":0xFF00000021,"HIDKeyboardModifierMappingDst":0x700000069},\
    {"HIDKeyboardModifierMappingSrc":0xC00000070,"HIDKeyboardModifierMappingDst":0x700000069}]}
    """

    @discardableResult
    func install() -> Bool {
        run(arguments: ["property", "--set", mapping])
    }

    @discardableResult
    func remove() -> Bool {
        run(arguments: ["property", "--set", #"{"UserKeyMapping":[]}"#])
    }

    private func run(arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}

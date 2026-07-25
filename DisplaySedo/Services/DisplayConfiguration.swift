import CoreGraphics

enum DisplayConfiguration {
    private static let maximumDisplays: UInt32 = 16

    static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(maximumDisplays))
        guard CGGetOnlineDisplayList(maximumDisplays, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    static func perform(_ changes: (CGDisplayConfigRef?) -> CGError) -> CGError {
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success else { return begin }
        let result = changes(config)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            return result
        }
        return CGCompleteDisplayConfiguration(config, .permanently)
    }
}

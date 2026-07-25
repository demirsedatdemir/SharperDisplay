import Foundation

struct DisplayPreference: Codable, Equatable {
    enum Method: String, Codable {
        case systemMode
        case virtualMirror
    }

    struct OriginalMode: Codable, Equatable {
        let pointWidth: Int
        let pointHeight: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let refreshRate: Double
    }

    let method: Method
    let pointWidth: Int
    let pointHeight: Int
    var original: OriginalMode? = nil
}

extension DisplayPreference {
    init(option: HiDPIOption, method: Method, original: ModeInfo?) {
        self.init(
            method: method,
            pointWidth: option.pointWidth,
            pointHeight: option.pointHeight,
            original: original.map(OriginalMode.init(mode:))
        )
    }
}

extension DisplayPreference.OriginalMode {
    init(mode: ModeInfo) {
        self.init(
            pointWidth: mode.pointWidth,
            pointHeight: mode.pointHeight,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate
        )
    }
}

extension ModeInfo {
    init(stored: DisplayPreference.OriginalMode) {
        self.init(
            pointWidth: stored.pointWidth,
            pointHeight: stored.pointHeight,
            pixelWidth: stored.pixelWidth,
            pixelHeight: stored.pixelHeight,
            refreshRate: stored.refreshRate,
            cgMode: nil
        )
    }
}

final class PreferenceStore {
    private let preferencesKey = "displayPreferences"
    private let brightnessKey = "displayBrightness"
    private let keyTakeoverKey = "brightnessKeyTakeover"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var keyTakeoverEnabled: Bool {
        get { defaults.object(forKey: keyTakeoverKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: keyTakeoverKey) }
    }

    func preference(for uuid: String) -> DisplayPreference? {
        allPreferences()[uuid]
    }

    func set(_ preference: DisplayPreference?, for uuid: String) {
        var map = allPreferences()
        map[uuid] = preference
        guard let data = try? JSONEncoder().encode(map) else { return }
        defaults.set(data, forKey: preferencesKey)
    }

    func brightness(for uuid: String) -> Double? {
        allBrightness()[uuid]
    }

    func setBrightness(_ level: Double?, for uuid: String) {
        var map = allBrightness()
        map[uuid] = level
        defaults.set(map, forKey: brightnessKey)
    }

    private func allPreferences() -> [String: DisplayPreference] {
        guard let data = defaults.data(forKey: preferencesKey),
              let map = try? JSONDecoder().decode([String: DisplayPreference].self, from: data)
        else { return [:] }
        return map
    }

    private func allBrightness() -> [String: Double] {
        defaults.dictionary(forKey: brightnessKey) as? [String: Double] ?? [:]
    }
}

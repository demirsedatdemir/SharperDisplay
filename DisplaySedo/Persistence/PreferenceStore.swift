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

final class PreferenceStore {
    private let defaults: UserDefaults
    private let key = "displayPreferences"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func preference(for uuid: String) -> DisplayPreference? {
        allPreferences()[uuid]
    }

    func set(_ preference: DisplayPreference?, for uuid: String) {
        var map = allPreferences()
        map[uuid] = preference
        guard let data = try? JSONEncoder().encode(map) else { return }
        defaults.set(data, forKey: key)
    }

    private func allPreferences() -> [String: DisplayPreference] {
        guard let data = defaults.data(forKey: key),
              let map = try? JSONDecoder().decode([String: DisplayPreference].self, from: data)
        else { return [:] }
        return map
    }
}

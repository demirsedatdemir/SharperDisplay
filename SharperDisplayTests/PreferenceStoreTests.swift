import XCTest
@testable import SharperDisplay

final class PreferenceStoreTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "PreferenceStoreTests")
        defaults.removePersistentDomain(forName: "PreferenceStoreTests")
    }

    func testRoundTrip() {
        let store = PreferenceStore(defaults: defaults)
        let preference = DisplayPreference(method: .virtualMirror, pointWidth: 1920, pointHeight: 1080)
        store.set(preference, for: "uuid-1")
        XCTAssertEqual(store.preference(for: "uuid-1"), preference)
    }

    func testMissingPreferenceReturnsNil() {
        let store = PreferenceStore(defaults: defaults)
        XCTAssertNil(store.preference(for: "unknown"))
    }

    func testSetNilRemovesPreference() {
        let store = PreferenceStore(defaults: defaults)
        store.set(DisplayPreference(method: .systemMode, pointWidth: 1920, pointHeight: 1080), for: "uuid-1")
        store.set(nil, for: "uuid-1")
        XCTAssertNil(store.preference(for: "uuid-1"))
    }

    func testRoundTripWithOriginalMode() {
        let store = PreferenceStore(defaults: defaults)
        var preference = DisplayPreference(method: .systemMode, pointWidth: 1920, pointHeight: 1080)
        preference.original = DisplayPreference.OriginalMode(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60)
        store.set(preference, for: "uuid-1")
        XCTAssertEqual(store.preference(for: "uuid-1"), preference)
    }
}

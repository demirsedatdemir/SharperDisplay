import SwiftUI

@main
struct SharperDisplayApp: App {
    @StateObject private var controller: HiDPIController
    @StateObject private var brightness: BrightnessController

    init() {
        let displayService = DisplayService()
        let store = PreferenceStore()
        let controller = HiDPIController(
            displayService: displayService,
            virtualService: VirtualDisplayService(),
            store: store
        )
        let brightness = BrightnessController(
            displayService: displayService,
            brightnessService: BrightnessService(),
            systemBrightness: SystemBrightness(),
            keyRemap: KeyRemapService(),
            osd: OSDService(),
            store: store
        )
        controller.start()
        brightness.start()
        _controller = StateObject(wrappedValue: controller)
        _brightness = StateObject(wrappedValue: brightness)
    }

    var body: some Scene {
        MenuBarExtra("SharperDisplay", systemImage: "display") {
            MenuBarView(controller: controller, brightness: brightness)
        }
        .menuBarExtraStyle(.window)
    }
}

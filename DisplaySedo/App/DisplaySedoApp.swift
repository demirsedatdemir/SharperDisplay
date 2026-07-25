import SwiftUI

@main
struct DisplaySedoApp: App {
    @StateObject private var controller: HiDPIController

    init() {
        let controller = HiDPIController(
            displayService: DisplayService(),
            virtualService: VirtualDisplayService(),
            store: PreferenceStore()
        )
        controller.start()
        _controller = StateObject(wrappedValue: controller)
    }

    var body: some Scene {
        MenuBarExtra("DisplaySedo", systemImage: "display") {
            MenuBarView(controller: controller)
        }
        .menuBarExtraStyle(.window)
    }
}

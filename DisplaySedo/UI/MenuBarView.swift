import SwiftUI

struct MenuBarView: View {
    @ObservedObject var controller: HiDPIController

    var body: some View {
        if controller.displays.isEmpty {
            Text("Bağlı ekran yok")
        }
        ForEach(controller.displays) { display in
            Section(display.name) {
                ForEach(controller.options(for: display)) { option in
                    Button {
                        controller.apply(option, to: display)
                    } label: {
                        if controller.activeOptions[display.uuid] == option {
                            Label("\(option.pointWidth) × \(option.pointHeight) HiDPI", systemImage: "checkmark")
                        } else {
                            Text("\(option.pointWidth) × \(option.pointHeight) HiDPI")
                        }
                    }
                }
                if controller.activeOptions[display.uuid] != nil {
                    Button("Varsayılana Dön") {
                        controller.revert(display)
                    }
                }
            }
        }
        if let lastError = controller.lastError {
            Divider()
            Text("Hata: \(lastError)")
        }
        Divider()
        Button("Çıkış") {
            NSApplication.shared.terminate(nil)
        }
    }
}

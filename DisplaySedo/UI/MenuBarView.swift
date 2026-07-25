import SwiftUI

struct MenuBarView: View {
    @ObservedObject var controller: HiDPIController
    @ObservedObject var brightness: BrightnessController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if controller.displays.isEmpty {
                Text("Bağlı ekran yok")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            }
            ForEach(controller.displays) { display in
                DisplayPanelSection(controller: controller, brightness: brightness, display: display)
            }
            if !brightness.keysEnabled, !controller.displays.isEmpty {
                Button {
                    brightness.retryKeyCapture()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Label("Parlaklık tuşları için erişilebilirlik izni gerekli — ayarları aç", systemImage: "lock.shield")
                        .font(.caption)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.orange)
            }
            if let lastError = controller.lastError {
                Label(lastError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Divider()
            Toggle(isOn: Binding(
                get: { brightness.keyTakeoverEnabled },
                set: { brightness.setKeyTakeover($0) }
            )) {
                Label("Parlaklık tuşlarını devral", systemImage: "keyboard")
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            Divider()
            HStack {
                Text("DisplaySedo")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Çıkış")
            }
        }
        .padding(14)
        .frame(width: 320)
    }
}

struct DisplayPanelSection: View {
    @ObservedObject var controller: HiDPIController
    @ObservedObject var brightness: BrightnessController
    let display: DisplayInfo
    @State private var sliderIndex: Double = 0

    private var options: [HiDPIOption] {
        controller.options(for: display).sorted { $0.pointWidth < $1.pointWidth }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: display.id == CGMainDisplayID() ? "menubar.dock.rectangle" : "display")
                Text(display.name)
                    .fontWeight(.semibold)
                Spacer()
                if controller.preparing.contains(display.uuid) {
                    ProgressView()
                        .controlSize(.small)
                        .help("HiDPI hazırlanıyor")
                }
                Toggle("HiDPI", isOn: hiDPIBinding)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .help("HiDPI aç/kapat")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.07)))

            HStack {
                Text(brightness.backend(for: display) == .hardware ? "Parlaklık" : "Parlaklık (Yazılım)")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(BrightnessMath.percentage(brightness.level(for: display)))%")
                    .monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, 4)

            HStack(spacing: 10) {
                Image(systemName: "sun.max")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { brightness.level(for: display) },
                        set: { brightness.setLevel($0, for: display) }
                    ),
                    in: BrightnessMath.minimum...BrightnessMath.maximum
                )
            }
            .padding(.horizontal, 4)

            HStack {
                Text("Çözünürlük")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(resolutionLabel)
                    .monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, 4)

            if options.count > 1 {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.backward.and.arrow.down.forward")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $sliderIndex, in: 0...Double(options.count - 1), step: 1) { editing in
                        if !editing {
                            applySelection()
                        }
                    }
                }
                .padding(.horizontal, 4)
            }

        }
        .onAppear { syncSlider() }
        .onChange(of: controller.activeOptions[display.uuid]) { syncSlider() }
        .onChange(of: controller.displays) { syncSlider() }
    }

    private var hiDPIBinding: Binding<Bool> {
        Binding(
            get: { controller.activeOptions[display.uuid] != nil },
            set: { enabled in
                if enabled {
                    if let option = selectedOption() ?? controller.currentPointSize(for: display) {
                        controller.apply(option, to: display)
                    }
                } else {
                    controller.revert(display)
                }
            }
        )
    }

    private var resolutionLabel: String {
        let selected = selectedOption()
        if let current = controller.currentPointSize(for: display), selected == nil || selected == current {
            return "\(current.pointWidth) × \(current.pointHeight)"
        }
        if let selected {
            return "\(selected.pointWidth) × \(selected.pointHeight)"
        }
        return "—"
    }

    private func selectedOption() -> HiDPIOption? {
        let list = options
        guard !list.isEmpty else { return nil }
        let index = min(max(Int(sliderIndex.rounded()), 0), list.count - 1)
        return list[index]
    }

    private func applySelection() {
        guard let option = selectedOption() else { return }
        if option == controller.currentPointSize(for: display), controller.activeOptions[display.uuid] == nil {
            return
        }
        controller.apply(option, to: display)
    }

    private func syncSlider() {
        let list = options
        guard !list.isEmpty else { return }
        let current = controller.activeOptions[display.uuid] ?? controller.currentPointSize(for: display)
        if let current, let index = list.firstIndex(where: { $0 == current }) {
            sliderIndex = Double(index)
        } else if let current, let index = list.lastIndex(where: { $0.pointWidth <= current.pointWidth }) {
            sliderIndex = Double(index)
        } else {
            sliderIndex = Double(list.count - 1)
        }
    }
}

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
                permissionButton
            }
            if let lastError = controller.lastError {
                Label(lastError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Divider()
            keyTakeoverToggle
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 320)
    }

    private var permissionButton: some View {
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

    private var keyTakeoverToggle: some View {
        Toggle(isOn: Binding(
            get: { brightness.keyTakeoverEnabled },
            set: { brightness.setKeyTakeover($0) }
        )) {
            Label("Parlaklık tuşlarını devral", systemImage: "keyboard")
                .font(.caption)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }

    private var footer: some View {
        HStack {
            Text("SharperDisplay")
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
}

struct DisplayPanelSection: View {
    @ObservedObject var controller: HiDPIController
    @ObservedObject var brightness: BrightnessController
    let display: DisplayInfo

    @State private var options: [HiDPIOption] = []
    @State private var sliderIndex: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            ValueRow(
                title: brightness.backend(for: display) == .hardware ? "Parlaklık" : "Parlaklık (Yazılım)",
                value: "\(BrightnessMath.percentage(brightness.level(for: display)))%"
            )
            SliderRow(icon: "sun.max") {
                Slider(
                    value: Binding(
                        get: { brightness.level(for: display) },
                        set: { brightness.setLevel($0, for: display) }
                    ),
                    in: BrightnessMath.minimum...BrightnessMath.maximum
                )
            }
            ValueRow(title: "Çözünürlük", value: resolutionLabel)
            if options.count > 1 {
                SliderRow(icon: "arrow.up.backward.and.arrow.down.forward") {
                    Slider(value: $sliderIndex, in: 0...Double(options.count - 1), step: 1) { editing in
                        if !editing {
                            applySelection()
                        }
                    }
                }
            }
        }
        .onAppear { reload() }
        .onChange(of: controller.activeOptions[display.uuid]) { reload() }
        .onChange(of: controller.displays) { reload() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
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
    }

    private var hiDPIBinding: Binding<Bool> {
        Binding(
            get: { controller.activeOptions[display.uuid] != nil },
            set: { enabled in
                if enabled {
                    if let option = selectedOption ?? controller.currentPointSize(for: display) {
                        controller.apply(option, to: display)
                    }
                } else {
                    controller.revert(display)
                }
            }
        )
    }

    private var resolutionLabel: String {
        let selected = selectedOption
        if let current = controller.currentPointSize(for: display), selected == nil || selected == current {
            return "\(current.pointWidth) × \(current.pointHeight)"
        }
        if let selected {
            return "\(selected.pointWidth) × \(selected.pointHeight)"
        }
        return "—"
    }

    private var selectedOption: HiDPIOption? {
        guard !options.isEmpty else { return nil }
        let index = min(max(Int(sliderIndex.rounded()), 0), options.count - 1)
        return options[index]
    }

    private func applySelection() {
        guard let option = selectedOption else { return }
        if option == controller.currentPointSize(for: display), controller.activeOptions[display.uuid] == nil {
            return
        }
        controller.apply(option, to: display)
    }

    private func reload() {
        options = controller.options(for: display).sorted { $0.pointWidth < $1.pointWidth }
        guard !options.isEmpty else { return }
        let current = controller.activeOptions[display.uuid] ?? controller.currentPointSize(for: display)
        if let current, let index = options.firstIndex(where: { $0 == current }) {
            sliderIndex = Double(index)
        } else if let current, let index = options.lastIndex(where: { $0.pointWidth <= current.pointWidth }) {
            sliderIndex = Double(index)
        } else {
            sliderIndex = Double(options.count - 1)
        }
    }
}

private struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
        .font(.callout)
        .padding(.horizontal, 4)
    }
}

private struct SliderRow<Content: View>: View {
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            content
        }
        .padding(.horizontal, 4)
    }
}

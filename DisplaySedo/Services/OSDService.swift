import AppKit
import CoreGraphics
import SwiftUI

@MainActor
protocol OSDPresenting {
    func showBrightness(_ level: Double, on displayID: CGDirectDisplayID)
}

@MainActor
final class OSDService: OSDPresenting {
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    private let visibleSeconds: Double = 1.1
    private let fadeSeconds: Double = 0.35
    private let size = CGSize(width: 200, height: 200)
    private let bottomInset: CGFloat = 140

    func showBrightness(_ level: Double, on displayID: CGDirectDisplayID) {
        guard let screen = screen(for: displayID) else { return }
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.contentView = NSHostingView(rootView: BrightnessOSDView(level: level))
        panel.setFrame(frame(on: screen), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        scheduleHide()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isFloatingPanel = true
        return panel
    }

    private func frame(on screen: NSScreen) -> CGRect {
        let origin = CGPoint(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.minY + bottomInset
        )
        return CGRect(origin: origin, size: size)
    }

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == displayID
        } ?? NSScreen.main
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(visibleSeconds * 1_000_000_000))
            guard !Task.isCancelled, let panel = self.panel else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = self.fadeSeconds
                panel.animator().alphaValue = 0
            } completionHandler: {
                MainActor.assumeIsolated {
                    if panel.alphaValue == 0 {
                        panel.orderOut(nil)
                    }
                }
            }
        }
    }
}

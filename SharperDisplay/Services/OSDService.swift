import AppKit
import CoreGraphics
import SwiftUI

@MainActor
protocol OSDPresenting {
    func showBrightness(_ level: Double, displayName: String, on displayID: CGDirectDisplayID)
}

@MainActor
final class OSDService: OSDPresenting {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<BrightnessOSDView>?
    private var hideTask: Task<Void, Never>?
    private let visibleSeconds: Double = 1.2
    private let fadeSeconds: Double = 0.3
    private let size = BrightnessOSDView.size
    private let edgeInset: CGFloat = 17
    private let menuBarGap: CGFloat = 10

    func showBrightness(_ level: Double, displayName: String, on displayID: CGDirectDisplayID) {
        guard let screen = screen(for: displayID) else { return }
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.appearance = NSApp.effectiveAppearance
        hostingView?.rootView = BrightnessOSDView(
            level: level,
            displayName: displayName,
            drawsBackground: !usesSystemGlass
        )
        panel.setFrame(frame(on: screen), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        scheduleHide()
    }

    private var usesSystemGlass: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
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
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isFloatingPanel = true
        panel.appearance = NSApp.effectiveAppearance

        let hosting = NSHostingView(
            rootView: BrightnessOSDView(level: 1, displayName: "", drawsBackground: !usesSystemGlass)
        )
        hosting.frame = CGRect(origin: .zero, size: size)
        hostingView = hosting

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: CGRect(origin: .zero, size: size))
            glass.cornerRadius = BrightnessOSDView.cornerRadius
            glass.style = .regular
            glass.contentView = hosting
            panel.contentView = glass
        } else {
            panel.contentView = hosting
        }
        return panel
    }

    private func frame(on screen: NSScreen) -> CGRect {
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let origin = CGPoint(
            x: screen.frame.maxX - size.width - edgeInset,
            y: screen.frame.maxY - menuBarHeight - menuBarGap - size.height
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

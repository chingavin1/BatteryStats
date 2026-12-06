import AppKit
import SwiftUI

@main
struct BatteryStatsApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        // Menu bar only: no Dock icon, no app switcher entry.
        application.setActivationPolicy(.accessory)
        application.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var hostingController: NSHostingController<DetailView>?
    private var visualEffect: NSVisualEffectView?
    private let viewModel = BatteryViewModel()
    private var pollTimer: Timer?
    private var identityTimer: Timer?
    private var globalClickMonitor: Any?

    private let pollInterval: TimeInterval = 5.0
    private let identityInterval: TimeInterval = 900.0
    /// Fallback panel width before the content's measured size arrives:
    /// 340 pt content + 2 x 18 pt padding.
    private let defaultPanelWidth: CGFloat = 376

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
        }

        viewModel.onUpdate = { [weak self] in
            guard let self = self else { return }
            self.updateStatusItem()
            self.resizePanelToFitContent()
        }
        viewModel.onContentSizeChange = { [weak self] _ in
            self?.resizePanelToFitContent()
        }
        viewModel.onThemeChange = { [weak self] theme in
            self?.applyTheme(theme)
        }

        // First readings immediately, then on timers.
        viewModel.refresh()
        viewModel.refreshIdentity()

        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.viewModel.refresh()
        }
        identityTimer = Timer.scheduledTimer(withTimeInterval: identityInterval, repeats: true) { [weak self] _ in
            self?.viewModel.refreshIdentity()
        }

        // Close the panel when the user clicks anywhere outside of it.
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self else { return }
            if let panel = self.panel, panel.isVisible {
                panel.orderOut(nil)
            }
        }

        updateStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        pollTimer?.invalidate()
        identityTimer?.invalidate()
    }

    // MARK: - Detail panel

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if let panel = panel, panel.isVisible {
            panel.orderOut(nil)
            return
        }
        viewModel.refresh()
        let panel = panelToShow()
        sizePanel(panel)
        positionPanel(panel, below: button)
        panel.orderFrontRegardless()
    }

    /// Builds the floating panel once: a borderless, non-activating window
    /// with the system popover material, so it looks native but — unlike
    /// NSPopover — is positioned explicitly by this app.
    private func panelToShow() -> NSPanel {
        if let existing = panel {
            return existing
        }

        let hosting = NSHostingController(rootView: DetailView(viewModel: viewModel))
        hostingController = hosting
        hosting.view.wantsLayer = true

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: defaultPanelWidth, height: 520),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let container = NSView()
        container.wantsLayer = true

        let visual = NSVisualEffectView(frame: container.bounds)
        visual.blendingMode = .behindWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.autoresizingMask = [.width, .height]
        container.addSubview(visual)
        visualEffect = visual
        applyTheme(viewModel.theme)

        hosting.view.frame = container.bounds
        hosting.view.autoresizingMask = [.width, .height]
        container.addSubview(hosting.view)

        panel.contentView = container
        self.panel = panel
        return panel
    }

    /// Places the panel just below the menu bar, horizontally centered under
    /// the status item. The vertical anchor comes from `visibleFrame` (the
    /// screen area below the menu bar) rather than the button's window, so
    /// the position stays correct even while the menu bar auto-hides or is
    /// mid-animation — NSPopover anchoring could otherwise land above the
    /// top of the screen and clip the header.
    private func positionPanel(_ panel: NSPanel, below button: NSStatusBarButton) {
        let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen = screen else { return }
        let screenFrame = screen.frame

        var originX = screenFrame.midX - panel.frame.width / 2
        if let buttonWindow = button.window {
            let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            originX = buttonRect.midX - panel.frame.width / 2
        }
        originX = min(max(originX, screenFrame.minX + 8), screenFrame.maxX - panel.frame.width - 8)

        let originY = screen.visibleFrame.maxY - 6 - panel.frame.height
        panel.setFrameOrigin(NSPoint(x: originX, y: max(originY, screenFrame.minY + 8)))
    }

    /// Sizes the panel to the SwiftUI content, clamped to the visible screen
    /// area. The top edge stays anchored, so growth extends downward.
    private func sizePanel(_ panel: NSPanel) {
        let content = viewModel.contentSize
        let width = content.width > 0 ? content.width : defaultPanelWidth
        let height = content.height > 0 ? content.height : fallbackFittingHeight()
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let maxHeight = screen.map { max($0.visibleFrame.height - 12, 200) } ?? 700
        let clampedHeight = min(height, maxHeight)
        guard abs(panel.frame.width - width) > 0.5 || abs(panel.frame.height - clampedHeight) > 0.5 else { return }
        var frame = panel.frame
        frame.size = NSSize(width: width, height: clampedHeight)
        frame.origin.y = frame.maxY - clampedHeight
        panel.setFrame(frame, display: panel.isVisible)
    }

    private func resizePanelToFitContent() {
        guard let panel = panel, panel.isVisible else { return }
        sizePanel(panel)
    }

    /// Applies the visual theme to the panel's vibrancy layer. The heavier
    /// "liquid glass" character (rim light, sheen, body tint) is drawn by
    /// SwiftUI on top; here we only adjust the corner rounding.
    private func applyTheme(_ theme: AppTheme) {
        guard let visual = visualEffect else { return }
        visual.material = .popover
        visual.layer?.cornerRadius = theme.cornerRadius
        visual.layer?.masksToBounds = true
    }

    private func fallbackFittingHeight() -> CGFloat {
        guard let hosting = hostingController else { return 520 }
        hosting.view.layoutSubtreeIfNeeded()
        let height = hosting.view.fittingSize.height
        return height > 0 ? height : 520
    }

    // MARK: - Status item

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let info = viewModel.info

        let candidates: [String]
        if let percent = info?.percent {
            let base = symbolBase(forPercent: percent)
            candidates = info?.isCharging == true ? [base + ".bolt", base] : [base]
        } else {
            candidates = ["questionmark.circle"]
        }
        for name in candidates {
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: "Battery status") {
                image.isTemplate = true
                button.image = image
                break
            }
        }

        if let percent = info?.percent {
            button.title = " \(percent)%"
        } else {
            button.title = " —"
        }
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    }

    private func symbolBase(forPercent percent: Int) -> String {
        switch percent {
        case 0..<13:
            return "battery.0"
        case 13..<26:
            return "battery.25"
        case 26..<51:
            return "battery.50"
        case 51..<76:
            return "battery.75"
        default:
            return "battery.100"
        }
    }
}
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
    private var popover: NSPopover?
    private let viewModel = BatteryViewModel()
    private var pollTimer: Timer?
    private var identityTimer: Timer?
    private var globalClickMonitor: Any?

    private let pollInterval: TimeInterval = 5.0
    private let identityInterval: TimeInterval = 900.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
        }

        viewModel.onUpdate = { [weak self] in
            self?.updateStatusItem()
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

        // Close the popover when the user clicks anywhere outside of it.
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self else { return }
            if self.popover?.isShown == true {
                self.popover?.performClose(nil)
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

    // MARK: - Popover

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if let popover = popover, popover.isShown {
            popover.performClose(sender)
            return
        }
        let popover = popoverToShow()
        viewModel.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func popoverToShow() -> NSPopover {
        if let existing = popover {
            return existing
        }
        let newPopover = NSPopover()
        newPopover.behavior = .transient
        let hostingController = NSHostingController(rootView: DetailView(viewModel: viewModel))
        newPopover.contentViewController = hostingController

        // Size the popover to the SwiftUI content, with a sane fallback.
        hostingController.view.layoutSubtreeIfNeeded()
        let fitting = hostingController.view.fittingSize
        let width = fitting.width > 0 ? fitting.width : 340
        let height = fitting.height > 0 ? fitting.height : 520
        newPopover.contentSize = NSSize(width: width, height: height)

        popover = newPopover
        return newPopover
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

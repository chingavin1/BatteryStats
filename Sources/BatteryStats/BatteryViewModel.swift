import Combine
import CoreGraphics
import Foundation

/// Owns the merged battery state, merges the three data sources, and keeps a
/// short charge-percentage history for the sparkline chart.
final class BatteryViewModel: ObservableObject {
    @Published var info: BatteryInfo?
    @Published var history: [Double] = []
    @Published var noBatteryMessage: String?

    /// Selected visual theme, persisted across launches.
    @Published var theme: AppTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "appTheme") ?? "") ?? .classic

    /// Called after every state change so the menu bar icon can update.
    var onUpdate: (() -> Void)?

    /// Called when the theme changes so the panel can update its vibrancy layer.
    var onThemeChange: ((AppTheme) -> Void)?

    /// Latest laid-out size of the detail view content, reported by
    /// DetailView so the hosting panel can size itself without guessing.
    private(set) var contentSize: CGSize = .zero

    /// Called when the content size changes (e.g. the chart section appears).
    var onContentSizeChange: ((CGSize) -> Void)?

    func reportContentSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard abs(size.width - contentSize.width) > 0.5 || abs(size.height - contentSize.height) > 0.5 else { return }
        contentSize = size
        onContentSizeChange?(size)
    }

    private let historyLimit = 240

    /// Fast refresh: live IOPS state plus the AppleSmartBattery registry node.
    /// Both reads are in-process and cheap, so this runs on the main thread.
    func refresh() {
        let live = PowerSourceReader.read()
        let smart = SmartBatteryReader.read()

        guard live != nil || smart != nil else {
            noBatteryMessage = "No internal battery detected. This may be a desktop Mac, or the battery service could not be reached."
            onUpdate?()
            return
        }
        noBatteryMessage = nil

        var merged = info ?? BatteryInfo()

        if let live = live {
            merged.percent = live.percent
            merged.isCharging = live.isCharging
            merged.isCharged = live.isCharged
            merged.onAC = live.onAC
            merged.optimizedChargingEngaged = live.optimizedChargingEngaged
            merged.adapterWatts = live.adapterWatts
            merged.timeToFullMin = live.timeToFullMin
            merged.timeToEmptyMin = live.timeToEmptyMin
            if merged.healthPercent == nil, let relative = live.relativeHealthPercent {
                merged.healthPercent = Double(relative)
            }
            if merged.condition == nil {
                merged.condition = live.reportedHealth
            }
        }

        if let smart = smart {
            merged.voltageMilliVolts = smart.voltageMilliVolts ?? merged.voltageMilliVolts
            merged.amperageMilliAmps = smart.amperageMilliAmps
            merged.temperatureC = smart.temperatureC ?? merged.temperatureC
            merged.cycles = smart.cycles ?? merged.cycles
            merged.designCapacityMAh = smart.designCapacityMAh ?? merged.designCapacityMAh
            merged.maxCapacityMAh = smart.maxCapacityMAh ?? merged.maxCapacityMAh
            merged.serialNumber = smart.serialNumber ?? merged.serialNumber
            merged.deviceName = smart.deviceName ?? merged.deviceName
            merged.manufacturer = smart.manufacturer ?? merged.manufacturer
            merged.chargePowerW = smart.chargePowerW
            if merged.timeToFullMin == nil {
                merged.timeToFullMin = smart.timeToFullMin
            }
            if merged.timeToEmptyMin == nil {
                merged.timeToEmptyMin = smart.timeToEmptyMin
            }
            if let design = merged.designCapacityMAh, design > 0, let fullCharge = merged.maxCapacityMAh {
                merged.healthPercent = min(Double(fullCharge) / Double(design) * 100.0, 100.0)
            }
        }

        merged.updatedAt = Date()
        info = merged
        recordHistory(merged.percent)
        onUpdate?()
    }

    /// Slow refresh: `system_profiler` identity/condition data. Runs in the
    /// background because system_profiler takes a couple of seconds.
    func refreshIdentity() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let identity = IdentityReader.read()
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard var merged = self.info else { return }
                if let condition = identity?.condition {
                    merged.condition = condition
                }
                if let manufacturer = identity?.manufacturer {
                    merged.manufacturer = manufacturer
                }
                if let serial = identity?.serialNumber {
                    merged.serialNumber = serial
                }
                if let deviceName = identity?.deviceName {
                    merged.deviceName = deviceName
                }
                if let cycles = identity?.cycles {
                    merged.cycles = cycles
                }
                self.info = merged
                self.onUpdate?()
            }
        }
    }

    /// Full manual refresh (Refresh button).
    func refreshAll() {
        refresh()
        refreshIdentity()
    }

    /// Switches the visual theme and persists the choice.
    func setTheme(_ newTheme: AppTheme) {
        guard newTheme != theme else { return }
        theme = newTheme
        UserDefaults.standard.set(newTheme.rawValue, forKey: "appTheme")
        onThemeChange?(newTheme)
    }

    func toggleTheme() {
        setTheme(theme == .classic ? .liquidGlass : .classic)
    }

    /// Appends a sample when the percentage changes; the chart shows recent
    /// charging / discharging steps.
    private func recordHistory(_ percent: Int?) {
        guard let percent = percent else { return }
        if let last = history.last, Int(last) == percent {
            return
        }
        history.append(Double(percent))
        if history.count > historyLimit {
            history.removeFirst(history.count - historyLimit)
        }
    }
}

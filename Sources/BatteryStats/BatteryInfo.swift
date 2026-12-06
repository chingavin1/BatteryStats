import Foundation

/// Merged, display-ready battery state.
///
/// Fields are filled from several sources (IOKit power sources API, the
/// `AppleSmartBattery` IORegistry node, and `system_profiler` as a fallback).
/// Anything a given Mac / macOS version does not expose stays `nil` and is
/// rendered as "—" in the UI.
struct BatteryInfo {
    // Live state (IOKit power sources)
    var percent: Int?
    var isCharging: Bool = false
    var isCharged: Bool = false
    var onAC: Bool = false
    var optimizedChargingEngaged: Bool = false
    var adapterWatts: Int?
    var timeToFullMin: Int?
    var timeToEmptyMin: Int?

    // Electrical (AppleSmartBattery IORegistry node)
    var voltageMilliVolts: Int?
    var amperageMilliAmps: Int?
    var temperatureC: Double?
    /// Charge power reported by the gauge itself (watts). More accurate than
    /// voltage x current on Apple Silicon while charging.
    var chargePowerW: Double?

    // Health & identity
    var cycles: Int?
    var designCapacityMAh: Int?
    var maxCapacityMAh: Int?
    var healthPercent: Double?
    var condition: String?
    var serialNumber: String?
    var deviceName: String?
    var manufacturer: String?

    var updatedAt: Date?

    /// Instantaneous power flow in watts. Positive = charging, negative =
    /// discharging. Prefers the gauge's own figure while charging.
    var powerWatts: Double? {
        if isCharging, let chargePower = chargePowerW, chargePower > 0 {
            return chargePower
        }
        guard let voltage = voltageMilliVolts, let amperage = amperageMilliAmps, voltage > 0 else {
            return nil
        }
        return Double(voltage) * Double(amperage) / 1_000_000.0
    }

    var statusText: String {
        if isCharged {
            return "Fully charged"
        }
        if isCharging {
            return optimizedChargingEngaged ? "Charging (optimized)" : "Charging"
        }
        if onAC {
            return "Plugged in"
        }
        return "On battery"
    }
}

/// Display formatting helpers. Missing values render as an em dash.
enum BatteryFormat {
    static func minutes(_ value: Int?) -> String {
        guard let value = value else { return "—" }
        let hours = value / 60
        let remainder = value % 60
        if hours > 0 {
            return "\(hours) h \(remainder) min"
        }
        return "\(value) min"
    }

    static func watts(_ value: Double?) -> String {
        guard let value = value else { return "—" }
        return String(format: "%+.1f W", value)
    }

    static func milliAmps(_ value: Int?) -> String {
        guard let value = value else { return "—" }
        return String(format: "%+d mA", value)
    }

    static func volts(_ value: Int?) -> String {
        guard let value = value else { return "—" }
        return String(format: "%.2f V", Double(value) / 1000.0)
    }

    static func celsius(_ value: Double?) -> String {
        guard let value = value else { return "—" }
        return String(format: "%.1f °C", value)
    }

    static func milliAmpHours(_ value: Int?) -> String {
        guard let value = value else { return "—" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let text = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(text) mAh"
    }

    static func percent(_ value: Double?) -> String {
        guard let value = value else { return "—" }
        return String(format: "%.1f%%", value)
    }

    static func integer(_ value: Int?) -> String {
        guard let value = value else { return "—" }
        return "\(value)"
    }

    static func text(_ value: String?) -> String {
        return value ?? "—"
    }
}

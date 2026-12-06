import Foundation
import IOKit

/// Snapshot of the `AppleSmartBattery` IORegistry node: electrical values,
/// capacities, cycle count and identity. Desktop Macs have no such node.
struct SmartSnapshot {
    var voltageMilliVolts: Int?
    var amperageMilliAmps: Int?
    var temperatureC: Double?
    var cycles: Int?
    var designCapacityMAh: Int?
    var maxCapacityMAh: Int?
    var healthPercent: Double?
    var serialNumber: String?
    var deviceName: String?
    var manufacturer: String?
    var timeToFullMin: Int?
    var timeToEmptyMin: Int?
    /// Charge power reported by the gauge itself, in watts (only set while
    /// charging; more accurate than voltage x current on Apple Silicon).
    var chargePowerW: Double?
}

/// Reads the `AppleSmartBattery` IORegistry service directly.
///
/// Keys are read one at a time rather than as a bulk property fetch: the bulk
/// path can abort the process from inside IOCFUnserializeBinary when the
/// kernel returns a malformed blob during teardown (see WhatCable #181).
///
/// Capacity units differ between Apple Silicon and Intel:
/// - Apple Silicon: `AppleRawCurrentCapacity` / `AppleRawMaxCapacity` /
///   `NominalChargeCapacity` are mAh, while `CurrentCapacity` / `MaxCapacity`
///   are percentages.
/// - Intel: `MaxCapacity` is mAh.
/// The reader below handles both via key preference plus a magnitude sanity
/// check, so no architecture detection is needed.
enum SmartBatteryReader {
    static func read() -> SmartSnapshot? {
        guard let service = batteryService() else {
            return nil
        }
        defer { IOObjectRelease(service) }

        func int(_ key: String) -> Int? {
            guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
                return nil
            }
            if let number = value as? Int {
                return number
            }
            if let number = value as? NSNumber {
                return number.intValue
            }
            return nil
        }

        func string(_ key: String) -> String? {
            guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
                return nil
            }
            return value as? String
        }

        func bool(_ key: String) -> Bool? {
            guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
                return nil
            }
            return value as? Bool
        }

        func dict(_ key: String) -> [String: Any]? {
            guard let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
                return nil
            }
            return value as? [String: Any]
        }

        // Desktop Macs report BatteryInstalled = false (or no node at all).
        if bool("BatteryInstalled") == false {
            return nil
        }

        let batteryData = dict("BatteryData")

        // Design capacity (mAh).
        let design = int("DesignCapacity") ?? batteryData?["DesignCapacity"] as? Int

        // Full-charge capacity in mAh. Prefer the raw keys (Apple Silicon);
        // fall back to NominalChargeCapacity, then to the Intel-style
        // MaxCapacity when its magnitude says it is mAh rather than a percent.
        var maxCapacity = int("AppleRawMaxCapacity")
        if maxCapacity == nil {
            maxCapacity = int("NominalChargeCapacity")
        }
        if maxCapacity == nil, let legacy = int("MaxCapacity"), legacy > 150 {
            maxCapacity = legacy
        }

        var healthPercent: Double?
        if let designCapacity = design, designCapacity > 0, let fullCharge = maxCapacity {
            healthPercent = min(Double(fullCharge) / Double(designCapacity) * 100.0, 100.0)
        }

        // Temperature: the raw `Temperature` key is in tenths of a Kelvin on
        // macOS. `VirtualTemperature` is already centi-Celsius and serves as
        // a fallback when the main reading is missing or implausible.
        var temperatureC: Double?
        if let raw = int("Temperature"), raw > 0 {
            let celsius = Double(raw) / 10.0 - 273.15
            if (0.0...100.0).contains(celsius) {
                temperatureC = celsius
            }
        }
        if temperatureC == nil, let virtual = int("VirtualTemperature") {
            let celsius = Double(virtual) / 100.0
            if (0.0...100.0).contains(celsius) {
                temperatureC = celsius
            }
        }

        // The gauge reports its own charge power (milliwatts) while charging;
        // it is the most accurate power figure on Apple Silicon.
        var chargePowerW: Double?
        let isCharging = bool("IsCharging") ?? false
        if isCharging, let power = batteryData?["BatteryPower"] as? NSNumber, power.intValue > 0 {
            chargePowerW = Double(power.intValue) / 1000.0
        }

        func positive(_ value: Int?) -> Int? {
            guard let value = value, value > 0 else { return nil }
            return value
        }

        func minutes(_ raw: Int?) -> Int? {
            guard let value = raw, value > 0, value < 65535 else { return nil }
            return value
        }

        return SmartSnapshot(
            voltageMilliVolts: positive(int("Voltage")) ?? positive(int("AppleRawBatteryVoltage")),
            amperageMilliAmps: int("Amperage"),
            temperatureC: temperatureC,
            cycles: int("CycleCount"),
            designCapacityMAh: positive(design),
            maxCapacityMAh: positive(maxCapacity),
            healthPercent: healthPercent,
            serialNumber: string("Serial") ?? string("BatterySerialNumber"),
            deviceName: string("DeviceName"),
            manufacturer: string("Manufacturer"),
            timeToFullMin: minutes(int("AvgTimeToFull")),
            timeToEmptyMin: minutes(int("AvgTimeToEmpty")),
            chargePowerW: chargePowerW
        )
    }

    private static func batteryService() -> io_service_t? {
        let matching = IOServiceMatching("AppleSmartBattery")
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        let service = IOIteratorNext(iterator)
        guard service != 0 else {
            return nil
        }
        return service
    }
}

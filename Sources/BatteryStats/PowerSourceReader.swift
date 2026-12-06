import Foundation
import IOKit.ps

/// Live charge state from the IOKit power sources (IOPS) API.
struct LiveSnapshot {
    var percent: Int
    var isCharging: Bool
    var isCharged: Bool
    var onAC: Bool
    var timeToFullMin: Int?
    var timeToEmptyMin: Int?
    var optimizedChargingEngaged: Bool
    var adapterWatts: Int?
    /// "Max Capacity" as reported by IOPS: a percentage of design capacity.
    var relativeHealthPercent: Int?
    /// Intel-only health string (e.g. "Normal") from kIOPSBatteryHealthKey.
    var reportedHealth: String?
    var name: String?
}

/// Reads the IOKit power sources API for the internal battery.
///
/// The API is C and not very Swift-friendly; the bridging below follows the
/// pattern used by production open source projects (munki, exelban/stats,
/// AlDente). Desktop Macs have no power sources and return nil.
enum PowerSourceReader {
    static func read() -> LiveSnapshot? {
        guard let powerSourcesInfo = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return nil
        }
        guard let sourcesList = IOPSCopyPowerSourcesList(powerSourcesInfo)?.takeRetainedValue() else {
            return nil
        }
        let sources = sourcesList as [CFTypeRef]
        guard !sources.isEmpty else {
            return nil
        }

        var fallback: LiveSnapshot?
        for source in sources {
            guard let descriptionRef = IOPSGetPowerSourceDescription(powerSourcesInfo, source)?.takeUnretainedValue() else {
                continue
            }
            guard let description = descriptionRef as? [String: Any] else {
                continue
            }
            guard let snapshot = snapshot(from: description) else {
                continue
            }
            if description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType {
                return snapshot
            }
            if fallback == nil {
                fallback = snapshot
            }
        }
        return fallback
    }

    private static func snapshot(from description: [String: Any]) -> LiveSnapshot? {
        guard let percent = description[kIOPSCurrentCapacityKey] as? Int else {
            return nil
        }
        guard (0...100).contains(percent) else {
            return nil
        }
        let state = description[kIOPSPowerSourceStateKey] as? String
        let externalConnected = description["External Connected"] as? Bool ?? false
        return LiveSnapshot(
            percent: percent,
            isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
            isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
            onAC: state == "AC Power" || externalConnected,
            timeToFullMin: minutes(description[kIOPSTimeToFullChargeKey]),
            timeToEmptyMin: minutes(description[kIOPSTimeToEmptyKey]),
            optimizedChargingEngaged: description["Optimized Battery Charging Engaged"] as? Int == 1,
            adapterWatts: adapterWatts(),
            relativeHealthPercent: description[kIOPSMaxCapacityKey] as? Int,
            reportedHealth: description[kIOPSBatteryHealthKey] as? String,
            name: description[kIOPSNameKey] as? String
        )
    }

    /// IOKit uses 0 / -1 / 65535 to mean "not computed yet".
    private static func minutes(_ raw: Any?) -> Int? {
        guard let value = raw as? Int else { return nil }
        guard value > 0, value < 65535 else { return nil }
        return value
    }

    /// Wattage of the connected AC adapter, when one is attached.
    private static func adapterWatts() -> Int? {
        guard let detailsRef = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() else {
            return nil
        }
        guard let details = detailsRef as? [String: Any] else {
            return nil
        }
        return details[kIOPSPowerAdapterWattsKey] as? Int
    }
}

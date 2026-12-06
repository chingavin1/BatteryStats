import Foundation

/// Identity and condition data from `system_profiler SPPowerDataType`.
///
/// `system_profiler` is slow (a couple of seconds) but stable across macOS
/// versions and models, so it is used as a low-frequency fallback for fields
/// the IORegistry node does not always expose (Condition, Manufacturer) and
/// as a secondary source for cycle count / serial.
struct IdentitySnapshot {
    var condition: String?
    var manufacturer: String?
    var serialNumber: String?
    var deviceName: String?
    var cycles: Int?
}

enum IdentityReader {
    static func read() -> IdentitySnapshot? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPPowerDataType"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            return nil
        }

        var snapshot = IdentitySnapshot()
        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            func value(after key: String) -> String? {
                guard line.hasPrefix(key) else { return nil }
                let value = String(line.dropFirst(key.count)).trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : value
            }
            if let value = value(after: "Condition:") {
                snapshot.condition = value
            }
            if let value = value(after: "Manufacturer:") {
                snapshot.manufacturer = value
            }
            if let value = value(after: "Serial Number:") {
                snapshot.serialNumber = value
            }
            if let value = value(after: "Device Name:") {
                snapshot.deviceName = value
            }
            if let value = value(after: "Cycle Count:"), let count = Int(value) {
                snapshot.cycles = count
            }
        }
        return snapshot
    }
}

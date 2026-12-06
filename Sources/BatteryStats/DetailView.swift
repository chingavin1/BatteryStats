import AppKit
import SwiftUI

/// The popover content: header, charge-history sparkline, live stats,
/// battery health and identity, and a footer with refresh / quit.
struct DetailView: View {
    @ObservedObject var viewModel: BatteryViewModel

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        return formatter
    }()

    var body: some View {
        Group {
            if let info = viewModel.info {
                content(for: info)
            } else {
                emptyState
            }
        }
        .frame(width: 340)
        .padding(16)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
            }
        )
        .onPreferenceChange(ContentHeightKey.self) { height in
            viewModel.reportContentHeight(height)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 34))
                .foregroundColor(.secondary)
            Text("No battery detected")
                .font(.headline)
            Text(viewModel.noBatteryMessage ?? "Waiting for the first reading…")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    // MARK: - Content

    @ViewBuilder
    private func content(for info: BatteryInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(for: info)
            Divider()
            if viewModel.history.count > 1 {
                chartSection
                Divider()
            }
            liveSection(for: info)
            Divider()
            healthSection(for: info)
            Divider()
            footer
        }
    }

    private func header(for info: BatteryInfo) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: statusSymbolName(for: info))
                .font(.system(size: 30))
                .foregroundColor(headerColor(for: info))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(info.percent.map { "\($0)%" } ?? "—")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(info.statusText)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                if let subtitle = subtitle(for: info) {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    private func headerColor(for info: BatteryInfo) -> Color {
        if info.isCharging {
            return .green
        }
        if info.onAC {
            return .secondary
        }
        return .primary
    }

    private func subtitle(for info: BatteryInfo) -> String? {
        var parts: [String] = []
        if let deviceName = info.deviceName {
            parts.append(deviceName)
        }
        if info.onAC, let watts = info.adapterWatts {
            parts.append("\(watts) W adapter")
        }
        if let manufacturer = info.manufacturer {
            parts.append(manufacturer)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                sectionHeader("Charge history")
                Spacer()
                if let lowest = viewModel.history.min(), let highest = viewModel.history.max() {
                    Text("\(Int(lowest))% – \(Int(highest))%")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            Sparkline(samples: viewModel.history)
                .frame(height: 44)
        }
    }

    private func liveSection(for info: BatteryInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Live")
            StatRow(label: "Power draw", value: BatteryFormat.watts(info.powerWatts))
            StatRow(label: "Current", value: BatteryFormat.milliAmps(info.amperageMilliAmps))
            StatRow(label: "Voltage", value: BatteryFormat.volts(info.voltageMilliVolts))
            StatRow(label: "Temperature", value: BatteryFormat.celsius(info.temperatureC))
            if info.isCharging {
                StatRow(label: "Time to full", value: BatteryFormat.minutes(info.timeToFullMin))
            }
            if !info.onAC {
                StatRow(label: "Time to empty", value: BatteryFormat.minutes(info.timeToEmptyMin))
            }
        }
    }

    private func healthSection(for info: BatteryInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Battery health")
            StatRow(label: "Health", value: BatteryFormat.percent(info.healthPercent))
            StatRow(label: "Cycle count", value: BatteryFormat.integer(info.cycles))
            StatRow(label: "Max capacity", value: BatteryFormat.milliAmpHours(info.maxCapacityMAh))
            StatRow(label: "Design capacity", value: BatteryFormat.milliAmpHours(info.designCapacityMAh))
            StatRow(label: "Condition", value: BatteryFormat.text(info.condition))
            StatRow(label: "Serial", value: BatteryFormat.text(info.serialNumber))
            if let manufacturer = info.manufacturer {
                StatRow(label: "Manufacturer", value: manufacturer)
            }
        }
    }

    private var footer: some View {
        HStack {
            if let updated = viewModel.info?.updatedAt {
                Text("Updated \(Self.timeFormatter.string(from: updated))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Refresh") {
                viewModel.refreshAll()
            }
            .controlSize(.small)
            Button("Quit") {
                NSApp.terminate(nil)
            }
            .controlSize(.small)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(.secondary)
    }

    private func statusSymbolName(for info: BatteryInfo) -> String {
        guard let percent = info.percent else {
            return "questionmark.circle"
        }
        let base: String
        switch percent {
        case 0..<13:
            base = "battery.0"
        case 13..<26:
            base = "battery.25"
        case 26..<51:
            base = "battery.50"
        case 51..<76:
            base = "battery.75"
        default:
            base = "battery.100"
        }
        return info.isCharging ? base + ".bolt" : base
    }
}

/// Reports the laid-out height of the detail content so the hosting panel
/// can size itself to fit — and re-fit when sections appear or disappear.
private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// A label / value row used throughout the detail view.
struct StatRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .textSelection(.enabled)
        }
        .font(.system(size: 12))
    }
}

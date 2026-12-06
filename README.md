# BatteryStats

A tiny, open source macOS menu bar app that shows the battery and charging
data CoconutBattery is known for — live charge state, power draw, voltage,
current, temperature, cycle count and battery health — in a lightweight
native app.

```
 🔋 84%  ▾
┌──────────────────────────────┐
│  🔋  84%   Charging          │
│       MacBook Pro · 96W adj… │
│──────────────────────────────│
│  CHARGE HISTORY      72% – 84%│
│       ╱═══════════╲          │
│──────────────────────────────│
│  Live                        │
│  Power draw        +12.4 W   │
│  Current           +1450 mA  │
│  Voltage           12.85 V   │
│  Temperature       31.2 °C   │
│  Time to full      1 h 12 min│
│──────────────────────────────│
│  Battery health              │
│  Health            89.3%     │
│  Cycle count       312       │
│  Max capacity      4,650 mAh │
│  Design capacity   5,226 mAh │
│  Condition         Normal    │
│  Serial            G8XK…     │
│──────────────────────────────│
│  Updated 12:03:45  Refresh   │
│                    Quit      │
└──────────────────────────────┘
```

## Features

- Menu bar icon + live charge percentage (with a charging bolt)
- Charging state, including "optimized charging" detection
- Power draw in watts (from the gauge's own figure where available),
  current (mA, signed), voltage (V) and temperature (°C)
- Time to full / time to empty estimates
- Battery health: health %, cycle count, max vs design capacity (mAh)
- Condition, serial number, manufacturer, connected adapter wattage
- A small charge-history sparkline
- 100% local: no network access, no telemetry, no accounts, no sandbox
  escape — it just reads public macOS APIs

Works on MacBook Air/Pro (Intel and Apple Silicon). Desktop Macs show
"No battery detected".

## Requirements

- macOS 12 Monterey or newer
- Xcode Command Line Tools (`xcode-select --install` if you don't have them)

## Build & run

```sh
./make_app.sh        # builds and assembles BatteryStats.app
open BatteryStats.app
```

Or run it straight from the package:

```sh
swift run -c release
```

The app is a menu bar accessory (`LSUIElement`): no Dock icon, no window —
click the menu bar item to open the detail popover.

## How it gets its data

| Source | Provides |
|---|---|
| IOKit power sources API (`IOPSCopyPowerSourcesInfo` & friends) | charge %, charging/charged state, AC state, time estimates, adapter wattage |
| IORegistry `AppleSmartBattery` node | voltage, amperage, temperature, cycle count, design/max capacity, health, serial, device name |
| `system_profiler SPPowerDataType` (fallback, every 15 min) | condition, manufacturer, secondary cycle count/serial |

Notes on units and platform quirks, because battery APIs are never simple:

- The raw `Temperature` registry key is in **tenths of a Kelvin** on macOS;
  it is converted to °C with a plausibility gate, with `VirtualTemperature`
  (centi-Celsius) as a fallback.
- Capacity units differ between platforms: on Apple Silicon the
  `AppleRaw*Capacity` keys are mAh while `CurrentCapacity`/`MaxCapacity` are
  percentages; on Intel, `MaxCapacity` is mAh. The reader handles both via
  key preference plus a magnitude sanity check.
- Time estimates of 0 / -1 / 65535 mean "not computed yet" and render as "—".
- Health is computed from mAh figures (max ÷ design, capped at 100%) and is
  only shown when the Mac exposes them.

Anything a given Mac or macOS version does not expose simply shows as "—".

## Project layout

```
Package.swift                     SwiftPM manifest (executable target)
Sources/BatteryStats/
  BatteryStatsApp.swift           @main, status item, popover, timers
  BatteryViewModel.swift          merges sources, history, refresh logic
  PowerSourceReader.swift         IOKit power sources (live state)
  SmartBatteryReader.swift        IORegistry AppleSmartBattery node
  IdentityReader.swift            system_profiler fallback (condition etc.)
  BatteryInfo.swift               merged model + formatting helpers
  DetailView.swift                SwiftUI popover UI
  Sparkline.swift                 Core Graphics charge-history chart
Resources/Info.plist              bundle metadata (LSUIElement app)
make_app.sh                       build + .app assembly + ad-hoc sign
```

## Troubleshooting

- **A field shows "—"** — that Mac / macOS version doesn't expose the
  underlying key. This is normal; CoconutBattery has the same gaps on some
  models.
- **Build error mentioning IOPS constants** — the SDK moved something; open
  an issue with your macOS version and the exact error.
- **macOS 27 betas** moved some gauge figures (raw capacities, temperatures)
  off the `AppleSmartBattery` node onto registry children; support for that
  is on the roadmap. Stable releases are unaffected.

## Roadmap ideas

- Event-driven updates via `IOPSNotificationCreateRunLoopSource` (currently
  a 5 s poll)
- Charge-history persistence and a longer chart window
- Notifications at charge thresholds (e.g. 80% / 20% / full)
- Launch at login
- Multiple batteries / UPS support

## License

MIT — see [LICENSE](LICENSE).

This is an unofficial project inspired by CoconutBattery; it is not
affiliated with or endorsed by the CoconutBattery authors. All data comes
from public macOS APIs on your own machine.

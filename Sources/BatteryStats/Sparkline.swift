import AppKit
import SwiftUI

/// Minimal line chart of recent charge-percentage samples, drawn with Core
/// Graphics in an AppKit view hosted by SwiftUI.
struct Sparkline: NSViewRepresentable {
    var samples: [Double]

    func makeNSView(context: Context) -> LineNSView {
        return LineNSView()
    }

    func updateNSView(_ nsView: LineNSView, context: Context) {
        nsView.samples = samples
    }

    final class LineNSView: NSView {
        var samples: [Double] = [] {
            didSet {
                needsDisplay = true
            }
        }

        override var isFlipped: Bool {
            return true
        }

        override func draw(_ dirtyRect: NSRect) {
            guard samples.count > 1 else { return }
            let values = Array(samples.suffix(180))

            let minValue = values.min() ?? 0
            let maxValue = values.max() ?? 100
            let span = max(maxValue - minValue, 1.0)

            let inset: CGFloat = 2
            let plotWidth = bounds.width - inset * 2
            let plotHeight = bounds.height - inset * 2
            guard plotWidth > 0, plotHeight > 0 else { return }

            var points: [NSPoint] = []
            points.reserveCapacity(values.count)
            for (index, value) in values.enumerated() {
                let x = inset + plotWidth * CGFloat(index) / CGFloat(values.count - 1)
                let normalized = CGFloat((value - minValue) / span)
                let y = inset + plotHeight * (1 - normalized)
                points.append(NSPoint(x: x, y: y))
            }

            // Soft fill under the line.
            let fillPath = NSBezierPath()
            fillPath.move(to: NSPoint(x: points[0].x, y: bounds.height - inset))
            for point in points {
                fillPath.line(to: point)
            }
            fillPath.line(to: NSPoint(x: points[points.count - 1].x, y: bounds.height - inset))
            fillPath.close()
            NSColor.controlAccentColor.withAlphaComponent(0.15).setFill()
            fillPath.fill()

            // The line itself.
            let linePath = NSBezierPath()
            linePath.move(to: points[0])
            for point in points.dropFirst() {
                linePath.line(to: point)
            }
            linePath.lineWidth = 1.5
            NSColor.controlAccentColor.setStroke()
            linePath.stroke()
        }
    }
}

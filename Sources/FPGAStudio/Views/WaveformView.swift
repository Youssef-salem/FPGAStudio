import Accessibility
import FPGACore
import SwiftUI

struct WaveformPanel: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        if let waveform = project.waveform {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button("Previous Change", systemImage: "backward.end") {
                        project.moveCursorToChange(forward: false)
                    }
                    .help("Previous Change (⌘[)")
                    Slider(
                        value: Binding(get: { Double(project.cursorTime) },
                                       set: { project.cursorTime = UInt64($0.rounded()) }),
                        in: 0...Double(max(waveform.endTime, 1))
                    )
                    .accessibilityLabel("Time cursor")
                    .accessibilityValue(waveform.formatTime(project.cursorTime))
                    // VoiceOver's increment/decrement steps between changes instead of 10% jumps.
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: project.moveCursorToChange(forward: true)
                        case .decrement: project.moveCursorToChange(forward: false)
                        @unknown default: break
                        }
                    }
                    Button("Next Change", systemImage: "forward.end") {
                        project.moveCursorToChange(forward: true)
                    }
                    .help("Next Change (⌘])")
                    Text(waveform.formatTime(project.cursorTime))
                        .monospacedDigit()
                        .frame(minWidth: 80, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                // A plain stack instead of List: on macOS, List wraps rows in table cells,
                // which hides each row's chart descriptor (Audio Graph) from VoiceOver.
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(waveform.uniqueSignals) { signal in
                            SignalRow(signal: signal, waveform: waveform, cursor: project.cursorTime)
                                .padding(.vertical, 4)
                            Divider()
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Signals")
            }
            .padding(8)
        } else {
            ContentUnavailableView("No Waveform", systemImage: "waveform.path",
                                   description: Text("Run a simulation with ⌘R. The testbench must call $dumpfile and $dumpvars."))
        }
    }
}

/// One signal: name, value at the cursor, and a drawn trace.
/// For VoiceOver the whole row is a single element with an Audio Graph (VO-Shift-Return… see README).
struct SignalRow: View {
    let signal: Signal
    let waveform: Waveform
    let cursor: UInt64

    var body: some View {
        let value = signal.displayValue(at: cursor)
        HStack(spacing: 12) {
            Text(signal.name)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .frame(width: 110, alignment: .trailing)
            WaveTrace(signal: signal, endTime: waveform.endTime, cursor: cursor)
                .frame(height: 26)
        }
        .font(.system(.body, design: .monospaced))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel("\(signal.spokenName), \(signal.width) bit\(signal.width == 1 ? "" : "s")")
        .accessibilityValue("\(signal.spokenValue(at: cursor)) at \(waveform.formatTime(cursor))")
        .accessibilityHint("\(signal.changes.count) changes. An audio graph is available.")
        .accessibilityChartDescriptor(SignalChart(signal: signal, waveform: waveform))
    }
}

struct WaveTrace: View {
    let signal: Signal
    let endTime: UInt64
    let cursor: UInt64

    var body: some View {
        Canvas { context, size in
            let span = Double(max(endTime, 1))
            func x(_ time: UInt64) -> CGFloat { CGFloat(Double(time) / span) * size.width }
            let changes = signal.changes
            var previousY: CGFloat?

            for (i, change) in changes.enumerated() {
                let x0 = x(change.time)
                let x1 = i + 1 < changes.count ? x(changes[i + 1].time) : size.width
                let unknown = change.value.contains("x") || change.value.contains("z")
                let color: Color = unknown ? .red : .accentColor

                if signal.width == 1 && !signal.isReal {
                    // Unknown values sit in the middle so they are distinguishable without color.
                    let y: CGFloat = change.value == "1" ? 3 : change.value == "0" ? size.height - 3 : size.height / 2
                    var path = Path()
                    path.move(to: CGPoint(x: x0, y: previousY ?? y))
                    path.addLine(to: CGPoint(x: x0, y: y))
                    path.addLine(to: CGPoint(x: x1, y: y))
                    context.stroke(path, with: .color(color), lineWidth: 1.5)
                    previousY = y
                } else {
                    let rect = CGRect(x: x0 + 1, y: 3, width: max(x1 - x0 - 2, 0), height: size.height - 6)
                    context.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(color), lineWidth: 1)
                    if rect.width > 28 {
                        let label = Signal.format(change.value, width: signal.width, isReal: signal.isReal)
                        context.draw(Text(label).font(.caption2.monospaced()),
                                     at: CGPoint(x: rect.midX, y: rect.midY))
                    }
                }
            }

            var cursorLine = Path()
            cursorLine.move(to: CGPoint(x: x(cursor), y: 0))
            cursorLine.addLine(to: CGPoint(x: x(cursor), y: size.height))
            context.stroke(cursorLine, with: .color(.orange), lineWidth: 1)
        }
    }
}

/// Describes a signal as a chart so VoiceOver can play it as an Audio Graph.
struct SignalChart: AXChartDescriptorRepresentable {
    let signal: Signal
    let waveform: Waveform

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = signal.changes.map { Signal.numericValue($0.value, isReal: signal.isReal) }
        let points = zip(signal.changes, values).map { change, value in
            AXDataPoint(x: Double(change.time), y: value,
                        label: Signal.format(change.value, width: signal.width, isReal: signal.isReal))
        }
        let maxValue = max(values.max() ?? 1, 1)
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: 0...Double(max(waveform.endTime, 1)),
            gridlinePositions: []
        ) { waveform.formatTime(UInt64($0)) }
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Value",
            range: 0...maxValue,
            gridlinePositions: []
        ) { String(format: "%g", $0) }

        return AXChartDescriptor(
            title: signal.fullName,
            summary: "\(signal.changes.count) changes between 0 and \(waveform.formatTime(waveform.endTime)).",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [AXDataSeriesDescriptor(name: signal.name, isContinuous: false, dataPoints: points)]
        )
    }
}

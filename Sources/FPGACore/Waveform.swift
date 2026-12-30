import Foundation

public struct ValueChange: Equatable, Sendable {
    public let time: UInt64
    public let value: String
}

public struct Signal: Identifiable, Equatable, Sendable {
    public var id: String { fullName }
    public let code: String
    public let name: String
    public let scope: [String]
    public let width: Int
    public let isReal: Bool
    public internal(set) var changes: [ValueChange] = []

    public var fullName: String { (scope + [name]).joined(separator: ".") }

    /// The name without a bus range: "count[3:0]" → "count".
    public var baseName: String {
        name.firstIndex(of: "[").map { String(name[..<$0]) } ?? name
    }

    /// A short name for speech; scopes below the testbench are kept, e.g. "dut count".
    public var spokenName: String {
        (scope.dropFirst() + [baseName]).joined(separator: " ")
    }

    /// The value the signal holds at `time` (the last change at or before it).
    public func value(at time: UInt64) -> String? {
        // Binary search: changes are sorted by time.
        var low = 0, high = changes.count
        while low < high {
            let mid = (low + high) / 2
            if changes[mid].time <= time { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : changes[low - 1].value
    }

    public func displayValue(at time: UInt64) -> String {
        value(at: time).map { Signal.format($0, width: width, isReal: isReal) } ?? "no value"
    }

    /// Human-friendly text: "1", "x", or "12 (0xC)" for buses.
    public static func format(_ raw: String, width: Int, isReal: Bool = false) -> String {
        if isReal || width == 1 { return raw }
        guard width <= 64, let number = UInt64(raw, radix: 2) else { return "b" + raw }
        return "\(number) (0x\(String(number, radix: 16, uppercase: true)))"
    }

    /// Value phrased for VoiceOver: decimal numbers, and words instead of x/z.
    public static func spoken(_ raw: String, width: Int, isReal: Bool = false) -> String {
        if isReal { return raw }
        if raw.allSatisfy({ $0 == "z" }) { return "high impedance" }
        if raw.contains("x") || raw.contains("z") { return "unknown" }
        guard width <= 64, let number = UInt64(raw, radix: 2) else { return "binary " + raw }
        return String(number)
    }

    public func spokenValue(at time: UInt64) -> String {
        value(at: time).map { Signal.spoken($0, width: width, isReal: isReal) } ?? "no value"
    }

    /// Numeric value for charts; unknown (x/z) bits count as 0.
    public static func numericValue(_ raw: String, isReal: Bool = false) -> Double {
        if isReal { return Double(raw) ?? 0 }
        return UInt64(raw, radix: 2).map { Double($0) } ?? 0
    }
}

public struct Waveform: Sendable {
    public var timescale: String
    public var signals: [Signal]
    public var endTime: UInt64

    static let units = ["fs", "ps", "ns", "us", "ms", "s"]

    /// Signals with duplicate copies removed. Signals that share a VCD identifier code are the
    /// same net seen from different modules (e.g. tb.clk and tb.dut.clk); the outermost is kept.
    public var uniqueSignals: [Signal] {
        var seen = Set<String>()
        return signals.filter { seen.insert($0.code).inserted }
    }

    /// Every time at which at least one signal changes, sorted.
    public var changeTimes: [UInt64] {
        Array(Set(signals.flatMap { $0.changes.map(\.time) })).sorted()
    }

    /// Converts a raw VCD time into readable text, e.g. 12500 with timescale "1ps" → "12.5 ns".
    public func formatTime(_ time: UInt64) -> String {
        let digits = timescale.prefix { $0.isNumber }
        let multiplier = Double(digits) ?? 1
        let unit = timescale.dropFirst(digits.count).trimmingCharacters(in: .whitespaces)
        var index = Self.units.firstIndex(of: unit) ?? 2
        var value = Double(time) * multiplier
        while value >= 1000 && index < Self.units.count - 1 {
            value /= 1000
            index += 1
        }
        return String(format: "%g %@", value, Self.units[index])
    }
}

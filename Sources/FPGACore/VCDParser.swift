import Foundation

public enum VCDError: LocalizedError, Equatable {
    case unexpectedEnd
    case malformed(String)

    public var errorDescription: String? {
        switch self {
        case .unexpectedEnd: "The waveform file ended unexpectedly."
        case .malformed(let token): "The waveform file has an unexpected token: \(token)"
        }
    }
}

/// Parses Value Change Dump (.vcd) files, the standard waveform format written by `$dumpfile`.
///
/// A VCD file is a list of whitespace-separated tokens:
///   header:  $timescale 1ps $end   $scope module tb $end   $var wire 4 ! count $end ...
///   body:    #0  b0000 !  0"  #5000  1"   (time stamps followed by value changes)
public enum VCDParser {
    public static func parse(_ text: String) throws -> Waveform {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var index = 0

        func next() throws -> String {
            guard index < tokens.count else { throw VCDError.unexpectedEnd }
            defer { index += 1 }
            return tokens[index]
        }

        func readUntilEnd() throws -> [String] {
            var parts: [String] = []
            while true {
                let token = try next()
                if token == "$end" { return parts }
                parts.append(token)
            }
        }

        var timescale = "1ns"
        var scope: [String] = []
        var signals: [Signal] = []
        // Several signals can share one identifier code (e.g. a port and the wire it connects to).
        var signalsByCode: [String: [Int]] = [:]

        header: while index < tokens.count {
            switch try next() {
            case "$timescale":
                timescale = try readUntilEnd().joined()
            case "$scope":
                let parts = try readUntilEnd()
                if parts.count >= 2 { scope.append(parts[1]) }
            case "$upscope":
                _ = try readUntilEnd()
                _ = scope.popLast()
            case "$var":
                // $var <type> <width> <code> <name> [range] $end
                let parts = try readUntilEnd()
                guard parts.count >= 4, let width = Int(parts[1]) else {
                    throw VCDError.malformed(parts.joined(separator: " "))
                }
                let signal = Signal(
                    code: parts[2],
                    name: parts[3...].joined(),
                    scope: scope,
                    width: width,
                    isReal: parts[0] == "real"
                )
                signalsByCode[signal.code, default: []].append(signals.count)
                signals.append(signal)
            case "$enddefinitions":
                _ = try readUntilEnd()
                break header
            case let token where token.hasPrefix("$"):
                _ = try readUntilEnd()  // $date, $version, $comment, ...
            case let token:
                throw VCDError.malformed(token)
            }
        }

        var time: UInt64 = 0

        func record(code: String, value: String) {
            for i in signalsByCode[code] ?? [] {
                let change = ValueChange(time: time, value: value)
                if signals[i].changes.last?.time == time {
                    signals[i].changes[signals[i].changes.count - 1] = change
                } else {
                    signals[i].changes.append(change)
                }
            }
        }

        while index < tokens.count {
            let token = try next()
            switch token.first {
            case "#":
                guard let value = UInt64(token.dropFirst()) else { throw VCDError.malformed(token) }
                time = value
            case "0", "1", "x", "X", "z", "Z":
                record(code: String(token.dropFirst()), value: token.prefix(1).lowercased())
            case "b", "B", "r", "R":
                record(code: try next(), value: token.dropFirst().lowercased())
            case "$":
                if token == "$comment" { _ = try readUntilEnd() }
                // $dumpvars / $end etc. just wrap normal value changes, so ignore them.
            default:
                throw VCDError.malformed(token)
            }
        }

        return Waveform(timescale: timescale, signals: signals, endTime: time)
    }
}

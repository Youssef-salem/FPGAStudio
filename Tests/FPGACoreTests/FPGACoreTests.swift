import Foundation
import Testing
@testable import FPGACore

let sampleVCD = """
$timescale 1ps $end
$scope module tb $end
$var reg 1 ! clk $end
$var wire 4 " count [3:0] $end
$scope module dut $end
$var wire 1 ! clk $end
$upscope $end
$upscope $end
$enddefinitions $end
#0
$dumpvars
0!
bxxxx "
$end
#5000
1!
b0011 "
#10000
0!
"""

@Test func parsesHeaderAndChanges() throws {
    let waveform = try VCDParser.parse(sampleVCD)
    #expect(waveform.timescale == "1ps")
    #expect(waveform.endTime == 10_000)
    #expect(waveform.signals.map(\.fullName) == ["tb.clk", "tb.count[3:0]", "tb.dut.clk"])

    let count = waveform.signals[1]
    #expect(count.width == 4)
    #expect(count.changes == [ValueChange(time: 0, value: "xxxx"), ValueChange(time: 5000, value: "0011")])
    // Aliased signals (same identifier code) receive the same changes.
    #expect(waveform.signals[2].changes == waveform.signals[0].changes)
    #expect(waveform.changeTimes == [0, 5000, 10_000])
    #expect(waveform.uniqueSignals.map(\.spokenName) == ["clk", "count"])
}

@Test func speaksValues() {
    #expect(Signal.spoken("1111", width: 4) == "15")
    #expect(Signal.spoken("x", width: 1) == "unknown")
    #expect(Signal.spoken("zz", width: 2) == "high impedance")
    #expect(Signal.spoken("1x", width: 2) == "unknown")
}

@Test func numericValueForCharts() {
    #expect(Signal.numericValue("1111") == 15)
    #expect(Signal.numericValue("10") == 2)
    #expect(Signal.numericValue("x") == 0)
    #expect(Signal.numericValue("2.5", isReal: true) == 2.5)
}

@Test func valueAtTimeUsesLastChange() throws {
    let clk = try VCDParser.parse(sampleVCD).signals[0]
    #expect(clk.value(at: 4999) == "0")
    #expect(clk.value(at: 5000) == "1")
    #expect(clk.value(at: 99_999) == "0")
}

@Test func rejectsGarbage() {
    #expect(throws: VCDError.malformed("hello")) { try VCDParser.parse("$enddefinitions $end hello") }
}

@Test func formatsValuesAndTimes() {
    #expect(Signal.format("1100", width: 4) == "12 (0xC)")
    #expect(Signal.format("x1", width: 2) == "bx1")
    let waveform = Waveform(timescale: "1ps", signals: [], endTime: 0)
    #expect(waveform.formatTime(12_500) == "12.5 ns")
    #expect(waveform.formatTime(0) == "0 ps")
    #expect(Waveform(timescale: "10ns", signals: [], endTime: 0).formatTime(250) == "2.5 us")
}

@Test func parsesIcarusDiagnostics() {
    let output = """
    counter.v:7: syntax error
    counter_tb.v:10: error: Unknown module type: countr
    counter.v:3: warning: implicit definition of wire 'x'.
    2 error(s) during elaboration.
    """
    #expect(DiagnosticParser.parse(output) == [
        Diagnostic(file: "counter.v", line: 7, message: "syntax error", severity: .error),
        Diagnostic(file: "counter_tb.v", line: 10, message: "Unknown module type: countr", severity: .error),
        Diagnostic(file: "counter.v", line: 3, message: "implicit definition of wire 'x'.", severity: .warning),
    ])
}

@Test(.enabled(if: Simulator.findTool("iverilog") != nil))
func runsRealSimulation() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try """
    `timescale 1ns/1ps
    module tb; reg a = 0;
      initial begin $dumpfile("w.vcd"); $dumpvars(0, tb); #5 a = 1; #5 $finish; end
    endmodule
    """.write(to: folder.appendingPathComponent("tb.v"), atomically: true, encoding: .utf8)

    let result = try await Simulator.run(projectFolder: folder, sources: ["tb.v"])
    #expect(result.succeeded, "\(result.log)")
    let a = try #require(result.waveform?.signals.first)
    #expect(a.value(at: 5000) == "1")

    try "module broken(".write(to: folder.appendingPathComponent("tb.v"), atomically: true, encoding: .utf8)
    let failed = try await Simulator.run(projectFolder: folder, sources: ["tb.v"])
    #expect(!failed.succeeded)
    #expect(!failed.diagnostics.isEmpty)
}

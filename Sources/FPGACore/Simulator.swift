import Foundation

public struct Diagnostic: Equatable, Sendable {
    public enum Severity: String, Sendable { case error, warning }

    public let file: String
    public let line: Int
    public let message: String
    public let severity: Severity
}

public enum DiagnosticParser {
    /// Parses compiler lines like `counter.v:7: error: Unknown module type: foo`.
    public static func parse(_ output: String) -> [Diagnostic] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let lineNumber = Int(parts[1]) else { return nil }
            var message = parts[2].trimmingCharacters(in: .whitespaces)
            let severity: Diagnostic.Severity = message.lowercased().hasPrefix("warning") ? .warning : .error
            for prefix in ["error:", "warning:"] where message.lowercased().hasPrefix(prefix) {
                message = message.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            }
            return Diagnostic(file: String(parts[0]), line: lineNumber, message: message, severity: severity)
        }
    }
}

public struct SimulationResult: Sendable {
    public let succeeded: Bool
    public let log: String
    public let diagnostics: [Diagnostic]
    public let waveform: Waveform?
}

public enum SimulatorError: LocalizedError {
    case toolNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .toolNotFound(let name):
            "Could not find \(name). Install Icarus Verilog with: brew install icarus-verilog"
        }
    }
}

/// Runs Icarus Verilog: `iverilog` compiles the sources, `vvp` runs the simulation and writes a .vcd.
public enum Simulator {
    public static let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]

    public static func findTool(_ name: String) -> URL? {
        searchPaths
            .map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// - Parameters:
    ///   - projectFolder: folder containing the sources; outputs go to `<projectFolder>/build`.
    ///   - sources: file names relative to `projectFolder`.
    public static func run(projectFolder: URL, sources: [String], timeout: TimeInterval = 10) async throws -> SimulationResult {
        guard let iverilog = findTool("iverilog") else { throw SimulatorError.toolNotFound("iverilog") }
        guard let vvp = findTool("vvp") else { throw SimulatorError.toolNotFound("vvp") }

        let fileManager = FileManager.default
        let build = projectFolder.appendingPathComponent("build", isDirectory: true)
        try fileManager.createDirectory(at: build, withIntermediateDirectories: true)
        for file in try fileManager.contentsOfDirectory(at: build, includingPropertiesForKeys: nil)
        where file.pathExtension == "vcd" {
            try? fileManager.removeItem(at: file)
        }

        let compileArgs = ["-g2012", "-o", "build/sim.vvp"] + sources
        var log = "$ iverilog \(compileArgs.joined(separator: " "))\n"
        let compile = try await runProcess(iverilog, compileArgs, in: projectFolder, timeout: timeout)
        log += compile.output
        let diagnostics = DiagnosticParser.parse(compile.output)
        guard compile.status == 0 else {
            log += "\nCompilation failed.\n"
            return SimulationResult(succeeded: false, log: log, diagnostics: diagnostics, waveform: nil)
        }

        log += "\n$ vvp sim.vvp\n"
        let simulation = try await runProcess(vvp, ["sim.vvp"], in: build, timeout: timeout)
        log += simulation.output
        if simulation.timedOut {
            log += "\nSimulation stopped after \(Int(timeout)) seconds. Does your testbench call $finish?\n"
        }

        var waveform: Waveform?
        let vcd = try fileManager.contentsOfDirectory(at: build, includingPropertiesForKeys: nil)
            .first { $0.pathExtension == "vcd" }
        if let vcd {
            waveform = try VCDParser.parse(String(contentsOf: vcd, encoding: .utf8))
        } else {
            log += "\nNo waveform was produced. Add $dumpfile(\"waves.vcd\"); and $dumpvars; to your testbench.\n"
        }

        return SimulationResult(
            succeeded: simulation.status == 0 && !simulation.timedOut,
            log: log,
            diagnostics: diagnostics,
            waveform: waveform
        )
    }

    struct ProcessOutput: Sendable {
        let status: Int32
        let output: String
        let timedOut: Bool
    }

    static func runProcess(_ executable: URL, _ arguments: [String], in directory: URL, timeout: TimeInterval) async throws -> ProcessOutput {
        // Task.detached keeps the blocking reads below off the main (UI) thread.
        try await Task.detached {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.currentDirectoryURL = directory
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()

            let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
            // Read before waiting, otherwise a full pipe buffer would block the child forever.
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            killer.cancel()

            return ProcessOutput(
                status: process.terminationStatus,
                output: String(decoding: data, as: UTF8.self),
                timedOut: process.terminationReason == .uncaughtSignal
            )
        }.value
    }
}

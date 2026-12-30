import AppKit
import FPGACore
import SwiftUI

enum BottomTab: Hashable {
    case console, problems, waveform
}

/// All app state lives here. Views read it; user actions call its methods.
@MainActor
@Observable
final class ProjectModel {
    static let sourceExtensions: Set<String> = ["v", "sv", "vh", "svh"]

    private(set) var folder: URL?
    private(set) var files: [URL] = []
    private(set) var selectedFile: URL?

    var editorText = ""
    private var savedText = ""
    var isDirty: Bool { editorText != savedText }
    var jumpToLine: Int?

    private(set) var isRunning = false
    private(set) var log = ""
    private(set) var diagnostics: [Diagnostic] = []
    private(set) var waveform: Waveform?
    private var changeTimes: [UInt64] = []
    var cursorTime: UInt64 = 0
    var bottomTab: BottomTab = .console

    /// Last status message; shown in the status bar and spoken by VoiceOver.
    private(set) var status = "Open a project folder to begin."

    // MARK: - Files

    func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Open Project"
        if panel.runModal() == .OK, let url = panel.url {
            open(folder: url)
        }
    }

    func openExampleProject() {
        guard let example = Bundle.module.url(forResource: "Examples", withExtension: nil)?
            .appendingPathComponent("counter") else {
            announce("The example project is missing from the app bundle.")
            return
        }
        let destination = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/FPGAStudio Examples/counter")
        do {
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.createDirectory(
                    at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: example, to: destination)
            }
            open(folder: destination)
        } catch {
            announce("Could not open the example: \(error.localizedDescription)")
        }
    }

    func open(folder url: URL) {
        saveIfNeeded()
        folder = url
        log = ""
        diagnostics = []
        waveform = nil
        refreshFiles()
        selectedFile = nil
        select(files.first)
        announce("Opened project \(url.lastPathComponent) with \(files.count) source files.")
    }

    func refreshFiles() {
        guard let folder else { return }
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        files = urls
            .filter { Self.sourceExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func select(_ url: URL?) {
        guard url != selectedFile else { return }
        saveIfNeeded()
        selectedFile = url
        let text = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        savedText = text
        editorText = text
    }

    func save() {
        guard let url = selectedFile else { return }
        do {
            try editorText.write(to: url, atomically: true, encoding: .utf8)
            savedText = editorText
            status = "Saved \(url.lastPathComponent)."
        } catch {
            announce("Could not save \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    private func saveIfNeeded() {
        if isDirty { save() }
    }

    // MARK: - Simulation

    func runSimulation() async {
        guard let folder, !isRunning else { return }
        saveIfNeeded()
        isRunning = true
        defer { isRunning = false }
        announce("Simulation started.")

        do {
            let result = try await Simulator.run(
                projectFolder: folder, sources: files.map(\.lastPathComponent))
            log = result.log
            diagnostics = result.diagnostics
            waveform = result.waveform
            changeTimes = result.waveform?.changeTimes ?? []
            cursorTime = 0

            let errorCount = diagnostics.filter { $0.severity == .error }.count
            if !result.succeeded {
                bottomTab = errorCount > 0 ? .problems : .console
                announce("Simulation failed with \(errorCount) \(errorCount == 1 ? "error" : "errors").")
            } else if let waveform = result.waveform {
                bottomTab = .waveform
                announce("Simulation finished. \(waveform.uniqueSignals.count) signals, ending at \(waveform.formatTime(waveform.endTime)).")
            } else {
                bottomTab = .console
                announce("Simulation finished without a waveform. See the console.")
            }
        } catch {
            log = error.localizedDescription
            bottomTab = .console
            announce("Simulation could not run. \(error.localizedDescription)")
        }
    }

    func jump(to diagnostic: Diagnostic) {
        let name = URL(fileURLWithPath: diagnostic.file).lastPathComponent
        guard let file = files.first(where: { $0.lastPathComponent == name }) else { return }
        select(file)
        jumpToLine = diagnostic.line
        let lines = editorText.components(separatedBy: "\n")
        let code = lines.indices.contains(diagnostic.line - 1)
            ? lines[diagnostic.line - 1].trimmingCharacters(in: .whitespaces) : ""
        announce("Line \(diagnostic.line): \(code.isEmpty ? "blank" : code)")
    }

    // MARK: - Waveform navigation

    func moveCursorToChange(forward: Bool) {
        guard let waveform else { return }
        let target = forward
            ? changeTimes.first { $0 > cursorTime }
            : changeTimes.last { $0 < cursorTime }
        guard let target else {
            announce(forward ? "End of simulation." : "Start of simulation.")
            return
        }
        cursorTime = target
        let changed = waveform.uniqueSignals.filter { $0.changes.contains { $0.time == target } }
        announce("\(waveform.formatTime(target)): " + describe(changed, at: target))
    }

    func announceAllValues() {
        guard let waveform else { return }
        announce("\(waveform.formatTime(cursorTime)): " + describe(waveform.uniqueSignals, at: cursorTime))
    }

    private func describe(_ signals: [Signal], at time: UInt64) -> String {
        signals.map { "\($0.spokenName) \($0.spokenValue(at: time))" }.joined(separator: ", ")
    }

    // MARK: - Accessibility

    func announce(_ message: String) {
        status = message
        Task { @MainActor in
            // Menu shortcuts make VoiceOver speak the item's title first, which can drop an
            // announcement posted at the same moment. A short delay and high priority avoid that.
            try? await Task.sleep(for: .milliseconds(300))
            var text = AttributedString(message)
            text.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(text).post()
        }
    }
}

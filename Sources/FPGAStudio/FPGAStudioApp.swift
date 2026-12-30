import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched with `swift run` (no .app bundle) so the app gets a Dock icon and keyboard focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct FPGAStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var project = ProjectModel()

    var body: some Scene {
        WindowGroup("FPGA Studio") {
            ContentView()
                .environment(project)
                .frame(minWidth: 900, minHeight: 600)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Open Project Folder…") { project.openFolderPanel() }
                    .keyboardShortcut("o")
                Button("Open Example Project") { project.openExampleProject() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save") { project.save() }
                    .keyboardShortcut("s")
                    .disabled(project.selectedFile == nil)
            }
            CommandMenu("Simulation") {
                Button("Run Simulation") { Task { await project.runSimulation() } }
                    .keyboardShortcut("r")
                    .disabled(project.folder == nil || project.isRunning)
                Divider()
                Button("Previous Change") { project.moveCursorToChange(forward: false) }
                    .keyboardShortcut("[")
                    .disabled(project.waveform == nil)
                Button("Next Change") { project.moveCursorToChange(forward: true) }
                    .keyboardShortcut("]")
                    .disabled(project.waveform == nil)
                Button("Read All Values at Cursor") { project.announceAllValues() }
                    .keyboardShortcut("v", modifiers: [.command, .option])
                    .disabled(project.waveform == nil)
            }
        }
    }
}

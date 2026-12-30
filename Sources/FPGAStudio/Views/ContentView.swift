import FPGACore
import SwiftUI

struct ContentView: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        NavigationSplitView {
            FileSidebar()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            VStack(spacing: 0) {
                VSplitView {
                    EditorPane()
                        .frame(minHeight: 200)
                    BottomPanel()
                        .frame(minHeight: 200)
                }
                Divider()
                StatusBar()
            }
        }
        .navigationTitle(project.folder?.lastPathComponent ?? "FPGA Studio")
        .navigationSubtitle(project.selectedFile.map { $0.lastPathComponent + (project.isDirty ? " — Edited" : "") } ?? "")
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await project.runSimulation() }
                } label: {
                    Label("Run Simulation", systemImage: project.isRunning ? "hourglass" : "play.fill")
                }
                .help("Run Simulation (⌘R)")
                .disabled(project.folder == nil || project.isRunning)
            }
        }
    }
}

struct FileSidebar: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        if let folder = project.folder {
            List(selection: Binding(get: { project.selectedFile }, set: { project.select($0) })) {
                Section(folder.lastPathComponent) {
                    ForEach(project.files, id: \.self) { url in
                        Label(url.lastPathComponent,
                              systemImage: url.lastPathComponent.contains("_tb") ? "testtube.2" : "doc.text")
                            .tag(url)
                    }
                }
            }
            .accessibilityLabel("Source files")
        } else {
            VStack(spacing: 12) {
                Text("No project open").font(.headline)
                Button("Open Project Folder…") { project.openFolderPanel() }
                Button("Open Example Project") { project.openExampleProject() }
            }
            .padding()
        }
    }
}

struct EditorPane: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        @Bindable var project = project
        if let file = project.selectedFile {
            CodeEditor(text: $project.editorText,
                       jumpToLine: $project.jumpToLine,
                       accessibilityName: "Source editor, \(file.lastPathComponent)")
        } else {
            ContentUnavailableView("No File Selected", systemImage: "doc.text",
                                   description: Text("Choose a source file in the sidebar."))
        }
    }
}

struct BottomPanel: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        @Bindable var project = project
        TabView(selection: $project.bottomTab) {
            ConsoleView()
                .tabItem { Text("Console") }
                .tag(BottomTab.console)
            ProblemsView()
                .tabItem { Text("Problems (\(project.diagnostics.count))") }
                .tag(BottomTab.problems)
            WaveformPanel()
                .tabItem { Text("Waveform") }
                .tag(BottomTab.waveform)
        }
        .padding(.top, 6)
    }
}

struct ConsoleView: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        ScrollView {
            Text(project.log.isEmpty ? "Simulator output appears here." : project.log)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
        .accessibilityLabel("Console")
    }
}

struct ProblemsView: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        if project.diagnostics.isEmpty {
            ContentUnavailableView("No Problems", systemImage: "checkmark.circle")
        } else {
            List(Array(project.diagnostics.enumerated()), id: \.offset) { _, diagnostic in
                Button {
                    project.jump(to: diagnostic)
                } label: {
                    Label("\(diagnostic.file):\(diagnostic.line)  \(diagnostic.message)",
                          systemImage: diagnostic.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(diagnostic.severity.rawValue) in \(diagnostic.file), line \(diagnostic.line): \(diagnostic.message)")
                .accessibilityHint("Jumps to the line in the editor.")
            }
        }
    }
}

struct StatusBar: View {
    @Environment(ProjectModel.self) private var project

    var body: some View {
        HStack {
            if project.isRunning { ProgressView().controlSize(.small) }
            Text(project.status).lineLimit(1)
            Spacer()
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(project.status)")
    }
}

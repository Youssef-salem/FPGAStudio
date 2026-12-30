# FPGA Studio

A small, Mac-native, VoiceOver-friendly take on the parts of Vivado you use most:
edit Verilog, run a simulation, and explore the waveform.

It uses free tools behind the scenes:

| Vivado feature   | FPGA Studio uses                                  |
|------------------|---------------------------------------------------|
| xsim simulator   | Icarus Verilog (`iverilog` + `vvp`)               |
| Waveform window  | Our own `.vcd` parser plus a SwiftUI waveform     |
| Synthesis        | Planned: Yosys                                    |

## Run it

```sh
brew install icarus-verilog   # if you don't have it yet
swift run FPGAStudio          # or: open Package.swift (opens in Xcode), then press ⌘R
swift test                    # run the unit tests
./scripts/make-app.sh         # build dist/FPGAStudio.app
```

Choose **File > Open Example Project** (⇧⌘O), then press **⌘R** to run the simulation.

## Using it with VoiceOver

| Action                        | Keys                                   |
|-------------------------------|----------------------------------------|
| Run simulation                | ⌘R (result is announced)               |
| Jump to next/previous change  | ⌘] / ⌘[ (announces what changed)       |
| Read every signal at cursor   | ⌥⌘V                                    |
| Hear a signal as sound        | Focus a signal row, open the VoiceOver rotor (VO-U) or Chart menu, and choose **Audio Graph** |
| Go to a compile error         | Problems tab, select an error, then VO-Space |

Each waveform row is a single VoiceOver element: name, width, value at the cursor,
and a chart description (`AXChartDescriptor`) that powers Audio Graphs.

## How the code is organized

```
Sources/FPGACore/        logic only, no UI, unit tested
  VCDParser.swift        reads .vcd waveform files (start here)
  Waveform.swift         Signal/Waveform models, value lookup, formatting
  Simulator.swift        runs iverilog/vvp as child processes, parses errors
Sources/FPGAStudio/      SwiftUI app
  FPGAStudioApp.swift    app entry point and menu commands
  ProjectModel.swift     all app state (@Observable) and actions
  Views/                 editor (NSTextView), panels, waveform + accessibility
  Examples/counter/      a commented Verilog design + testbench
```

The main idea: **views only display state from `ProjectModel` and call its methods.**
Anything that can be tested without a window lives in `FPGACore`.

## Roadmap

- Syntax highlighting and line numbers
- Top-module selection
- Synthesis and utilization reports (Yosys)
- Waveform zoom, search, and radix selection
- VoiceOver rotor for jumping between unknown (x/z) values
- Full flow to real boards: Yosys, nextpnr, openFPGALoader

## License

MIT. See [LICENSE](LICENSE).

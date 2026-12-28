import SwiftUI
import AppKit

let root = Bundle.main.bundleURL.deletingLastPathComponent()
@main struct Converter: App {
    var body: some Scene {
        Window("Strata Converter", id: "main") { Panel() }
    }
}
@MainActor final class Model: ObservableObject {
    @Published var source = "https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored"
    @Published var destination = root.appendingPathComponent("Models").path
    @Published var format = "Q4_K_M"
    @Published var job: Process?
    @Published var status = "Ready"
    @Published var log = "Check the source to estimate disk space without downloading weights."
    @Published var stopped = false
    var gg: Bool { source.lowercased().hasSuffix(".gguf") }
    func browse(_ output: Bool) {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = !output
        p.canCreateDirectories = output
        if p.runModal() == .OK, let path = p.url?.path {
            if output { destination = path } else { source = path }
        }
    }
    func loadModel() {
        let panel = NSOpenPanel()
        panel.title = "Load a converted Qwen4 model"
        panel.message = "Choose the finished folder (Q4_K_M, Q8_0 or native) containing Chat with Qwen4.command. Only open trusted local launchers."
        panel.prompt = "Load model"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: destination, isDirectory: true)
        guard panel.runModal() == .OK, var folder = panel.url else { return }
        if folder.lastPathComponent == "pack" { folder.deleteLastPathComponent() }
        let launcher = folder.appendingPathComponent("Chat with Qwen4.command")
        guard FileManager.default.isExecutableFile(atPath: launcher.path),
              FileManager.default.fileExists(atPath: folder.appendingPathComponent("pack/index.txt").path)
        else {
            status = "Choose a finished model"
            log = "No chat launcher and pack found in " + folder.path + ". Select the quantization folder. Older conversions may need to be run again to generate the launcher."
            return
        }
        let confirm = NSAlert()
        confirm.messageText = "Start Strata in Terminal?"
        confirm.informativeText = "This runs " + launcher.path + ". Only continue if you trust this script. Stop any previous server with Control-C before switching models."
        confirm.addButton(withTitle: "Load model")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        if NSWorkspace.shared.open(launcher) {
            status = "Launcher opened"
            log = "Starting " + folder.path + ". Chat opens in your browser when ready. Keep Terminal open and press Control-C there to stop."
        } else {
            status = "Launch failed"
            log = "Could not open " + launcher.path
        }
    }
    func start(_ mode: String) {
        let p = Process(), pipe = Pipe()
        p.executableURL = root.appendingPathComponent(".venv/bin/python")
        p.currentDirectoryURL = root
        p.arguments = ["-u", "convert.py", mode, source, destination, format]
        p.standardOutput = pipe
        p.standardError = pipe
        log = ""
        stopped = false
        status = mode == "check" ? "Checking source" : "Converting"
        job = p
        do { try p.run() } catch {
            log = error.localizedDescription
            status = "Couldn’t start"
            job = nil
            return
        }
        DispatchQueue.global().async { [self] in
            while true {
                let data = pipe.fileHandleForReading.availableData
                if data.isEmpty { break }
                let s = String(decoding: data, as: UTF8.self).replacingOccurrences(of:"\r", with:"\n")
                DispatchQueue.main.async { [self] in log = String((log+s).suffix(18000)) }
            }
            p.waitUntilExit()
            DispatchQueue.main.async { [self] in
                status = stopped ? "Stopped" : p.terminationStatus != 0 ? "Failed" : mode == "check" ? "Checked" : "Pack created"
                job = nil
            }
        }
    }
}
struct Panel: View {
    @StateObject var m = Model()
    var body: some View {
        VStack(alignment:.leading, spacing:16) {
            Label("Strata Converter",systemImage:"square.3.layers.3d").font(.largeTitle.bold())
            Text("Qwen4 MoE  /  35B-A3B").foregroundStyle(.secondary)
            VStack(alignment:.leading, spacing:10) {
                Text("Hugging Face URL, model folder or first GGUF shard").bold()
                HStack { TextField("Model source",text:$m.source); Button("Browse…"){m.browse(false)} }
                Text("Working folder and final pack").bold()
                HStack { TextField("Destination",text:$m.destination); Button("Choose…"){m.browse(true)} }
                HStack {
                    Picker("Quantization",selection:$m.format) {
                        Text("Q4_K_M").tag("Q4_K_M")
                        Text("Q8_0").tag("Q8_0")
                    }.pickerStyle(.segmented).frame(width:275).disabled(m.gg)
                    Text(m.gg ? "Keeps existing quantization" : "Retains downloads and BF16 intermediate").foregroundStyle(.secondary)
                }
            }.textFieldStyle(.roundedBorder).disabled(m.job != nil)
            Divider()
            HStack {
                if m.job != nil { ProgressView().controlSize(.small) }
                Text(m.status).bold()
                Spacer()
                if let p = m.job {
                    Button("Stop"){ m.stopped = true; m.status = "Stopping"; if p.isRunning {p.terminate()} }.disabled(m.stopped)
                } else {
                    Button("Check source"){ m.start("check") }
                    Button("Convert for Strata"){m.start("run")}.buttonStyle(.borderedProminent)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    Text(m.log).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading)
                    Color.clear.frame(height:1).id("end")
                }.padding(12).background(.background,in:RoundedRectangle(cornerRadius:10))
                .onChange(of:m.log) { _, _ in proxy.scrollTo("end") }
            }
            HStack {
                Button("Load model…"){ m.loadModel() }.disabled(m.job != nil)
                Link("Open chat", destination: URL(string: "http://127.0.0.1:8794/")!)
                Spacer()
                Button("Show folder"){ NSWorkspace.shared.open(URL(fileURLWithPath:m.destination,isDirectory:true)) }
            }
        }.padding(24).frame(minWidth:740,minHeight:550)
        .onDisappear { if let p = m.job, p.isRunning {p.terminate()} }
    }
}

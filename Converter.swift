import SwiftUI
import AppKit

let root = Bundle.main.bundleURL.deletingLastPathComponent()
@main struct Converter: App {
    var body: some Scene {
        Window("Strata Converter", id: "main") { Panel() }
    }
}
@MainActor final class Model: ObservableObject {
    static let memoryGB = Int(ProcessInfo.processInfo.physicalMemory >> 30)
    static let recommended = memoryGB == 24 ? 7 : 0
    @Published var cache = Model.recommended
    var cacheLabel: String { cache == 0 ? "Auto" : "\(cache) GB" }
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
        panel.message = "Choose the finished folder (Q4_K_M, Q8_0 or native) containing strata-run.json."
        panel.prompt = "Load model"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: destination, isDirectory: true)
        guard panel.runModal() == .OK, var folder = panel.url else { return }
        if folder.lastPathComponent == "pack" { folder.deleteLastPathComponent() }
        guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("strata-run.json").path) else {
            status = "Choose a finished model"
            log = "Select a converted folder containing strata-run.json. For older packs rerun conversion with the same working folder."
            return
        }
        let confirm = NSAlert()
        confirm.messageText = "Start Strata in Terminal?"
        confirm.informativeText = "Metal cache: \(cacheLabel). Stop a previous server with Control-C first. This creates a separate launcher in \(folder.path)."
        confirm.addButton(withTitle: "Load model")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        start("prepare", folder: folder)
    }
    func start(_ mode: String, folder: URL? = nil) {
        let p = Process(), pipe = Pipe()
        p.executableURL = root.appendingPathComponent(".venv/bin/python")
        p.currentDirectoryURL = root
        p.arguments = ["-u", "convert.py", mode, folder?.path ?? source, destination, format, String(cache)]
        p.standardOutput = pipe
        p.standardError = pipe
        log = ""
        stopped = false
        status = mode == "check" ? "Checking source" : folder != nil ? "Preparing chat" : "Converting"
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
                if let folder, !stopped, p.terminationStatus == 0 {
                    let opened = NSWorkspace.shared.open(folder.appendingPathComponent("Load in Strata.command"))
                    status = opened ? "Launcher opened" : "Launch failed"
                    log += opened ? "\nKeep Terminal open. Control-C stops the server." : "\nCheck Terminal permissions."
                }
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
                HStack {
                    Picker("Metal expert cache", selection: $m.cache) {
                        Text("Auto").tag(0)
                        ForEach(1...min(16, Model.memoryGB / 2), id: \.self) { size in
                            Text("\(size) GB").tag(size)
                        }
                    }.frame(width: 215)
                    Text("\(Model.memoryGB) GB unified memory").foregroundStyle(.secondary)
                    Spacer()
                    Button(Model.recommended == 7 ? "Recommended: 7 GB" : "Recommended: Auto") {
                        m.cache = Model.recommended
                    }
                }
                Text("Applies on conversion or next load. Reduce the cache if memory pressure rises.").font(.caption).foregroundStyle(.secondary)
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
        }.padding(24).frame(minWidth:740,minHeight:625)
        .onDisappear { if let p = m.job, p.isRunning {p.terminate()} }
    }
}

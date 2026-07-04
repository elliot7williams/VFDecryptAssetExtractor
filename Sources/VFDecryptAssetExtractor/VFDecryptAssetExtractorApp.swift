import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct VFDecryptAssetExtractorApp: App {
    init() {
        if let iconURL = Bundle.main.resourceURL?.appendingPathComponent("AppIcon.icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @StateObject private var model = ExtractorModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 12) {
                PathRow(
                    title: "Encrypted DMG",
                    placeholder: "Choose a .dmg file",
                    path: $model.dmgPath,
                    action: model.chooseDMG
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("vfdecrypt Key")
                        .font(.headline)
                    SecureField("Paste the hex key", text: $model.key)
                        .textFieldStyle(.roundedBorder)
                }

                PathRow(
                    title: "Output Folder",
                    placeholder: "Choose where extracted files should go",
                    path: $model.outputPath,
                    action: model.chooseOutputFolder
                )

                PathRow(
                    title: "vfdecrypt Binary Override",
                    placeholder: "Optional: the app uses its bundled vfdecrypt by default",
                    path: $model.vfdecryptPath,
                    action: model.chooseVFDecrypt
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("Source Path Inside DMG")
                        .font(.headline)
                    TextField("Optional, for example: System/Library", text: $model.sourcePath)
                        .textFieldStyle(.roundedBorder)
                }

                Toggle("Copy full mounted filesystem", isOn: $model.copyAll)
                Toggle("Remove decrypted DMG after extraction", isOn: $model.removeDecrypted)
            }

            HStack {
                Button {
                    model.runExtraction()
                } label: {
                    Label(model.isRunning ? "Extracting..." : "Extract Assets", systemImage: "arrow.down.doc")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canRun)

                Button {
                    model.cancel()
                } label: {
                    Label("Cancel", systemImage: "xmark.circle")
                }
                .disabled(!model.isRunning)

                Button {
                    model.openOutputFolder()
                } label: {
                    Label("Open Folder", systemImage: "folder")
                }
                .disabled(!model.canOpenOutputFolder)

                Spacer()

                Text(model.statusText)
                    .foregroundStyle(model.statusColor)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Log")
                    .font(.headline)

                ScrollViewReader { proxy in
                    ScrollView {
                        Text(model.log.isEmpty ? "Ready." : model.log)
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id("log-end")
                    }
                    .frame(height: 190)
                    .padding(10)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color(nsColor: .separatorColor))
                    )
                    .onChange(of: model.log) { _ in
                        proxy.scrollTo("log-end", anchor: .bottom)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(width: 860)
        .frame(minHeight: 760)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "externaldrive.badge.timemachine")
                .font(.system(size: 38))
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 4) {
                Text("VFDecrypt Asset Extractor")
                    .font(.largeTitle.bold())
                Text("Decrypt an iPhone firmware DMG and copy out assets.")
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }
}

struct PathRow: View {
    let title: String
    let placeholder: String
    @Binding var path: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            HStack {
                TextField(placeholder, text: $path)
                    .textFieldStyle(.roundedBorder)
                Button(action: action) {
                    Label("Choose", systemImage: "folder")
                }
            }
        }
    }
}

@MainActor
final class ExtractorModel: ObservableObject {
    @Published var dmgPath = "/Users/elliotwilliams/Downloads/iPhone3,1_4.3.5_8L1_Restore/038-2288-002.dmg"
    @Published var key = ""
    @Published var outputPath = "/Volumes/Disk 1/Users/elliot/Downloads/vfdecrypt-full-app-test"
    @Published var vfdecryptPath = ""
    @Published var sourcePath = ""
    @Published var copyAll = false
    @Published var removeDecrypted = false
    @Published var isRunning = false
    @Published var log = ""
    @Published var lastExitCode: Int32?

    private var process: Process?
    private var temporaryKeyFile: URL?

    var canRun: Bool {
        !isRunning && !dmgPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canOpenOutputFolder: Bool {
        !outputPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var statusText: String {
        if isRunning { return "Running" }
        guard let lastExitCode else { return "Idle" }
        return lastExitCode == 0 ? "Finished" : "Failed"
    }

    var statusColor: Color {
        if isRunning { return .blue }
        guard let lastExitCode else { return .secondary }
        return lastExitCode == 0 ? .green : .red
    }

    func chooseDMG() {
        let panel = NSOpenPanel()
        panel.title = "Choose Encrypted DMG"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "dmg")].compactMap { $0 }

        if panel.runModal() == .OK, let url = panel.url {
            dmgPath = url.path
            if outputPath.isEmpty {
                outputPath = defaultOutputPath(for: url)
            }
        }
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Output Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            outputPath = url.path
        }
    }

    func chooseVFDecrypt() {
        let panel = NSOpenPanel()
        panel.title = "Choose vfdecrypt Binary Override"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            vfdecryptPath = url.path
        }
    }

    func runExtraction() {
        guard canRun else { return }

        do {
            let script = try extractorScriptPath()
            let keyFile = try writeTemporaryKeyFile()
            temporaryKeyFile = keyFile

            var arguments = [
                script,
                "--dmg", dmgPath,
                "--key-file", keyFile.path,
                "--out", outputPath
            ]

            if !sourcePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                arguments.append(contentsOf: ["--source", sourcePath])
            }

            if copyAll {
                arguments.append("--copy-all")
            }

            if removeDecrypted {
                arguments.append("--remove-decrypted")
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = arguments

            var environment = ProcessInfo.processInfo.environment
            let processTemporaryDirectory = try temporaryDirectoryForRun()
            environment["TMPDIR"] = processTemporaryDirectory.path + "/"
            if !vfdecryptPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                environment["VFDECRYPT"] = vfdecryptPath
            }
            process.environment = environment

            let outputPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = outputPipe

            outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
                Task { @MainActor in
                    self?.log.append(text)
                }
            }

            process.terminationHandler = { [weak self] finishedProcess in
                outputPipe.fileHandleForReading.readabilityHandler = nil
                Task { @MainActor in
                    self?.lastExitCode = finishedProcess.terminationStatus
                    self?.isRunning = false
                    self?.process = nil
                    self?.removeTemporaryKeyFile()
                }
            }

            log = ""
            lastExitCode = nil
            isRunning = true
            self.process = process
            try process.run()
        } catch {
            appendError(error.localizedDescription)
            isRunning = false
            lastExitCode = 1
            removeTemporaryKeyFile()
        }
    }

    func cancel() {
        process?.terminate()
        appendLog("Cancel requested.\n")
    }

    func openOutputFolder() {
        let trimmedOutputPath = outputPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOutputPath.isEmpty else { return }

        let outputURL = URL(fileURLWithPath: trimmedOutputPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
            NSWorkspace.shared.open(outputURL)
        } catch {
            appendError(error.localizedDescription)
            lastExitCode = 1
        }
    }

    private func appendLog(_ text: String) {
        log.append(text)
    }

    private func appendError(_ text: String) {
        log.append("error: \(text)\n")
    }

    private func defaultOutputPath(for dmgURL: URL) -> String {
        let base = dmgURL.deletingPathExtension().lastPathComponent
        return dmgURL.deletingLastPathComponent().appendingPathComponent("\(base)-assets").path
    }

    private func extractorScriptPath() throws -> String {
        let fileManager = FileManager.default
        let resourceScript = Bundle.main.resourceURL?.appendingPathComponent("vfdecrypt_extract_assets.sh").path
        let currentDirectory = fileManager.currentDirectoryPath
        let candidates = [
            resourceScript,
            "\(currentDirectory)/vfdecrypt_extract_assets.sh",
            "\(currentDirectory)/../vfdecrypt_extract_assets.sh",
            "\(currentDirectory)/tools/vfdecrypt_extract_assets.sh"
        ].compactMap { $0 }

        for path in candidates where fileManager.isExecutableFile(atPath: path) {
            return path
        }

        throw ExtractorError.missingScript
    }

    private func writeTemporaryKeyFile() throws -> URL {
        let directory = try temporaryDirectoryForRun()

        let file = directory.appendingPathComponent(UUID().uuidString)
        try key.trimmingCharacters(in: .whitespacesAndNewlines).write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return file
    }

    private func temporaryDirectoryForRun() throws -> URL {
        let trimmedOutputPath = outputPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let outputURL = URL(fileURLWithPath: trimmedOutputPath, isDirectory: true)
        let directory = outputURL.appendingPathComponent(".VFDecryptAssetExtractor.tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func removeTemporaryKeyFile() {
        guard let temporaryKeyFile else { return }
        try? FileManager.default.removeItem(at: temporaryKeyFile)
        self.temporaryKeyFile = nil
    }
}

enum ExtractorError: LocalizedError {
    case missingScript

    var errorDescription: String? {
        switch self {
        case .missingScript:
            return "Could not find vfdecrypt_extract_assets.sh in the app bundle or project tools folder."
        }
    }
}

import Foundation

@MainActor
final class LocalCLIService: ObservableObject {
    static let shared = LocalCLIService()

    @Published var claudePath: String?
    @Published var claudeVersion: String = ""
    @Published var codexPath: String?
    @Published var codexVersion: String = ""
    @Published var lastTestMessage: String = ""
    @Published var isTesting: Bool = false

    private init() {
        refreshInstalledCLIs()
    }

    func refreshInstalledCLIs(settings: AppSettings? = nil) {
        let customClaude = settings?.claudeCLIPath.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let customCodex = settings?.codexCLIPath.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        claudePath = resolveExecutable(name: "claude", customPath: customClaude)
        codexPath = resolveExecutable(name: "codex", customPath: customCodex)

        Task {
            if let path = claudePath {
                let ver = await quickVersion(executable: path)
                await MainActor.run { self.claudeVersion = ver }
            } else {
                await MainActor.run { self.claudeVersion = "" }
            }

            if let path = codexPath {
                let ver = await quickVersion(executable: path)
                await MainActor.run { self.codexVersion = ver }
            } else {
                await MainActor.run { self.codexVersion = "" }
            }
        }
    }

    func resolveExecutable(name: String, customPath: String) -> String? {
        let fm = FileManager.default
        if !customPath.isEmpty {
            let expanded = NSString(string: customPath).expandingTildeInPath
            if fm.isExecutableFile(atPath: expanded) {
                return expanded
            }
        }

        let home = fm.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "\(home)/.npm-global/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    // MARK: - Claude Code CLI (`claude -p`)

    func runClaude(system: String, user: String, settings: AppSettings) async throws -> String {
        guard let execPath = resolveExecutable(name: "claude", customPath: settings.claudeCLIPath) else {
            throw NSError(
                domain: "Wipa.ClaudeCLI",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "ไม่พบคำสั่ง claude บนเครื่อง กรุณาติดตั้ง Claude Code CLI หรือระบุพาธในหน้าตั้งค่า"]
            )
        }

        var args = [
            "-p",
            "--output-format", "text",
            "--no-session-persistence",
            "--tools", "",
            "--system-prompt", system
        ]
        let model = settings.claudeCLIModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !model.isEmpty {
            args.append(contentsOf: ["--model", model])
        }

        let output = try await runProcess(executable: execPath, arguments: args, stdinText: user)
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "Wipa.ClaudeCLI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Claude CLI ไม่ได้ส่งข้อความตอบกลับ"])
        }
        return trimmed
    }

    // MARK: - Codex CLI (`codex exec`)

    func runCodex(system: String, user: String, settings: AppSettings) async throws -> String {
        guard let execPath = resolveExecutable(name: "codex", customPath: settings.codexCLIPath) else {
            throw NSError(
                domain: "Wipa.CodexCLI",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "ไม่พบคำสั่ง codex บนเครื่อง กรุณาติดตั้ง Codex CLI หรือระบุพาธในหน้าตั้งค่า"]
            )
        }

        let tempOut = FileManager.default.temporaryDirectory
            .appendingPathComponent("wipa-codex-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: tempOut) }

        var args = [
            "exec",
            "--skip-git-repo-check",
            "--ephemeral",
            "-s", "read-only",
            "-o", tempOut.path
        ]
        let model = settings.codexCLIModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !model.isEmpty {
            args.append(contentsOf: ["-m", model])
        }
        args.append("-")

        let combinedPrompt = """
        [SYSTEM INSTRUCTIONS]
        \(system)

        [USER INPUT]
        \(user)
        """

        let stdout = try await runProcess(executable: execPath, arguments: args, stdinText: combinedPrompt)

        if let fileText = try? String(contentsOf: tempOut, encoding: .utf8) {
            let trimmed = fileText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        let fallback = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fallback.isEmpty else {
            throw NSError(domain: "Wipa.CodexCLI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Codex CLI ไม่ได้ส่งข้อความตอบกลับ"])
        }
        return fallback
    }

    // MARK: - Test Helper

    func testCLI(provider: AIProvider, settings: AppSettings) async {
        isTesting = true
        lastTestMessage = "กำลังทดสอบเรียก CLI..."
        do {
            let reply: String
            switch provider {
            case .claudeCLI:
                reply = try await runClaude(
                    system: "Reply with a single short Thai confirmation sentence.",
                    user: "ทดสอบเชื่อมต่อจากแอป Wipa (วิภา)",
                    settings: settings
                )
            case .codexCLI:
                reply = try await runCodex(
                    system: "Reply with a single short Thai confirmation sentence.",
                    user: "ทดสอบเชื่อมต่อจากแอป Wipa (วิภา)",
                    settings: settings
                )
            default:
                reply = "ไม่รองรับการทดสอบ CLI สำหรับโหมดนี้"
            }
            lastTestMessage = "เชื่อมต่อสำเร็จ: \(reply)"
        } catch {
            lastTestMessage = "ทดสอบไม่สำเร็จ: \(error.localizedDescription)"
        }
        isTesting = false
    }

    // MARK: - Subprocess Execution

    private nonisolated static func extractConciseCLIError(_ raw: String) -> String {
        let lines = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        // Look for JSON API error lines like: ERROR: {"type":"error",...,"message":"..."}
        for line in lines.reversed() {
            if let range = line.range(of: #"\"message\"\s*:\s*\"([^\"]+)\""#, options: .regularExpression) {
                let match = String(line[range])
                if let colonIdx = match.firstIndex(of: ":") {
                    let msg = match[match.index(after: colonIdx)...]
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \""))
                    if !msg.isEmpty {
                        return "\(msg)\n\n(ดูรายละเอียด Log เต็มได้ที่หน้า ตั้งค่า > Diagnostic Log)"
                    }
                }
            }
        }
        if let errLine = lines.reversed().first(where: { $0.hasPrefix("ERROR:") || $0.contains("Not logged in") || $0.contains("error:") }) {
            return "\(errLine.prefix(260))\n\n(ดูรายละเอียด Log เต็มได้ที่หน้า ตั้งค่า > Diagnostic Log)"
        }
        return String(raw.prefix(300))
    }

    private func quickVersion(executable: String) async -> String {
        (try? await runProcess(executable: executable, arguments: ["--version"], stdinText: nil))?
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func runProcess(executable: String, arguments: [String], stdinText: String?) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments

                // Ensure standard user PATH when launched from Finder/Dock
                var env = ProcessInfo.processInfo.environment
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let extraPaths = [
                    "\(home)/.local/bin",
                    "/opt/homebrew/bin",
                    "/usr/local/bin",
                    "/usr/bin",
                    "/bin"
                ]
                let currentPath = env["PATH"] ?? ""
                env["PATH"] = (extraPaths + [currentPath]).filter { !$0.isEmpty }.joined(separator: ":")
                process.environment = env

                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                if let stdinText {
                    let inPipe = Pipe()
                    process.standardInput = inPipe
                    if let data = stdinText.data(using: .utf8) {
                        inPipe.fileHandleForWriting.write(data)
                    }
                    try? inPipe.fileHandleForWriting.close()
                }

                do {
                    try process.run()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()

                    let stdout = String(data: outData, encoding: .utf8) ?? ""
                    let stderr = String(data: errData, encoding: .utf8) ?? ""

                    if process.terminationStatus == 0 {
                        continuation.resume(returning: stdout)
                    } else {
                        let rawMsg = stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                            : stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanMsg = Self.extractConciseCLIError(rawMsg)
                        Task { @MainActor in
                            WipaLogger.shared.error("CLI", "Full CLI failure output:\n\(rawMsg.prefix(2000))")
                        }
                        continuation.resume(throwing: NSError(
                            domain: "Wipa.CLI",
                            code: Int(process.terminationStatus),
                            userInfo: [NSLocalizedDescriptionKey: cleanMsg.isEmpty ? "CLI exited with status \(process.terminationStatus)" : cleanMsg]
                        ))
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

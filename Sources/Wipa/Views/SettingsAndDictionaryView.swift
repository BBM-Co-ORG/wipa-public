import SwiftUI
import AppKit

struct DictionaryView: View {
    @ObservedObject var store = WipaStore.shared

    @State private var spokenTerm: String = ""
    @State private var replacement: String = ""
    @State private var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("พจนานุกรมคำเฉพาะ (Personal Dictionary)")
                    .font(.title2.bold())
                Text("เพิ่มชื่อคน ชื่อโปรเจกต์ หรือศัพท์เทคนิค เพื่อให้ Wipa สะกดตรงใจทั้งตอนพิมพ์ด้วยเสียงและถอดเทปประชุม")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                TextField("คำที่ได้ยิน (เช่น วิภา)", text: $spokenTerm)
                    .textFieldStyle(.roundedBorder)
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                TextField("คำที่ต้องการให้เขียน (เช่น Wipa)", text: $replacement)
                    .textFieldStyle(.roundedBorder)
                TextField("หมายเหตุ (ไม่บังคับ)", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                Button("เพิ่มคำ") {
                    addEntry()
                }
                .buttonStyle(.borderedProminent)
                .disabled(spokenTerm.trimmingCharacters(in: .whitespaces).isEmpty || replacement.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            List {
                ForEach($store.dictionary) { $entry in
                    HStack(spacing: 12) {
                        Toggle("", isOn: $entry.isEnabled)
                            .labelsHidden()
                        Text(entry.spokenTerm)
                            .font(.body.bold())
                            .frame(minWidth: 140, alignment: .leading)
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                        Text(entry.replacement)
                            .font(.body)
                            .foregroundStyle(.cyan)
                            .frame(minWidth: 140, alignment: .leading)
                        Text(entry.note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            store.dictionary.removeAll { $0.id == entry.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
        .padding(24)
    }

    private func addEntry() {
        let entry = DictionaryEntry(
            spokenTerm: spokenTerm.trimmingCharacters(in: .whitespacesAndNewlines),
            replacement: replacement.trimmingCharacters(in: .whitespacesAndNewlines),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        store.dictionary.insert(entry, at: 0)
        spokenTerm = ""
        replacement = ""
        note = ""
    }
}

struct SettingsView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var speech = SpeechService.shared
    @ObservedObject var hotkeys = HotkeyAndPasteService.shared
    @ObservedObject var openThai = OpenThaiStreamingService.shared
    @ObservedObject var localCLI = LocalCLIService.shared
    @ObservedObject var systemCapture = SystemMeetingCaptureService.shared
    @ObservedObject var logger = WipaLogger.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("ตั้งค่า Wipa & สิทธิ์ระบบ macOS")
                    .font(.system(size: 22, weight: .semibold))
                    .kerning(-0.35)
                    .foregroundStyle(WipaTheme.textPrimary)

                // Appearance & Liquid Glass Finish
                settingsCard(title: "ธีมหน้าจอ & ผิวกระจก (Liquid Glass)", icon: store.settings.appearance.icon) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("โหมดสี")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(WipaTheme.textSecondary)
                            Picker("โหมดแสดงผล", selection: $store.settings.appearance) {
                                ForEach(AppAppearance.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("ระดับความใสและเงาแก้ว (Glass Finish)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(WipaTheme.textSecondary)
                            Picker("ผิวกระจก", selection: $store.settings.glassFinish) {
                                ForEach(GlassFinish.allCases) { finish in
                                    Text(finish.displayName).tag(finish)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Text("เลือกความใสของกระจก Liquid Glass ได้ 3 ระดับ (Quiet Glass สบายตาสุด • Liquid Gloss สมดุลใสเงา • Prism Crystal ใสและแสงปริซึมจัดเต็ม)")
                            .font(.caption)
                            .foregroundStyle(WipaTheme.textSecondary)
                    }
                }

                // AI Provider (LLM)
                settingsCard(title: "ตัวประมวลผล AI — เกลาคำ / สรุปประชุม / AI Agent", icon: "sparkles") {
                    Picker("โหมด AI (LLM)", selection: $store.settings.provider) {
                        ForEach(AIProvider.allCases) { provider in
                            Text(provider.displayName).tag(provider)
                        }
                    }

                    if store.settings.provider == .openThai {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Circle()
                                    .fill(openThai.llmReachable ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                                Text(openThai.llmReachable ? "เชื่อมต่อ OpenThai / Ollama Server สำเร็จ" : "ยังไม่พบ OpenThai LLM Server ที่ URL ด้านล่าง")
                                    .font(.caption.bold())
                                Spacer()
                                Button("ตรวจการเชื่อมต่อ & ดึงโมเดล") {
                                    Task { await openThai.checkEndpoints(settings: store.settings) }
                                }
                                .controlSize(.small)
                            }

                            TextField("OpenAI-Compatible Base URL (Ollama: http://127.0.0.1:11434/v1 หรือ vLLM Server)", text: $store.settings.openThaiLLMBaseURL)
                                .textFieldStyle(.roundedBorder)

                            HStack {
                                TextField("ชื่อโมเดล (เช่น openthai2.0 หรือโมเดลใน Ollama)", text: $store.settings.openThaiLLMModel)
                                    .textFieldStyle(.roundedBorder)
                                if !openThai.availableLLMModels.isEmpty {
                                    Menu("เลือกจาก Server") {
                                        ForEach(openThai.availableLLMModels, id: \.self) { m in
                                            Button(m) { store.settings.openThaiLLMModel = m }
                                        }
                                    }
                                    .controlSize(.small)
                                }
                            }

                            SecureField("API Key (เว้นว่างได้สำหรับ Local Ollama)", text: $store.settings.openThaiLLMAPIKey)
                                .textFieldStyle(.roundedBorder)

                            Text("ไม่จำเป็นต้องฝังโมเดลไว้ใน Wipa.app — สามารถรันผ่าน Ollama บนเครื่อง หรือชี้ไปที่ Server กลาง (vLLM) เพื่อให้เครื่องเบาและรองรับ Web App ร่วมกันในอนาคต")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if store.settings.provider == .claudeCLI {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Circle()
                                    .fill(localCLI.claudePath != nil ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                                Text(localCLI.claudePath != nil
                                     ? "พบ Claude Code CLI: \(localCLI.claudeVersion.isEmpty ? localCLI.claudePath! : localCLI.claudeVersion)"
                                     : "ยังไม่พบคำสั่ง claude บนเครื่อง")
                                    .font(.caption.bold())
                                Spacer()
                                Button(localCLI.isTesting ? "กำลังทดสอบ..." : "ทดสอบ Claude CLI") {
                                    Task { await localCLI.testCLI(provider: .claudeCLI, settings: store.settings) }
                                }
                                .controlSize(.small)
                                .disabled(localCLI.isTesting || localCLI.claudePath == nil)
                            }
                            TextField("พาธคำสั่ง claude (เว้นว่างเพื่อค้นหาอัตโนมัติ)", text: $store.settings.claudeCLIPath)
                                .textFieldStyle(.roundedBorder)
                            TextField("รุ่นโมเดล (ไม่บังคับ เช่น sonnet, haiku — เว้นว่างใช้ค่าเริ่มต้นของ CLI)", text: $store.settings.claudeCLIModel)
                                .textFieldStyle(.roundedBorder)
                            if !localCLI.lastTestMessage.isEmpty {
                                Text(localCLI.lastTestMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("จับคู่กับ OpenThai 2.0 ASR Streaming หรือ Apple Speech เพื่อถอดเสียง แล้วส่งให้ Claude Code CLI (`claude -p`) ช่วยเกลาคำ สรุปประชุม และวางแผนงาน")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if store.settings.provider == .codexCLI {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Circle()
                                    .fill(localCLI.codexPath != nil ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                                Text(localCLI.codexPath != nil
                                     ? "พบ Codex CLI: \(localCLI.codexVersion.isEmpty ? localCLI.codexPath! : localCLI.codexVersion)"
                                     : "ยังไม่พบคำสั่ง codex บนเครื่อง")
                                    .font(.caption.bold())
                                Spacer()
                                Button(localCLI.isTesting ? "กำลังทดสอบ..." : "ทดสอบ Codex CLI") {
                                    Task { await localCLI.testCLI(provider: .codexCLI, settings: store.settings) }
                                }
                                .controlSize(.small)
                                .disabled(localCLI.isTesting || localCLI.codexPath == nil)
                            }
                            TextField("พาธคำสั่ง codex (เว้นว่างเพื่อค้นหาอัตโนมัติ)", text: $store.settings.codexCLIPath)
                                .textFieldStyle(.roundedBorder)
                            TextField("รุ่นโมเดล (ไม่บังคับ เช่น o4-mini, gpt-5 — เว้นว่างใช้ค่าเริ่มต้นของ CLI)", text: $store.settings.codexCLIModel)
                                .textFieldStyle(.roundedBorder)
                            if !localCLI.lastTestMessage.isEmpty {
                                Text(localCLI.lastTestMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("จับคู่กับ OpenThai 2.0 ASR Streaming หรือ Apple Speech เพื่อถอดเสียง แล้วส่งให้ Codex CLI (`codex exec`) ช่วยเกลาคำ สรุปประชุม และวางแผนงาน")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if store.settings.provider == .gemini {
                        VStack(alignment: .leading, spacing: 8) {
                            SecureField("Gemini API Key (AIza...)", text: $store.settings.geminiAPIKey)
                                .textFieldStyle(.roundedBorder)
                            TextField("Model (เช่น gemini-2.5-flash)", text: $store.settings.geminiModel)
                                .textFieldStyle(.roundedBorder)
                            Text("Gemini รองรับไฟล์เสียงภาษาไทย-อังกฤษผสมกันโดยตรง ทั้งพิมพ์เสียง, สรุปประชุม/Mind Map และผู้ช่วยวิภาในคอลเดียว")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if store.settings.provider == .openAI {
                        VStack(alignment: .leading, spacing: 8) {
                            SecureField("OpenAI API Key (sk-...)", text: $store.settings.openAIAPIKey)
                                .textFieldStyle(.roundedBorder)
                            TextField("Chat Model (เช่น gpt-4o-mini)", text: $store.settings.openAIModel)
                                .textFieldStyle(.roundedBorder)
                        }
                    } else {
                        Text("โหมด On-Device ใช้ Apple Speech Recognition บนเครื่อง Mac โดยตรง ไม่ต้องใช้ API Key และสามารถอัปเกรดเป็น OpenThai 2.0 / Gemini / OpenAI ได้ทุกเมื่อ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // ASR Streaming Engine (OpenThai 2.0 ASR Streaming)
                settingsCard(title: "เครื่องยนต์ถอดเสียง (ASR) — รองรับ OpenThai 2.0 ASR Streaming", icon: "waveform") {
                    Picker("ตัวถอดเสียง (Speech-to-Text)", selection: $store.settings.asrEngine) {
                        ForEach(ASREngine.allCases) { engine in
                            Text(engine.displayName).tag(engine)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Circle()
                                .fill(openThai.serverReachable ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text(openThai.serverReachable
                                 ? "OpenThai 2.0 ASR Streaming พร้อมใช้งาน (WebSocket /v1/live & /v1/transcribe)"
                                 : "ยังไม่ได้เปิด OpenThai ASR Server (หรือชี้ไปที่ Server ภายนอก)")
                                .font(.caption.bold())
                            Spacer()
                            Button("ทดสอบ ASR") {
                                Task { await openThai.checkEndpoints(settings: store.settings) }
                            }
                            .controlSize(.small)
                        }

                        TextField("OpenThai ASR Server URL (Local: http://127.0.0.1:18081 หรือ Remote Server)", text: $store.settings.openThaiASRBaseURL)
                            .textFieldStyle(.roundedBorder)

                        Picker("ระดับความหน่วง (Latency Profile)", selection: $store.settings.openThaiASRLatency) {
                            ForEach(OpenThaiLatencyProfile.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }

                        HStack(spacing: 10) {
                            Label(
                                openThai.isLocalASRModelDownloaded
                                    ? "พบไฟล์โมเดลภายนอกแล้ว (~650MB)"
                                    : "ยังไม่ได้ดาวน์โหลดโมเดลลงเครื่อง (รัน scripts/setup-openthai-asr.sh)",
                                systemImage: openThai.isLocalASRModelDownloaded ? "checkmark.circle.fill" : "arrow.down.circle"
                            )
                            .font(.caption)
                            .foregroundStyle(openThai.isLocalASRModelDownloaded ? .green : .secondary)

                            Spacer()

                            Button(openThai.isLocalServerManaged ? "หยุด Local ASR" : "เปิด Local ASR") {
                                if openThai.isLocalServerManaged {
                                    openThai.stopLocalSidecar()
                                } else {
                                    openThai.startLocalSidecarIfAvailable()
                                    Task {
                                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                                        await openThai.checkEndpoints(settings: store.settings)
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("เปิดโฟลเดอร์โมเดล") {
                                NSWorkspace.shared.open(openThai.externalModelsDirectory)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if !openThai.statusNote.isEmpty {
                            Text(openThai.statusNote)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Text("ไฟล์โมเดล OpenThai 2.0 ASR (INT8 ~650MB) ถูกแยกเก็บไว้ที่ ~/Library/Application Support/Wipa/Models/ ไม่ได้ฝังใน Wipa.app ทำให้ตัวแอปยังเบา และสลับไปใช้ Remote Server ได้ทันทีแค่เปลี่ยน URL")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.secondary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // macOS Permissions
                settingsCard(title: "สิทธิ์ฮาร์ดแวร์และระบบ macOS", icon: "lock.shield.fill") {
                    permissionRow(
                        title: "ไมโครโฟน (Microphone)",
                        granted: recorder.microphoneAuthorized,
                        actionTitle: "ขอสิทธิ์"
                    ) {
                        Task { _ = await recorder.requestMicrophonePermission() }
                    }

                    permissionRow(
                        title: "Apple Speech Recognition (สำหรับโหมดออฟไลน์)",
                        granted: speech.authorizationStatus == .authorized,
                        actionTitle: "ขอสิทธิ์"
                    ) {
                        Task { _ = await speech.requestPermission() }
                    }

                    permissionRow(
                        title: "Accessibility (สำหรับ Auto-Paste ⌘V ลงทุกแอป)",
                        granted: hotkeys.isAccessibilityTrusted,
                        actionTitle: "เปิด System Settings"
                    ) {
                        hotkeys.requestAccessibilityPermission()
                        hotkeys.openAccessibilitySettings()
                    }

                    permissionRow(
                        title: "Screen & System Audio Recording (อัดประชุมไร้บอท & เก็บสไลด์)",
                        granted: systemCapture.isScreenCaptureAuthorized,
                        actionTitle: "เปิด System Settings"
                    ) {
                        systemCapture.requestScreenCapturePermission()
                        systemCapture.openScreenCaptureSettings()
                    }

                    HStack {
                        Label(
                            hotkeys.isHotkeyRegistered
                                ? "คีย์ลัดทั่วระบบพร้อมใช้งาน: \(store.settings.dictationHotkey.symbolLabel) (พิมพ์เสียง) และ \(store.settings.agentHotkey.symbolLabel) (ผู้ช่วย)"
                                : "คีย์ลัดบางตัวชนกับแอปอื่น กรุณาเปลี่ยนปุ่มด้านล่าง",
                            systemImage: hotkeys.isHotkeyRegistered ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(hotkeys.isHotkeyRegistered ? WipaTheme.statusReady : WipaTheme.statusRecording)
                        Spacer()
                        Button("รีเฟรชสถานะ") {
                            hotkeys.refreshAccessibilityStatus()
                            recorder.refreshMicrophoneStatus()
                            speech.refreshStatus()
                            systemCapture.refreshPermissionStatus()
                            hotkeys.registerHotkeys(
                                dictationPreset: store.settings.dictationHotkey,
                                agentPreset: store.settings.agentHotkey
                            )
                        }
                        .controlSize(.small)
                    }

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("คีย์ลัดพิมพ์เสียง")
                                .font(.caption.bold())
                                .foregroundStyle(WipaTheme.textSecondary)
                            Picker("คีย์ลัดพิมพ์เสียง", selection: $store.settings.dictationHotkey) {
                                ForEach(DictationHotkeyPreset.allCases) { p in
                                    Text(p.displayName).tag(p)
                                }
                            }
                            .labelsHidden()
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("คีย์ลัดผู้ช่วยวิภา")
                                .font(.caption.bold())
                                .foregroundStyle(WipaTheme.textSecondary)
                            Picker("คีย์ลัดผู้ช่วยวิภา", selection: $store.settings.agentHotkey) {
                                ForEach(AgentHotkeyPreset.allCases) { p in
                                    Text(p.displayName).tag(p)
                                }
                            }
                            .labelsHidden()
                        }
                    }

                    if let warning = hotkeys.hotkeyWarningMessage {
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(WipaTheme.statusRecording)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(WipaTheme.statusRecordingSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    if !hotkeys.isAccessibilityTrusted {
                        Text("หากเปิดสวิตช์ Wipa ใน System Settings > Privacy & Security > Accessibility แล้วแต่ยังไม่เปลี่ยนเป็นสีเขียว ให้กดปุ่มลบ (-) รายการ Wipa เก่าออกแล้วบวก (+) ไฟล์ Wipa.app ใหม่ (เนื่องจาก macOS จำลายเซ็นของบิลด์เก่า)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                // Agent & Server Integrations
                settingsCard(title: "การเชื่อมต่อ AI Agent & Automation (รองรับต่อ Server ภายหลัง)", icon: "network") {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("โฟลเดอร์บันทึกไฟล์โน้ต Markdown", text: $store.settings.workspaceNotesPath)
                            .textFieldStyle(.roundedBorder)
                        TextField("ชื่อ macOS Shortcut เริ่มต้น (ไม่บังคับ)", text: $store.settings.defaultShortcutName)
                            .textFieldStyle(.roundedBorder)
                        TextField("Webhook URL (เช่น n8n, Make หรือ Backend Server ของคุณ)", text: $store.settings.webhookURL)
                            .textFieldStyle(.roundedBorder)
                        Text("ข้อมูลทั้งหมดของ Wipa เก็บเป็น JSON มาตรฐานที่ ~/Library/Application Support/Wipa/ ทำให้ต่อยอดเชื่อมกับ Web App / Server-based Backend ในอนาคตได้ทันที")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Diagnostic Logs Viewer
                settingsCard(title: "บันทึกการทำงานของระบบ (Diagnostic Log)", icon: "doc.text.magnifyingglass") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text(logger.logFileURL.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(WipaTheme.textTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("คัดลอก Log") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(logger.allRecentText(), forType: .string)
                            }
                            .controlSize(.small)
                            Button("เปิดไฟล์ Log") {
                                NSWorkspace.shared.open(logger.logFileURL)
                            }
                            .controlSize(.small)
                            Button("ล้าง") {
                                logger.clear()
                            }
                            .controlSize(.small)
                        }

                        ScrollView {
                            Text(logger.recentLines.isEmpty ? "ยังไม่มีบันทึก Log" : logger.recentLines.suffix(60).joined(separator: "\n"))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(WipaTheme.textSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                        }
                        .frame(height: 170)
                        .background(WipaTheme.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .padding(24)
        }
        .onAppear {
            hotkeys.refreshAccessibilityStatus()
            recorder.refreshMicrophoneStatus()
            speech.refreshStatus()
            systemCapture.refreshPermissionStatus()
            localCLI.refreshInstalledCLIs(settings: store.settings)
            Task { await openThai.checkEndpoints(settings: store.settings) }
        }
    }

    private func settingsCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(WipaTheme.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wipaCard(cornerRadius: 14, padding: 18)
    }

    private func permissionRow(title: String, granted: Bool, actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? WipaTheme.statusReady : WipaTheme.agentIcon)
            Text(title)
                .font(.system(size: 13.5))
                .foregroundStyle(WipaTheme.textPrimary)
            Spacer()
            if granted {
                WipaPillBadge(
                    text: "อนุญาตแล้ว",
                    ink: WipaTheme.statusReady,
                    tint: WipaTheme.statusReadySoft
                )
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }
}

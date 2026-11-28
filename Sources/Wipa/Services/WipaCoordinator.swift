import Foundation
import AppKit

@MainActor
final class WipaCoordinator: ObservableObject {
    static let shared = WipaCoordinator()

    @Published var isBusy: Bool = false
    @Published var errorMessage: String?

    let store = WipaStore.shared
    let recorder = AudioRecorderService.shared
    let openThaiStream = OpenThaiStreamingService.shared
    let systemCapture = SystemMeetingCaptureService.shared
    let ai = AIService.shared
    let hotkeys = HotkeyAndPasteService.shared
    let executor = AgentExecutorService.shared

    private var hudDismissTask: Task<Void, Never>?
    private var activeStreamingPurpose: AudioRecorderService.RecordingPurpose?
    private var activeMeetingSource: MeetingAudioSource = .micAndSystem

    private init() {}

    func setup() {
        WipaLogger.shared.info("App", "WipaCoordinator setup started (provider=\(store.settings.provider.rawValue), asr=\(store.settings.asrEngine.rawValue))")
        hotkeys.onDictationHotkey = { [weak self] in
            Task { @MainActor in
                await self?.toggleDictationRecording()
            }
        }
        hotkeys.onAgentHotkey = { [weak self] in
            Task { @MainActor in
                await self?.toggleAgentVoiceRecording()
            }
        }
        hotkeys.registerHotkeys(
            dictationPreset: store.settings.dictationHotkey,
            agentPreset: store.settings.agentHotkey
        )
    }

    // MARK: - Quick Dictate Flow

    func toggleDictationRecording() async {
        if openThaiStream.isStreaming {
            if activeStreamingPurpose == .dictation {
                await finishDictationRecording()
            } else {
                showHUDTransient(.error("กำลังอัดเสียงโหมดอื่นอยู่"))
            }
            return
        }

        if recorder.isRecording {
            if recorder.activeMode == .dictation {
                await finishDictationRecording()
            } else {
                showHUDTransient(.error("กำลังอัดเสียงโหมดอื่นอยู่"))
            }
            return
        }

        // Prevent race condition when user re-triggers while previous dictation is still processing
        if isBusy {
            let msg = "กำลังประมวลผลเสียงรอบก่อนหน้าอยู่ กรุณารอสักครู่"
            WipaLogger.shared.warning("Dictation", "Ignored toggle while busy")
            showHUDTransient(.error(msg))
            return
        }

        // Fail loud if selected AI provider is missing required credentials/CLI
        if let issue = ai.configurationIssue(settings: store.settings) {
            errorMessage = issue
            showHUDTransient(.error("ยังไม่ได้ตั้งค่า AI — ตรวจสอบหน้าตั้งค่า"))
            return
        }

        // Check OpenThai 2.0 ASR Streaming (real-time live stream, no 60s limit)
        if store.settings.asrEngine == .openThaiStreaming {
            let ready = await openThaiStream.pingASRServer(baseURL: store.settings.openThaiASRBaseURL)
            guard ready else {
                let msg = "ไม่สามารถเชื่อมต่อ OpenThai 2.0 ASR Streaming ที่ \(store.settings.openThaiASRBaseURL) ได้ กรุณากด \"เปิด Local ASR\" ในหน้าตั้งค่าหรือตรวจสอบเซิร์ฟเวอร์"
                WipaLogger.shared.error("Dictation", msg)
                errorMessage = msg
                showHUDTransient(.error("OpenThai ASR Server ไม่ตอบสนอง"))
                return
            }
            do {
                activeStreamingPurpose = .dictation
                try await openThaiStream.startLiveStreaming(baseURL: store.settings.openThaiASRBaseURL)
                setHUD(.recordingDictation)
                return
            } catch {
                activeStreamingPurpose = nil
                WipaLogger.shared.error("Dictation", "OpenThai live stream failed: \(error.localizedDescription)")
                errorMessage = "เริ่มสตรีม OpenThai ASR ไม่สำเร็จ: \(error.localizedDescription)"
                showHUDTransient(.error("เริ่มสตรีม OpenThai ASR ไม่สำเร็จ"))
                return
            }
        } else if store.settings.asrEngine == .auto {
            // In auto mode, prefer OpenThai 2.0 ASR Streaming whenever the local/remote server is ready!
            if await openThaiStream.pingASRServer(baseURL: store.settings.openThaiASRBaseURL) {
                do {
                    activeStreamingPurpose = .dictation
                    try await openThaiStream.startLiveStreaming(baseURL: store.settings.openThaiASRBaseURL)
                    WipaLogger.shared.info("Dictation", "Auto mode connected to live OpenThai 2.0 ASR Streaming")
                    setHUD(.recordingDictation)
                    return
                } catch {
                    activeStreamingPurpose = nil
                    WipaLogger.shared.warning("Dictation", "Auto OpenThai stream error: \(error.localizedDescription) — falling back to file capture")
                }
            }
        }

        let fileName = "dictation-\(UUID().uuidString).m4a"
        let url = store.audioURL(for: fileName)
        do {
            try await recorder.startRecording(to: url, purpose: .dictation)
            WipaLogger.shared.info("Dictation", "Started file recording -> \(fileName)")
            setHUD(.recordingDictation)
        } catch {
            WipaLogger.shared.error("Dictation", "Mic recording failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            showHUDTransient(.error(error.localizedDescription))
        }
    }

    func finishDictationRecording() async {
        if openThaiStream.isStreaming && activeStreamingPurpose == .dictation {
            activeStreamingPurpose = nil
            let streamed = await openThaiStream.stopLiveStreaming()
            guard !streamed.text.isEmpty else {
                let msg = "ไม่พบคำพูดจาก OpenThai 2.0 ASR Streaming (ระยะเวลา \(String(format: "%.1f", streamed.duration)) วินาที) กรุณาเช็กไมโครโฟน"
                WipaLogger.shared.warning("Dictation", msg)
                errorMessage = msg
                showHUDTransient(.error("ไม่พบคำพูดจากไมโครโฟน"))
                return
            }

            isBusy = true
            setHUD(.processing("กำลังเกลาคำด้วย \(store.settings.provider.shortName)..."))
            do {
                let polishedRaw = try await ai.polishExistingText(
                    rawText: streamed.text,
                    settings: store.settings,
                    dictionaryContext: store.dictionaryPromptContext()
                )
                let finalPolished = store.applyDictionary(to: polishedRaw).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !finalPolished.isEmpty else {
                    throw NSError(domain: "Wipa.Dictation", code: 10, userInfo: [NSLocalizedDescriptionKey: "AI ส่งผลลัพธ์ว่างเปล่ากลับมา"])
                }
                let pasted = hotkeys.copyAndAutoPaste(text: finalPolished, autoPaste: store.settings.autoPasteEnabled)

                let entry = DictationEntry(
                    rawText: streamed.text,
                    polishedText: finalPolished,
                    style: store.settings.dictationStyle,
                    language: store.settings.language,
                    durationSeconds: streamed.duration,
                    pastedAutomatically: pasted,
                    providerUsed: store.settings.provider
                )
                store.dictations.insert(entry, at: 0)
                let statusMsg = pasted ? "พิมพ์ข้อความลงแอปแล้ว" : "คัดลอกข้อความลงคลิปบอร์ดแล้ว"
                WipaLogger.shared.info("Dictation", "Live dictation complete (\(finalPolished.count) chars, pasted=\(pasted))")
                store.lastStatusBanner = statusMsg
                showHUDTransient(.completed(statusMsg))
            } catch {
                WipaLogger.shared.error("Dictation", "Polish failed (preserving raw transcript): \(error.localizedDescription)")
                // Preserve the raw transcript so the user never loses their spoken text!
                let fallbackText = store.applyDictionary(to: streamed.text)
                let savedEntry = DictationEntry(
                    rawText: streamed.text,
                    polishedText: fallbackText,
                    style: store.settings.dictationStyle,
                    language: store.settings.language,
                    durationSeconds: streamed.duration,
                    pastedAutomatically: false,
                    providerUsed: .onDevice
                )
                store.dictations.insert(savedEntry, at: 0)
                errorMessage = "ถอดเสียงสำเร็จ (\(streamed.text.count) ตัวอักษร — เก็บข้อความดิบไว้ในประวัติให้แล้ว) แต่เกลาคำด้วย \(store.settings.provider.shortName) ไม่สำเร็จ:\n\n\(error.localizedDescription)"
                showHUDTransient(.error("เกลาคำไม่สำเร็จ — เก็บข้อความดิบไว้แล้ว"))
            }
            isBusy = false
            return
        }

        guard let capture = recorder.stopRecording() else { return }
        WipaLogger.shared.info("Dictation", "Stopped file recording (duration=\(String(format: "%.1f", capture.duration))s)")

        isBusy = true
        setHUD(.processing("กำลังถอดเสียงและเกลาคำ..."))

        do {
            let result = try await ai.transcribeAndPolishDictation(
                audioURL: capture.url,
                settings: store.settings,
                dictionaryContext: store.dictionaryPromptContext()
            )
            let finalPolished = store.applyDictionary(to: result.polishedText).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !finalPolished.isEmpty else {
                let preserved = preserveFailedAudio(capture.url)
                let msg = "ถอดเสียงได้ค่าว่าง (อัดไป \(String(format: "%.1f", capture.duration)) วินาที) — เก็บไฟล์เสียงสำรองไว้ให้แล้วที่ \(preserved.lastPathComponent) กรุณาตรวจไมโครโฟนหรือเปิดใช้ OpenThai 2.0 ASR Streaming"
                WipaLogger.shared.error("Dictation", msg)
                errorMessage = msg
                showHUDTransient(.error("ถอดเสียงได้ค่าว่าง (เก็บไฟล์สำรองไว้แล้ว)"))
                isBusy = false
                return
            }

            try? FileManager.default.removeItem(at: capture.url)
            let pasted = hotkeys.copyAndAutoPaste(text: finalPolished, autoPaste: store.settings.autoPasteEnabled)

            let entry = DictationEntry(
                rawText: result.rawText,
                polishedText: finalPolished,
                style: store.settings.dictationStyle,
                language: store.settings.language,
                durationSeconds: capture.duration,
                pastedAutomatically: pasted,
                providerUsed: result.providerUsed
            )
            store.dictations.insert(entry, at: 0)

            let statusMsg = pasted ? "พิมพ์ข้อความลงแอปแล้ว" : "คัดลอกข้อความลงคลิปบอร์ดแล้ว"
            WipaLogger.shared.info("Dictation", "File dictation complete (\(finalPolished.count) chars, provider=\(result.providerUsed.shortName), pasted=\(pasted))")
            store.lastStatusBanner = statusMsg
            showHUDTransient(.completed(statusMsg))
        } catch {
            let preserved = preserveFailedAudio(capture.url)
            WipaLogger.shared.error("Dictation", "Dictation error (saved backup \(preserved.lastPathComponent)): \(error.localizedDescription)")
            errorMessage = "\(error.localizedDescription)\n\n(สำรองไฟล์เสียงไว้แล้วที่: \(preserved.path))"
            showHUDTransient(.error("ประมวลผลไม่สำเร็จ — ดูรายละเอียด"))
        }
        isBusy = false
    }

    private func preserveFailedAudio(_ url: URL) -> URL {
        let failedDir = store.baseDirectory.appendingPathComponent("FailedAudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: failedDir, withIntermediateDirectories: true)
        let dest = failedDir.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.moveItem(at: url, to: dest)
        }
        return dest
    }

    private func shouldUseLiveOpenThaiStream() -> Bool {
        store.settings.asrEngine == .openThaiStreaming || store.settings.asrEngine == .auto
    }

    // MARK: - Voice Notes & Meeting Recording Flow

    func startMeetingRecording(source: MeetingAudioSource = .micAndSystem) async {
        guard !recorder.isRecording else { return }
        let sessionID = UUID().uuidString
        let micURL = store.audioURL(for: "meeting-\(sessionID)-mic.m4a")
        let sysURL = store.audioURL(for: "meeting-\(sessionID)-sys.m4a")

        activeMeetingSource = source
        systemCapture.clearCapturedSlides()

        do {
            try await recorder.startRecording(to: micURL, purpose: .meeting)
            if source == .micAndSystem {
                do {
                    try await systemCapture.startSystemAudioCapture(to: sysURL)
                } catch {
                    recorder.cancelRecording()
                    errorMessage = error.localizedDescription
                    return
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleMeetingPause() {
        if recorder.isPaused {
            recorder.resumeRecording()
            systemCapture.setPaused(false)
        } else {
            recorder.pauseRecording()
            systemCapture.setPaused(true)
        }
    }

    func captureMeetingSlide() async {
        guard recorder.isRecording && recorder.activeMode == .meeting else { return }
        let ts = recorder.elapsedTime
        do {
            _ = try await systemCapture.captureSlideSnapshot(timestamp: ts, store: store)
            recorder.addHighlight()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func finishMeetingRecording(title: String, template: SummaryTemplate) async {
        guard let capture = recorder.stopRecording() else { return }
        let systemAudioURL = await systemCapture.stopSystemAudioCapture()
        let slides = systemCapture.capturedSlides
        systemCapture.clearCapturedSlides()

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "บันทึกการประชุม \(formattedDateNow())"
            : title

        var playbackFileName = capture.url.lastPathComponent
        var savedSystemFileName: String? = systemAudioURL?.lastPathComponent

        if let sysURL = systemAudioURL {
            let mixFileName = "meeting-\(UUID().uuidString)-mix.m4a"
            let mixURL = store.audioURL(for: mixFileName)
            if let merged = await systemCapture.mergeAudioTracks(micURL: capture.url, systemURL: sysURL, outputURL: mixURL) {
                playbackFileName = merged.lastPathComponent
            }
            // Keep system track separately for dual-channel attribution; keep mic track as fallback if merge failed
            if playbackFileName != capture.url.lastPathComponent {
                // Both mix (playback) + systemAudioFileName exist; mic track stays alongside if needed
            }
        } else {
            savedSystemFileName = nil
        }

        let meeting = MeetingRecording(
            title: cleanTitle,
            durationSeconds: capture.duration,
            audioFileName: playbackFileName,
            systemAudioFileName: savedSystemFileName,
            audioSource: systemAudioURL != nil ? .micAndSystem : .micOnly,
            highlightTimestamps: capture.highlights,
            slides: slides,
            isProcessing: true
        )
        store.meetings.insert(meeting, at: 0)
        store.selectedMeetingID = meeting.id

        await processMeeting(meetingID: meeting.id, template: template, micOnlyURL: systemAudioURL != nil ? capture.url : nil)
    }

    func importMeetingAudio(from sourceURL: URL, template: SummaryTemplate) async {
        let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
        let fileName = "imported-\(UUID().uuidString).\(ext)"
        let destURL = store.audioURL(for: fileName)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
            let baseTitle = sourceURL.deletingPathExtension().lastPathComponent
            let meeting = MeetingRecording(
                title: baseTitle,
                durationSeconds: 0,
                audioFileName: fileName,
                audioSource: .micOnly,
                isProcessing: true
            )
            store.meetings.insert(meeting, at: 0)
            store.selectedMeetingID = meeting.id
            await processMeeting(meetingID: meeting.id, template: template)
        } catch {
            errorMessage = "นำเข้าไฟล์เสียงไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    func processMeeting(meetingID: UUID, template: SummaryTemplate, micOnlyURL: URL? = nil) async {
        guard let index = store.meetings.firstIndex(where: { $0.id == meetingID }) else { return }
        store.meetings[index].isProcessing = true
        let meeting = store.meetings[index]
        let audioURL = store.audioURL(for: meeting.audioFileName)
        let systemAudioURL = meeting.systemAudioFileName.map { store.audioURL(for: $0) }

        do {
            let analysis = try await ai.analyzeMeetingAudio(
                audioURL: audioURL,
                micTrackURL: micOnlyURL,
                systemAudioURL: systemAudioURL,
                slides: meeting.slides,
                title: meeting.title,
                template: template,
                highlightTimestamps: meeting.highlightTimestamps,
                settings: store.settings,
                dictionaryContext: store.dictionaryPromptContext()
            )

            if let updatedIdx = store.meetings.firstIndex(where: { $0.id == meetingID }) {
                store.meetings[updatedIdx].transcript = analysis.segments
                store.meetings[updatedIdx].fullTranscriptText = store.applyDictionary(to: analysis.fullText)
                store.meetings[updatedIdx].summary = analysis.summary
                store.meetings[updatedIdx].isProcessing = false
            }
        } catch {
            if let updatedIdx = store.meetings.firstIndex(where: { $0.id == meetingID }) {
                store.meetings[updatedIdx].isProcessing = false
            }
            errorMessage = error.localizedDescription
        }
    }

    func askWipa(question: String, meetingID: UUID) async {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = store.meetings.firstIndex(where: { $0.id == meetingID }) else { return }

        store.meetings[index].askHistory.append(ChatMessage(role: "user", content: trimmed))
        let snapshot = store.meetings[index]

        do {
            let answer = try await ai.askAboutMeeting(question: trimmed, meeting: snapshot, settings: store.settings)
            if let idx = store.meetings.firstIndex(where: { $0.id == meetingID }) {
                store.meetings[idx].askHistory.append(ChatMessage(role: "assistant", content: answer))
            }
        } catch {
            if let idx = store.meetings.firstIndex(where: { $0.id == meetingID }) {
                store.meetings[idx].askHistory.append(ChatMessage(role: "assistant", content: "เกิดข้อผิดพลาด: \(error.localizedDescription)"))
            }
        }
    }

    // MARK: - AI Agent Flow (Voice & Text)

    func toggleAgentVoiceRecording() async {
        if openThaiStream.isStreaming {
            if activeStreamingPurpose == .agentCommand {
                await finishAgentVoiceRecording()
            } else {
                showHUDTransient(.error("กำลังอัดเสียงโหมดอื่นอยู่"))
            }
            return
        }

        if recorder.isRecording {
            if recorder.activeMode == .agentCommand {
                await finishAgentVoiceRecording()
            } else {
                showHUDTransient(.error("กำลังอัดเสียงโหมดอื่นอยู่"))
            }
            return
        }

        if shouldUseLiveOpenThaiStream(), await openThaiStream.pingASRServer(baseURL: store.settings.openThaiASRBaseURL) {
            do {
                activeStreamingPurpose = .agentCommand
                try await openThaiStream.startLiveStreaming(baseURL: store.settings.openThaiASRBaseURL)
                setHUD(.recordingAgent)
                return
            } catch {
                activeStreamingPurpose = nil
            }
        }

        let fileName = "agent-\(UUID().uuidString).m4a"
        let url = store.audioURL(for: fileName)
        do {
            try await recorder.startRecording(to: url, purpose: .agentCommand)
            setHUD(.recordingAgent)
        } catch {
            errorMessage = error.localizedDescription
            showHUDTransient(.error(error.localizedDescription))
        }
    }

    func finishAgentVoiceRecording() async {
        if openThaiStream.isStreaming && activeStreamingPurpose == .agentCommand {
            activeStreamingPurpose = nil
            let streamed = await openThaiStream.stopLiveStreaming()
            guard !streamed.text.isEmpty else {
                showHUDTransient(.error("ไม่ได้รับคำสั่งเสียง"))
                return
            }
            isBusy = true
            setHUD(.processing("กำลังวิเคราะห์คำสั่ง AI Agent..."))
            await runAgentCommand(streamed.text)
            showHUDTransient(.completed("AI Agent ประมวลผลคำสั่งแล้ว"))
            isBusy = false
            return
        }

        guard let capture = recorder.stopRecording() else { return }
        defer { try? FileManager.default.removeItem(at: capture.url) }

        isBusy = true
        setHUD(.processing("กำลังวิเคราะห์คำสั่ง AI Agent..."))
        do {
            let command = try await ai.transcribeAudioOnly(audioURL: capture.url, settings: store.settings)
            await runAgentCommand(command)
            showHUDTransient(.completed("AI Agent ประมวลผลคำสั่งแล้ว"))
        } catch {
            errorMessage = error.localizedDescription
            showHUDTransient(.error(error.localizedDescription))
        }
        isBusy = false
    }

    func runAgentCommand(_ command: String) async {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isBusy = true

        let meetingsContext = store.meetings.prefix(3).map { m in
            "- \(m.title): \(m.summary?.overview ?? String(m.fullTranscriptText.prefix(200)))"
        }.joined(separator: "\n")

        let tasksContext = store.tasks.prefix(8).map { t in
            "- [\(t.isCompleted ? "x" : " ")] \(t.title) (\(t.priority.displayName))"
        }.joined(separator: "\n")

        do {
            let plan = try await ai.planAgentActions(
                command: trimmed,
                meetingsContext: meetingsContext.isEmpty ? "No meetings yet." : meetingsContext,
                tasksContext: tasksContext.isEmpty ? "No tasks yet." : tasksContext,
                settings: store.settings
            )

            var executedActions: [AgentActionPlan] = []
            for var action in plan.actions {
                if !action.requiresConfirmation {
                    let result = await executor.execute(action: action, store: store)
                    action.executed = true
                    action.executionResult = result
                }
                executedActions.append(action)
            }

            let log = AgentRunLog(
                userCommand: trimmed,
                assistantReply: plan.reply,
                actions: executedActions
            )
            store.agentLogs.insert(log, at: 0)
        } catch {
            errorMessage = error.localizedDescription
        }
        isBusy = false
    }

    func approveAndExecuteAction(logID: UUID, actionID: UUID) async {
        guard let logIdx = store.agentLogs.firstIndex(where: { $0.id == logID }),
              let actIdx = store.agentLogs[logIdx].actions.firstIndex(where: { $0.id == actionID }) else { return }

        let action = store.agentLogs[logIdx].actions[actIdx]
        let result = await executor.execute(action: action, store: store)
        store.agentLogs[logIdx].actions[actIdx].executed = true
        store.agentLogs[logIdx].actions[actIdx].executionResult = result
    }

    // MARK: - HUD Helpers

    private func setHUD(_ mode: HUDMode) {
        hudDismissTask?.cancel()
        store.hudMode = mode
    }

    private func showHUDTransient(_ mode: HUDMode) {
        hudDismissTask?.cancel()
        store.hudMode = mode
        hudDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled {
                store.hudMode = .idle
            }
        }
    }

    private func formattedDateNow() -> String {
        let df = DateFormatter()
        df.dateFormat = "dd/MM HH:mm"
        return df.string(from: Date())
    }
}

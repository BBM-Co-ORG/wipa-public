import Foundation

struct DictationResult {
    let rawText: String
    let polishedText: String
    let providerUsed: AIProvider
}

struct MeetingAnalysisResult {
    let segments: [TranscriptSegment]
    let fullText: String
    let summary: MeetingSummary
}

struct AgentPlanningResult {
    let reply: String
    let actions: [AgentActionPlan]
}

@MainActor
final class AIService {
    static let shared = AIService()
    private init() {}

    // MARK: - Configuration Validation (Fail Loud & Clear — No Silent Fallbacks)

    func configurationIssue(settings: AppSettings) -> String? {
        switch settings.provider {
        case .openAI:
            if settings.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "คุณเลือกโหมด OpenAI API แต่ยังไม่ได้ใส่ OpenAI API Key กรุณาใส่คีย์หรือสลับโหมด AI (เช่น Claude CLI, Codex CLI หรือ On-Device) ในหน้าตั้งค่า"
            }
        case .gemini:
            if settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "คุณเลือกโหมด Google Gemini API แต่ยังไม่ได้ใส่ Gemini API Key กรุณาใส่คีย์หรือสลับโหมด AI ในหน้าตั้งค่า"
            }
        case .openThai:
            if settings.openThaiLLMBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "คุณเลือกโหมด OpenThai 2.0 แต่ยังไม่ได้ระบุ URL ของ Ollama / vLLM Server ในหน้าตั้งค่า"
            }
        case .claudeCLI:
            if LocalCLIService.shared.resolveExecutable(name: "claude", customPath: settings.claudeCLIPath) == nil {
                return "คุณเลือก Claude Code CLI แต่ไม่พบคำสั่ง claude บนเครื่อง กรุณาระบุพาธหรือสลับโหมด AI ในหน้าตั้งค่า"
            }
        case .codexCLI:
            if LocalCLIService.shared.resolveExecutable(name: "codex", customPath: settings.codexCLIPath) == nil {
                return "คุณเลือก Codex CLI แต่ไม่พบคำสั่ง codex บนเครื่อง กรุณาระบุพาธหรือสลับโหมด AI ในหน้าตั้งค่า"
            }
        case .onDevice:
            break
        }
        return nil
    }

    func ensureConfigurationValid(settings: AppSettings) throws {
        if let issue = configurationIssue(settings: settings) {
            WipaLogger.shared.error("Config", issue)
            throw NSError(domain: "Wipa.Config", code: 100, userInfo: [NSLocalizedDescriptionKey: issue])
        }
    }

    // MARK: - 1. Quick Dictate & Text Polishing

    func transcribeAndPolishDictation(
        audioURL: URL,
        settings: AppSettings,
        dictionaryContext: String,
        styleOverride: DictationStyle? = nil,
        extraContext: String = ""
    ) async throws -> DictationResult {
        try ensureConfigurationValid(settings: settings)
        let resolvedStyle = styleOverride ?? settings.dictationStyle
        WipaLogger.shared.info("AI", "transcribeAndPolishDictation provider=\(settings.provider.shortName), asr=\(settings.asrEngine.rawValue), style=\(resolvedStyle.rawValue)")

        if shouldUseOpenThaiASR(settings: settings) {
            let raw = try await OpenThaiStreamingService.shared.transcribeFile(
                audioURL: audioURL,
                baseURL: settings.openThaiASRBaseURL
            )
            let polished = try await polishExistingText(
                rawText: raw,
                settings: settings,
                dictionaryContext: dictionaryContext,
                styleOverride: resolvedStyle,
                extraContext: extraContext
            )
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: settings.provider)
        }

        switch settings.provider {
        case .gemini:
            return try await geminiDictation(
                audioURL: audioURL,
                settings: settings,
                dictionaryContext: dictionaryContext,
                styleOverride: resolvedStyle,
                extraContext: extraContext
            )
        case .openAI:
            let raw = try await callOpenAIWhisper(audioURL: audioURL, language: settings.language, settings: settings)
            let polished = try await polishExistingText(
                rawText: raw,
                settings: settings,
                dictionaryContext: dictionaryContext,
                styleOverride: resolvedStyle,
                extraContext: extraContext
            )
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .openAI)
        case .openThai:
            let raw = try await transcribeWithOpenThaiOrApple(audioURL: audioURL, settings: settings)
            let polished = try await polishExistingText(rawText: raw, settings: settings, dictionaryContext: dictionaryContext, styleOverride: resolvedStyle, extraContext: extraContext)
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .openThai)
        case .claudeCLI:
            let raw = try await transcribeWithOpenThaiOrApple(audioURL: audioURL, settings: settings)
            let polished = try await polishExistingText(rawText: raw, settings: settings, dictionaryContext: dictionaryContext, styleOverride: resolvedStyle, extraContext: extraContext)
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .claudeCLI)
        case .codexCLI:
            let raw = try await transcribeWithOpenThaiOrApple(audioURL: audioURL, settings: settings)
            let polished = try await polishExistingText(rawText: raw, settings: settings, dictionaryContext: dictionaryContext, styleOverride: resolvedStyle, extraContext: extraContext)
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .codexCLI)
        case .onDevice:
            let raw = try await SpeechService.shared.transcribeAudioFile(url: audioURL, language: settings.language)
            let polished = cleanDictationLocally(raw, style: resolvedStyle)
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .onDevice)
        }
    }

    func buildDictationSystemPrompt(
        style: DictationStyle,
        dictionaryContext: String,
        extraContext: String = ""
    ) -> String {
        var parts: [String] = [
            "You are Wipa's intelligent Thai/English voice dictation editor.",
            style.promptInstruction
        ]
        if !extraContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(extraContext)
        }
        if !dictionaryContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(dictionaryContext)
        }
        return parts.joined(separator: "\n\n")
    }

    func canFastLocalPolish(rawText: String, style: DictationStyle) -> Bool {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        // Keep deep LLM rewriting for formal, bullet, or technical styles, and for longer AI prompts
        let maxFastLen: Int
        switch style {
        case .natural, .casual, .autoContext:
            maxFastLen = 48
        case .aiPrompt:
            maxFastLen = 36 // Instant ping-pong replies ("ทำเลย", "เอาข้อ 2"); longer specs get structured
        case .formal, .bulletPoints, .technical:
            return false
        }
        guard trimmed.count <= maxFastLen else { return false }

        let lower = trimmed.lowercased()
        let backtrackCues = [
            "เอ้ย", "เดี๋ยว", "ไม่ใช่", "ไม่เอา", "เปลี่ยนเป็น", "แก้เป็น", "ลบอัน",
            "actually", "wait no", "scratch that", "make that", "sorry i meant",
            "ข้อแรก", "ข้อสอง", "หนึ่ง", "สอง", "สาม"
        ]
        if backtrackCues.contains(where: { lower.contains($0) }) {
            return false
        }
        return true
    }

    func polishExistingText(
        rawText: String,
        settings: AppSettings,
        dictionaryContext: String,
        styleOverride: DictationStyle? = nil,
        extraContext: String = ""
    ) async throws -> String {
        try ensureConfigurationValid(settings: settings)
        let style = styleOverride ?? settings.dictationStyle

        // Fast Polish Mode: instant sub-100ms local cleanup for short clean utterances
        if settings.dictationPolishSpeed == .fast && canFastLocalPolish(rawText: rawText, style: style) {
            WipaLogger.shared.info("AI", "Fast Polish local bypass (\(rawText.count) chars, style=\(style.rawValue))")
            return cleanDictationLocally(rawText, style: style)
        }

        let system = buildDictationSystemPrompt(style: style, dictionaryContext: dictionaryContext, extraContext: extraContext)
        switch settings.provider {
        case .gemini:
            let prompt = """
            \(system)

            Spoken transcript:
            \(rawText)
            """
            return try await callGeminiText(prompt: prompt, settings: settings).trimmingCharacters(in: .whitespacesAndNewlines)
        case .openAI:
            return try await callOpenAIChat(system: system, user: rawText, settings: settings).trimmingCharacters(in: .whitespacesAndNewlines)
        case .openThai:
            do {
                return try await callOpenThaiLLMChat(system: system, user: rawText, settings: settings).trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                return cleanDictationLocally(rawText, style: style)
            }
        case .claudeCLI:
            var effectiveSettings = settings
            if settings.dictationPolishSpeed == .fast && settings.claudeCLIModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                effectiveSettings.claudeCLIModel = "haiku"
            }
            return try await LocalCLIService.shared.runClaude(system: system, user: rawText, settings: effectiveSettings)
        case .codexCLI:
            return try await LocalCLIService.shared.runCodex(system: system, user: rawText, settings: settings)
        case .onDevice:
            return cleanDictationLocally(rawText, style: style)
        }
    }

    func transformSelectedText(
        selectedText: String,
        instruction: String,
        settings: AppSettings,
        dictionaryContext: String,
        extraContext: String = ""
    ) async throws -> String {
        try ensureConfigurationValid(settings: settings)
        let system = """
        You are Wipa's in-place voice text editor (Command Mode).
        Apply the user's spoken instruction directly to the selected text (such as translate, make more polite/concise/casual/formal, fix grammar, summarize into bullets, rewrite, or expand).
        - Output ONLY the final replacement text ready to paste over the selection.
        - Do NOT include explanations, preambles, quotes, or markdown fences unless the instruction explicitly asks for code.
        \(extraContext.isEmpty ? "" : "\n\(extraContext)")
        \(dictionaryContext.isEmpty ? "" : "\n\(dictionaryContext)")
        """
        let userPayload = """
        Spoken instruction:
        \(instruction)

        Selected text to edit:
        \"\"\"
        \(selectedText)
        \"\"\"
        """

        switch settings.provider {
        case .gemini:
            return try await callGeminiText(prompt: system + "\n\n" + userPayload, settings: settings)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .openAI:
            return try await callOpenAIChat(system: system, user: userPayload, settings: settings)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .openThai:
            return try await callOpenThaiLLMChat(system: system, user: userPayload, settings: settings)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .claudeCLI:
            return try await LocalCLIService.shared.runClaude(system: system, user: userPayload, settings: settings)
        case .codexCLI:
            return try await LocalCLIService.shared.runCodex(system: system, user: userPayload, settings: settings)
        case .onDevice:
            throw NSError(
                domain: "Wipa.VoiceCommand",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "โหมดสั่งแก้ข้อความ (Voice Edit) ต้องใช้ AI Provider (เช่น Claude CLI, Gemini, OpenAI หรือ OpenThai LLM)"]
            )
        }
    }

    // MARK: - 2. Voice Notes & Meeting Intelligence

    func analyzeMeetingAudio(
        audioURL: URL,
        micTrackURL: URL? = nil,
        systemAudioURL: URL? = nil,
        slides: [MeetingSlideSnapshot] = [],
        title: String,
        template: SummaryTemplate,
        highlightTimestamps: [TimeInterval],
        settings: AppSettings,
        dictionaryContext: String
    ) async throws -> MeetingAnalysisResult {
        let highlightNote = highlightTimestamps.isEmpty
            ? "None"
            : highlightTimestamps.map { formatTimestamp($0) }.joined(separator: ", ")
        let slideNote: String
        if slides.isEmpty {
            slideNote = "None"
        } else {
            slideNote = slides.map { slide in
                let header = "[\(formatTimestamp(slide.timestamp))] \(slide.caption)"
                let cleanOCR = slide.ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
                if cleanOCR.isEmpty {
                    return header
                }
                return "\(header)\nSlide OCR Content:\n\(String(cleanOCR.prefix(1200)))"
            }.joined(separator: "\n---\n")
        }

        let schemaInstruction = """
        Analyze this audio recording titled "\(title)" using the template "\(template.displayName)".
        User-bookmarked highlight timestamps: \(highlightNote).
        Captured slide snapshots & extracted OCR text (incorporate exact figures, titles, and decisions shown on slides into the summary when relevant):
        \(slideNote)
        \(dictionaryContext)
        Preserve the primary language spoken (Thai, English, or mixed Thai-English).
        Return ONLY valid JSON (no markdown fences) matching this exact structure:
        {
          "segments": [
            { "speaker": "Speaker 1", "timestamp": "00:00", "text": "...", "isHighlighted": false }
          ],
          "overview": "Concise executive summary paragraph",
          "keyPoints": ["Point 1", "Point 2"],
          "decisions": ["Decision 1"],
          "actionItems": [
            { "title": "Action description", "owner": "Person or blank", "dueDate": "Date or blank" }
          ],
          "mindMap": {
            "title": "Main Topic",
            "children": [
              { "title": "Branch 1", "children": [{ "title": "Leaf 1", "children": [] }] }
            ]
          }
        }
        """

        switch settings.provider {
        case .gemini:
            if shouldUseOpenThaiASR(settings: settings) || settings.enableSpeakerDiarization {
                let prepared = try await transcribeMeetingWithOptionalDiarization(
                    audioURL: audioURL,
                    micTrackURL: micTrackURL,
                    systemAudioURL: systemAudioURL,
                    settings: settings
                )
                let jsonText = try await callGeminiText(prompt: schemaInstruction + "\n\nTranscript:\n" + prepared.text, settings: settings)
                return parseMeetingJSON(jsonText, fallbackTranscript: prepared.text, fallbackSegments: prepared.segments, template: template, title: title)
            }
            let jsonText = try await callGeminiAudio(audioURL: audioURL, prompt: schemaInstruction, settings: settings)
            return parseMeetingJSON(jsonText, fallbackTranscript: "", template: template, title: title)

        case .openAI:
            let prepared: (text: String, segments: [TranscriptSegment])
            if shouldUseOpenThaiASR(settings: settings) || settings.enableSpeakerDiarization {
                prepared = try await transcribeMeetingWithOptionalDiarization(audioURL: audioURL, micTrackURL: micTrackURL, systemAudioURL: systemAudioURL, settings: settings)
            } else {
                let t = try await callOpenAIWhisper(audioURL: audioURL, language: settings.language, settings: settings)
                prepared = (t, [])
            }
            let jsonText = try await callOpenAIChat(
                system: "You are Wipa's meeting intelligence assistant. Always output strict valid JSON without markdown code fences. Preserve the acoustic speaker labels and timestamps when provided in the transcript (you may append identified names like 'Speaker 1 (ชื่อ)').",
                user: schemaInstruction + "\n\nTranscript:\n" + prepared.text,
                settings: settings
            )
            return parseMeetingJSON(jsonText, fallbackTranscript: prepared.text, fallbackSegments: prepared.segments, template: template, title: title)

        case .openThai:
            let prepared = try await transcribeMeetingWithOptionalDiarization(audioURL: audioURL, micTrackURL: micTrackURL, systemAudioURL: systemAudioURL, settings: settings)
            do {
                let jsonText = try await callOpenThaiLLMChat(
                    system: "You are Wipa's Thai meeting intelligence assistant. Always output strict valid JSON without markdown code fences. Preserve the acoustic speaker labels and timestamps when provided.",
                    user: schemaInstruction + "\n\nTranscript:\n" + prepared.text,
                    settings: settings
                )
                return parseMeetingJSON(jsonText, fallbackTranscript: prepared.text, fallbackSegments: prepared.segments, template: template, title: title)
            } catch {
                return buildLocalMeetingAnalysis(transcript: prepared.text, existingSegments: prepared.segments, title: title, template: template, highlights: highlightTimestamps)
            }

        case .claudeCLI:
            let prepared = try await transcribeMeetingWithOptionalDiarization(audioURL: audioURL, micTrackURL: micTrackURL, systemAudioURL: systemAudioURL, settings: settings)
            let jsonText = try await LocalCLIService.shared.runClaude(
                system: "You are Wipa's meeting intelligence assistant. Always output strict valid JSON without markdown code fences. Preserve the acoustic speaker labels and timestamps when provided in the transcript (you may append identified names in parentheses if clear from context).",
                user: schemaInstruction + "\n\nTranscript:\n" + prepared.text,
                settings: settings
            )
            return parseMeetingJSON(jsonText, fallbackTranscript: prepared.text, fallbackSegments: prepared.segments, template: template, title: title)

        case .codexCLI:
            let prepared = try await transcribeMeetingWithOptionalDiarization(audioURL: audioURL, micTrackURL: micTrackURL, systemAudioURL: systemAudioURL, settings: settings)
            let jsonText = try await LocalCLIService.shared.runCodex(
                system: "You are Wipa's meeting intelligence assistant. Always output strict valid JSON without markdown code fences. Preserve the acoustic speaker labels and timestamps when provided in the transcript.",
                user: schemaInstruction + "\n\nTranscript:\n" + prepared.text,
                settings: settings
            )
            return parseMeetingJSON(jsonText, fallbackTranscript: prepared.text, fallbackSegments: prepared.segments, template: template, title: title)

        case .onDevice:
            let prepared = try await transcribeMeetingWithOptionalDiarization(audioURL: audioURL, micTrackURL: micTrackURL, systemAudioURL: systemAudioURL, settings: settings)
            return buildLocalMeetingAnalysis(transcript: prepared.text, existingSegments: prepared.segments, title: title, template: template, highlights: highlightTimestamps)
        }
    }

    private func transcribeMeetingWithOptionalDiarization(
        audioURL: URL,
        micTrackURL: URL?,
        systemAudioURL: URL?,
        settings: AppSettings
    ) async throws -> (text: String, segments: [TranscriptSegment]) {
        let openThai = OpenThaiStreamingService.shared
        let serverOK = (settings.enableSpeakerDiarization && settings.asrEngine != .appleSpeech)
            ? await openThai.pingASRServer(baseURL: settings.openThaiASRBaseURL)
            : false
        let canUseDiarization = serverOK && openThai.diarizationReady

        if canUseDiarization {
            // Case A: Dual-track (Mic = คุณ + System = Voiceprint-diarized ผู้ร่วมประชุม 1, 2, 3...)
            if let sysURL = systemAudioURL, FileManager.default.fileExists(atPath: sysURL.path) {
                var allSegments: [TranscriptSegment] = []

                let micSource = (micTrackURL != nil && FileManager.default.fileExists(atPath: micTrackURL!.path)) ? micTrackURL! : audioURL
                if let micRes = try? await openThai.transcribeFileDiarized(
                    audioURL: micSource,
                    baseURL: settings.openThaiASRBaseURL,
                    numSpeakers: 1,
                    speakerPrefix: "คุณ"
                ) {
                    allSegments.append(contentsOf: micRes.segments.map {
                        TranscriptSegment(speaker: "คุณ (ไมค์)", timestamp: $0.timestamp, text: $0.text, isHighlighted: $0.isHighlighted)
                    })
                }

                if let sysRes = try? await openThai.transcribeFileDiarized(
                    audioURL: sysURL,
                    baseURL: settings.openThaiASRBaseURL,
                    numSpeakers: settings.diarizationExpectedSpeakers,
                    speakerPrefix: "ผู้ร่วมประชุม"
                ) {
                    allSegments.append(contentsOf: sysRes.segments)
                }

                if !allSegments.isEmpty {
                    allSegments.sort { $0.timestamp < $1.timestamp }
                    let fullText = allSegments.map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
                    return (fullText, allSegments)
                }
            }

            // Case B: Single-track (Mic-Only or System-Only) -> True Voiceprint Speaker Diarization!
            if let diarized = try? await openThai.transcribeFileDiarized(
                audioURL: audioURL,
                baseURL: settings.openThaiASRBaseURL,
                numSpeakers: settings.diarizationExpectedSpeakers,
                speakerPrefix: "Speaker"
            ), !diarized.segments.isEmpty {
                return (diarized.fullText, diarized.segments)
            }
        }

        // Fallback to standard transcription
        let text = try await transcribeDualChannelIfAvailable(
            audioURL: audioURL,
            micTrackURL: micTrackURL,
            systemAudioURL: systemAudioURL,
            settings: settings
        )
        return (text, [])
    }

    private func transcribeDualChannelIfAvailable(
        audioURL: URL,
        micTrackURL: URL?,
        systemAudioURL: URL?,
        settings: AppSettings
    ) async throws -> String {
        // When bot-free dual-track capture recorded both Mic and System Audio, transcribe each channel cleanly
        if let sysURL = systemAudioURL, FileManager.default.fileExists(atPath: sysURL.path) {
            let micSource = (micTrackURL != nil && FileManager.default.fileExists(atPath: micTrackURL!.path)) ? micTrackURL! : audioURL
            let micText = (try? await transcribeWithOpenThaiOrApple(audioURL: micSource, settings: settings))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let sysText = (try? await transcribeWithOpenThaiOrApple(audioURL: sysURL, settings: settings))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            var blocks: [String] = []
            if !micText.isEmpty {
                blocks.append("[คุณ (ไมโครโฟน)]: \(micText)")
            }
            if !sysText.isEmpty {
                blocks.append("[ผู้ร่วมประชุม (เสียงระบบ)]: \(sysText)")
            }
            if !blocks.isEmpty {
                return blocks.joined(separator: "\n\n")
            }
        }
        return try await transcribeWithOpenThaiOrApple(audioURL: audioURL, settings: settings)
    }

    func askAboutMeeting(
        question: String,
        meeting: MeetingRecording,
        settings: AppSettings
    ) async throws -> String {
        let slidesContext = meeting.slides.compactMap { slide -> String? in
            let text = slide.ocrText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return "[\(formatTimestamp(slide.timestamp)) • \(slide.caption)]\n\(text)"
        }.joined(separator: "\n---\n")

        let context = """
        Meeting Title: \(meeting.title)
        Summary: \(meeting.summary?.overview ?? "N/A")
        Key Points: \((meeting.summary?.keyPoints ?? []).joined(separator: "; "))
        Action Items: \((meeting.summary?.actionItems ?? []).map { $0.title }.joined(separator: "; "))
        \(slidesContext.isEmpty ? "" : "Slide OCR Contents:\n\(slidesContext)\n")Transcript:
        \(meeting.fullTranscriptText)
        """

        switch effectiveProvider(settings: settings) {
        case .gemini:
            let prompt = "You are Ask Wipa. Answer the user's question accurately in the same language as the question using ONLY the meeting context below.\n\n\(context)\n\nQuestion: \(question)"
            return try await callGeminiText(prompt: prompt, settings: settings)
        case .openAI:
            return try await callOpenAIChat(
                system: "You are Ask Wipa. Answer accurately in the user's language based on the provided meeting context.",
                user: "\(context)\n\nQuestion: \(question)",
                settings: settings
            )
        case .openThai:
            do {
                return try await callOpenThaiLLMChat(
                    system: "You are Ask Wipa. Answer accurately in Thai/English based on the provided meeting context.",
                    user: "\(context)\n\nQuestion: \(question)",
                    settings: settings
                )
            } catch {
                return answerMeetingLocally(question: question, meeting: meeting)
            }
        case .claudeCLI:
            return try await LocalCLIService.shared.runClaude(
                system: "You are Ask Wipa. Answer accurately in the user's language based ONLY on the provided meeting context.",
                user: "\(context)\n\nQuestion: \(question)",
                settings: settings
            )
        case .codexCLI:
            return try await LocalCLIService.shared.runCodex(
                system: "You are Ask Wipa. Answer accurately in the user's language based ONLY on the provided meeting context.",
                user: "\(context)\n\nQuestion: \(question)",
                settings: settings
            )
        case .onDevice:
            return answerMeetingLocally(question: question, meeting: meeting)
        }
    }

    // MARK: - 3. AI Agent: Intent Planning & Tool Selection

    func planAgentActions(
        command: String,
        meetingsContext: String,
        tasksContext: String,
        settings: AppSettings
    ) async throws -> AgentPlanningResult {
        let prompt = """
        You are Wipa Assistant — a helpful macOS personal work assistant.
        Understand the user's request (Thai or English) and produce a helpful reply plus concrete executable actions from the allowed tools:
        - "create_task": params { "title", "details", "dueDate", "priority" ("low"|"medium"|"high") }
        - "apple_reminder": params { "title", "notes" }
        - "calendar_event": params { "title", "dateOffsetDays" (integer string e.g. "0" today, "1" tomorrow), "hour" (0-23), "minute" (0-59), "durationMinutes" (e.g. "60"), "notes" }
        - "draft_email": params { "to", "subject", "body" }
        - "save_note": params { "filename", "content" }
        - "run_shortcut": params { "shortcutName", "input" }
        - "trigger_webhook": params { "event", "payload" }
        - "answer_only": params {}

        Context of recent meetings:
        \(meetingsContext)

        Context of current Wipa tasks:
        \(tasksContext)

        User command:
        \(command)

        Return ONLY valid JSON (no markdown fences):
        {
          "reply": "Short helpful response in the user's language",
          "actions": [
            {
              "tool": "create_task",
              "title": "Human readable action title",
              "summary": "What this action will do",
              "requiresConfirmation": false,
              "parameters": { "title": "...", "details": "...", "dueDate": "", "priority": "medium" }
            }
          ]
        }
        Set requiresConfirmation to true for external/system side effects like calendar_event, draft_email, run_shortcut, trigger_webhook.
        """

        switch effectiveProvider(settings: settings) {
        case .gemini:
            let jsonText = try await callGeminiText(prompt: prompt, settings: settings)
            return parseAgentJSON(jsonText, fallbackCommand: command)
        case .openAI:
            let jsonText = try await callOpenAIChat(
                system: "You are Wipa AI Agent on macOS. Output strict valid JSON only.",
                user: prompt,
                settings: settings
            )
            return parseAgentJSON(jsonText, fallbackCommand: command)
        case .openThai:
            do {
                let jsonText = try await callOpenThaiLLMChat(
                    system: "You are Wipa AI Agent on macOS. Output strict valid JSON only.",
                    user: prompt,
                    settings: settings
                )
                return parseAgentJSON(jsonText, fallbackCommand: command)
            } catch {
                return planAgentLocally(command: command)
            }
        case .claudeCLI:
            let jsonText = try await LocalCLIService.shared.runClaude(
                system: "You are Wipa Assistant on macOS. Output strict valid JSON only without markdown fences.",
                user: prompt,
                settings: settings
            )
            return parseAgentJSON(jsonText, fallbackCommand: command)
        case .codexCLI:
            let jsonText = try await LocalCLIService.shared.runCodex(
                system: "You are Wipa Assistant on macOS. Output strict valid JSON only without markdown fences.",
                user: prompt,
                settings: settings
            )
            return parseAgentJSON(jsonText, fallbackCommand: command)
        case .onDevice:
            return planAgentLocally(command: command)
        }
    }

    func transcribeAudioOnly(audioURL: URL, settings: AppSettings) async throws -> String {
        if shouldUseOpenThaiASR(settings: settings) {
            return try await OpenThaiStreamingService.shared.transcribeFile(audioURL: audioURL, baseURL: settings.openThaiASRBaseURL)
        }
        switch effectiveProvider(settings: settings) {
        case .gemini:
            let prompt = "Transcribe this audio accurately in its original language (Thai, English, or mixed Thai-English). Return ONLY the transcript text."
            return try await callGeminiAudio(audioURL: audioURL, prompt: prompt, settings: settings).trimmingCharacters(in: .whitespacesAndNewlines)
        case .openAI:
            return try await callOpenAIWhisper(audioURL: audioURL, language: settings.language, settings: settings)
        case .openThai, .claudeCLI, .codexCLI:
            return try await transcribeWithOpenThaiOrApple(audioURL: audioURL, settings: settings)
        case .onDevice:
            return try await SpeechService.shared.transcribeAudioFile(url: audioURL, language: settings.language)
        }
    }

    // MARK: - Provider Helpers

    func shouldUseOpenThaiASR(settings: AppSettings) -> Bool {
        settings.asrEngine == .openThaiStreaming
    }

    func effectiveProvider(settings: AppSettings) -> AIProvider {
        switch settings.provider {
        case .openThai where !settings.openThaiLLMBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            return .openThai
        case .claudeCLI where LocalCLIService.shared.resolveExecutable(name: "claude", customPath: settings.claudeCLIPath) != nil:
            return .claudeCLI
        case .codexCLI where LocalCLIService.shared.resolveExecutable(name: "codex", customPath: settings.codexCLIPath) != nil:
            return .codexCLI
        case .gemini where !settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            return .gemini
        case .openAI where !settings.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            return .openAI
        default:
            return .onDevice
        }
    }

    private func transcribeWithOpenThaiOrApple(audioURL: URL, settings: AppSettings) async throws -> String {
        if settings.asrEngine != .appleSpeech,
           await OpenThaiStreamingService.shared.pingASRServer(baseURL: settings.openThaiASRBaseURL) {
            return try await OpenThaiStreamingService.shared.transcribeFile(audioURL: audioURL, baseURL: settings.openThaiASRBaseURL)
        }
        return try await SpeechService.shared.transcribeAudioFile(url: audioURL, language: settings.language)
    }

    // MARK: - OpenThai 2.0 OpenAI-Compatible LLM API (Ollama / vLLM / Custom Server)

    private func callOpenThaiLLMChat(system: String, user: String, settings: AppSettings) async throws -> String {
        let base = settings.openThaiLLMBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/chat/completions") else {
            throw NSError(domain: "Wipa.OpenThaiLLM", code: 1, userInfo: [NSLocalizedDescriptionKey: "URL ของ OpenThai LLM ไม่ถูกต้อง"])
        }

        let model = settings.openThaiLLMModel.trimmingCharacters(in: .whitespacesAndNewlines)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !settings.openThaiLLMAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(settings.openThaiLLMAPIKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": model.isEmpty ? "openthai2.0" : model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "Wipa.OpenThaiLLM", code: 2, userInfo: [NSLocalizedDescriptionKey: "OpenThai LLM error: \(errBody)"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw NSError(domain: "Wipa.OpenThaiLLM", code: 3, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่านผลลัพธ์จาก OpenThai LLM ได้"])
        }

        return content
    }

    // MARK: - Gemini REST API

    private func geminiDictation(
        audioURL: URL,
        settings: AppSettings,
        dictionaryContext: String,
        styleOverride: DictationStyle? = nil,
        extraContext: String = ""
    ) async throws -> DictationResult {
        let style = styleOverride ?? settings.dictationStyle
        let prompt = """
        Listen to this dictation audio.
        1. Produce an accurate verbatim raw transcript ("rawText").
        2. Produce a polished version ("polishedText") following these instructions:
        \(buildDictationSystemPrompt(style: style, dictionaryContext: dictionaryContext, extraContext: extraContext))
        Return ONLY valid JSON (no markdown fences):
        { "rawText": "...", "polishedText": "..." }
        """
        let response = try await callGeminiAudio(audioURL: audioURL, prompt: prompt, settings: settings)
        let cleaned = stripJSONFences(response)
        if let data = cleaned.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let raw = obj["rawText"] as? String,
           let polished = obj["polishedText"] as? String {
            return DictationResult(rawText: raw, polishedText: polished, providerUsed: .gemini)
        }
        let fallback = response.trimmingCharacters(in: .whitespacesAndNewlines)
        return DictationResult(rawText: fallback, polishedText: fallback, providerUsed: .gemini)
    }

    private func callGeminiAudio(audioURL: URL, prompt: String, settings: AppSettings) async throws -> String {
        let audioData = try Data(contentsOf: audioURL)
        let base64 = audioData.base64EncodedString()
        let mimeType = mimeTypeForURL(audioURL)

        let body: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        [
                            "inlineData": [
                                "mimeType": mimeType,
                                "data": base64
                            ]
                        ],
                        [
                            "text": prompt
                        ]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.2
            ]
        ]

        return try await executeGeminiRequest(body: body, settings: settings)
    }

    private func callGeminiText(prompt: String, settings: AppSettings) async throws -> String {
        let body: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.2
            ]
        ]
        return try await executeGeminiRequest(body: body, settings: settings)
    }

    private func executeGeminiRequest(body: [String: Any], settings: AppSettings) async throws -> String {
        let apiKey = settings.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = settings.geminiModel.isEmpty ? "gemini-2.5-flash" : settings.geminiModel
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
            throw NSError(domain: "Wipa.Gemini", code: 1, userInfo: [NSLocalizedDescriptionKey: "URL ของ Gemini API ไม่ถูกต้อง"])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "Wipa.Gemini", code: 2, userInfo: [NSLocalizedDescriptionKey: "Gemini API error: \(errBody)"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw NSError(domain: "Wipa.Gemini", code: 3, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่านผลลัพธ์จาก Gemini API ได้"])
        }

        return parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    // MARK: - OpenAI REST API

    private func openAIDictation(
        audioURL: URL,
        settings: AppSettings,
        dictionaryContext: String
    ) async throws -> DictationResult {
        let raw = try await callOpenAIWhisper(audioURL: audioURL, language: settings.language, settings: settings)
        let system = "You are Wipa's voice dictation editor. \(settings.dictationStyle.promptInstruction) \(dictionaryContext) Return ONLY the polished text."
        let polished = try await callOpenAIChat(system: system, user: raw, settings: settings).trimmingCharacters(in: .whitespacesAndNewlines)
        return DictationResult(rawText: raw, polishedText: polished, providerUsed: .openAI)
    }

    private func callOpenAIWhisper(audioURL: URL, language: SpeechLanguage, settings: AppSettings) async throws -> String {
        let apiKey = settings.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: "https://api.openai.com/v1/audio/transcriptions") else {
            throw NSError(domain: "Wipa.OpenAI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid OpenAI URL"])
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let audioData = try Data(contentsOf: audioURL)
        var data = Data()

        func appendField(name: String, value: String) {
            data.append("--\(boundary)\r\n".data(using: .utf8)!)
            data.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            data.append("\(value)\r\n".data(using: .utf8)!)
        }

        appendField(name: "model", value: "whisper-1")
        if language == .thai { appendField(name: "language", value: "th") }
        if language == .english { appendField(name: "language", value: "en") }

        data.append("--\(boundary)\r\n".data(using: .utf8)!)
        data.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(audioURL.lastPathComponent)\"\r\n".data(using: .utf8)!)
        data.append("Content-Type: \(mimeTypeForURL(audioURL))\r\n\r\n".data(using: .utf8)!)
        data.append(audioData)
        data.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = data

        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errBody = String(data: respData, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "Wipa.OpenAI", code: 2, userInfo: [NSLocalizedDescriptionKey: "OpenAI Whisper error: \(errBody)"])
        }

        if let obj = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
           let text = obj["text"] as? String {
            return text
        }
        throw NSError(domain: "Wipa.OpenAI", code: 3, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่านผลลัพธ์จาก Whisper ได้"])
    }

    private func callOpenAIChat(system: String, user: String, settings: AppSettings) async throws -> String {
        let apiKey = settings.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = settings.openAIModel.isEmpty ? "gpt-4o-mini" : settings.openAIModel
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw NSError(domain: "Wipa.OpenAI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid OpenAI URL"])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "Wipa.OpenAI", code: 2, userInfo: [NSLocalizedDescriptionKey: "OpenAI Chat error: \(errBody)"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw NSError(domain: "Wipa.OpenAI", code: 3, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่านผลลัพธ์จาก OpenAI ได้"])
        }

        return content
    }

    // MARK: - Local / Deterministic Fallback Engines

    func cleanDictationLocally(_ raw: String, style: DictationStyle) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fillers = ["เอ่อ ", "อ่า ", "อืม ", "แบบว่า ", "คือว่า ", "เอ่อ", "อ่า", "um ", "uh ", "uhh ", "umm "]
        for filler in fillers {
            text = text.replacingOccurrences(of: filler, with: "", options: [.caseInsensitive])
        }
        while text.contains("  ") {
            text = text.replacingOccurrences(of: "  ", with: " ")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if style == .bulletPoints {
            let parts = text
                .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if parts.count > 1 {
                return parts.map { "• \($0)" }.joined(separator: "\n")
            }
        }
        return text
    }

    private func buildLocalMeetingAnalysis(
        transcript: String,
        existingSegments: [TranscriptSegment] = [],
        title: String,
        template: SummaryTemplate,
        highlights: [TimeInterval]
    ) -> MeetingAnalysisResult {
        let sentences = transcript
            .components(separatedBy: CharacterSet(charactersIn: "\n.!?"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let segments: [TranscriptSegment]
        if !existingSegments.isEmpty {
            segments = existingSegments
        } else {
            segments = sentences.isEmpty
                ? [TranscriptSegment(speaker: "Speaker 1", timestamp: "00:00", text: transcript)]
                : sentences.enumerated().map { idx, line in
                    TranscriptSegment(
                        speaker: "Speaker 1",
                        timestamp: formatTimestamp(TimeInterval(idx * 10)),
                        text: line,
                        isHighlighted: !highlights.isEmpty && idx == 0
                    )
                }
        }

        let actionKeywords = ["ต้อง", "จะทำ", "ส่ง", "นัด", "ติดตาม", "todo", "action", "follow up", "deadline", "สร้าง", "เช็ค"]
        let actionItems = sentences
            .filter { line in actionKeywords.contains(where: { line.localizedCaseInsensitiveContains($0) }) }
            .prefix(6)
            .map { ActionItem(title: $0) }

        let keyPoints = Array(sentences.prefix(5))
        let overview = sentences.prefix(3).joined(separator: " ")

        let mindMap = MindMapNode(
            title: title,
            children: [
                MindMapNode(title: "ประเด็นหลัก", children: keyPoints.prefix(3).map { MindMapNode(title: String($0.prefix(48))) }),
                MindMapNode(title: "Action Items", children: actionItems.isEmpty
                    ? [MindMapNode(title: "ยังไม่มีงานที่ระบุชัดเจน")]
                    : actionItems.prefix(3).map { MindMapNode(title: String($0.title.prefix(48))) })
            ]
        )

        let summary = MeetingSummary(
            overview: overview.isEmpty ? "ถอดเสียงเรียบร้อย (โหมด Local — เพิ่ม Gemini หรือ OpenAI API Key ในหน้าตั้งค่าเพื่อสรุปเชิงลึกและแยกผู้พูดอัตโนมัติ)" : overview,
            keyPoints: keyPoints.isEmpty ? [transcript] : keyPoints,
            decisions: [],
            actionItems: Array(actionItems),
            mindMap: mindMap,
            templateUsed: template
        )

        return MeetingAnalysisResult(segments: segments, fullText: transcript, summary: summary)
    }

    private func answerMeetingLocally(question: String, meeting: MeetingRecording) -> String {
        let tokens = question
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 }

        let matches = meeting.transcript.filter { seg in
            tokens.contains { seg.text.lowercased().contains($0) }
        }

        if !matches.isEmpty {
            let excerpts = matches.prefix(3).map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
            return "พบช่วงที่เกี่ยวข้องในบันทึกการประชุมนี้:\n\(excerpts)"
        }

        if let overview = meeting.summary?.overview, !overview.isEmpty {
            return "สรุปภาพรวมของประชุม \"\(meeting.title)\":\n\(overview)\n\n(เคล็ดลับ: เพิ่ม Gemini API Key ในหน้าตั้งค่าเพื่อถาม-ตอบเชิงลึกแบบ AI เต็มรูปแบบ)"
        }
        return "ยังไม่พบคำที่ตรงกันในบันทึกการประชุมนี้ครับ"
    }

    private func planAgentLocally(command: String) -> AgentPlanningResult {
        let lower = command.lowercased()
        var actions: [AgentActionPlan] = []

        if lower.contains("นัด") || lower.contains("ประชุม") || lower.contains("calendar") || lower.contains("meeting") {
            let offset = lower.contains("พรุ่งนี้") || lower.contains("tomorrow") ? "1" : "0"
            actions.append(
                AgentActionPlan(
                    tool: .calendarEvent,
                    title: "สร้างนัดหมายใน Apple Calendar",
                    summary: "สร้างนัดหมาย: \(command)",
                    parameters: [
                        "title": command,
                        "dateOffsetDays": offset,
                        "hour": "10",
                        "minute": "0",
                        "durationMinutes": "60",
                        "notes": "สร้างโดย Wipa AI Agent"
                    ],
                    requiresConfirmation: true
                )
            )
        }

        if lower.contains("อีเมล") || lower.contains("เมล") || lower.contains("email") || lower.contains("mail") {
            actions.append(
                AgentActionPlan(
                    tool: .draftEmail,
                    title: "เปิดร่างอีเมลใน Apple Mail",
                    summary: "สร้างร่างอีเมลจากคำสั่งเสียง",
                    parameters: [
                        "to": "",
                        "subject": "Draft from Wipa",
                        "body": command
                    ],
                    requiresConfirmation: true
                )
            )
        }

        if lower.contains("โน้ต") || lower.contains("บันทึกไฟล์") || lower.contains("note") || lower.contains("markdown") {
            actions.append(
                AgentActionPlan(
                    tool: .saveNote,
                    title: "บันทึกไฟล์โน้ต Markdown",
                    summary: "บันทึกข้อความลงโฟลเดอร์ WipaNotes",
                    parameters: [
                        "filename": "note-\(Int(Date().timeIntervalSince1970)).md",
                        "content": "# Wipa Note\n\n\(command)\n"
                    ],
                    requiresConfirmation: false
                )
            )
        }

        if lower.contains("เตือน") || lower.contains("reminder") {
            actions.append(
                AgentActionPlan(
                    tool: .appleReminder,
                    title: "เพิ่มใน Apple Reminders",
                    summary: "สร้างรายการเตือนความจำ: \(command)",
                    parameters: [
                        "title": command,
                        "notes": "สร้างจาก Wipa AI Agent"
                    ],
                    requiresConfirmation: false
                )
            )
        }

        if lower.contains("webhook") || lower.contains("n8n") || lower.contains("ส่งต่อ") {
            actions.append(
                AgentActionPlan(
                    tool: .triggerWebhook,
                    title: "ส่งข้อมูลไปยัง Webhook",
                    summary: "ยิง Webhook พร้อมคำสั่งของคุณ",
                    parameters: [
                        "event": "wipa_voice_command",
                        "payload": command
                    ],
                    requiresConfirmation: true
                )
            )
        }

        if actions.isEmpty {
            actions.append(
                AgentActionPlan(
                    tool: .createTask,
                    title: "สร้างงานใหม่ใน Wipa",
                    summary: "บันทึกงาน: \(command)",
                    parameters: [
                        "title": command,
                        "details": "สร้างจากคำสั่งเสียง (Local Mode)",
                        "dueDate": "",
                        "priority": lower.contains("ด่วน") || lower.contains("urgent") ? "high" : "medium"
                    ],
                    requiresConfirmation: false
                )
            )
        }

        let reply = "เตรียมแผนงานจากคำสั่งของคุณเรียบร้อยแล้ว (\(actions.count) รายการ) — หากต้องการให้ AI คิดแผนหลายขั้นตอนและร่างเนื้อหาอัตโนมัติ แนะนำเชื่อม Gemini API ในหน้าตั้งค่าครับ"
        return AgentPlanningResult(reply: reply, actions: actions)
    }

    // MARK: - JSON Parsers

    private func parseMeetingJSON(
        _ rawJSON: String,
        fallbackTranscript: String,
        fallbackSegments: [TranscriptSegment] = [],
        template: SummaryTemplate,
        title: String
    ) -> MeetingAnalysisResult {
        let cleaned = stripJSONFences(rawJSON)
        guard let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return buildLocalMeetingAnalysis(
                transcript: fallbackTranscript.isEmpty ? rawJSON : fallbackTranscript,
                existingSegments: fallbackSegments,
                title: title,
                template: template,
                highlights: []
            )
        }

        let rawSegments = obj["segments"] as? [[String: Any]] ?? []
        let parsedSegments: [TranscriptSegment] = rawSegments.map { item in
            TranscriptSegment(
                speaker: item["speaker"] as? String ?? "Speaker",
                timestamp: item["timestamp"] as? String ?? "00:00",
                text: item["text"] as? String ?? "",
                isHighlighted: item["isHighlighted"] as? Bool ?? false
            )
        }.filter { !$0.text.isEmpty }
        let segments = parsedSegments.isEmpty ? fallbackSegments : parsedSegments

        let fullText = segments.isEmpty
            ? fallbackTranscript
            : segments.map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")

        let rawActions = obj["actionItems"] as? [[String: Any]] ?? []
        let actionItems: [ActionItem] = rawActions.map { item in
            ActionItem(
                title: item["title"] as? String ?? "",
                owner: item["owner"] as? String ?? "",
                dueDate: item["dueDate"] as? String ?? ""
            )
        }.filter { !$0.title.isEmpty }

        let mindMapObj = obj["mindMap"] as? [String: Any]
        let mindMap = parseMindMapNode(mindMapObj) ?? MindMapNode(title: title, children: [])

        let summary = MeetingSummary(
            overview: obj["overview"] as? String ?? "",
            keyPoints: obj["keyPoints"] as? [String] ?? [],
            decisions: obj["decisions"] as? [String] ?? [],
            actionItems: actionItems,
            mindMap: mindMap,
            templateUsed: template
        )

        return MeetingAnalysisResult(segments: segments, fullText: fullText, summary: summary)
    }

    private func parseMindMapNode(_ dict: [String: Any]?) -> MindMapNode? {
        guard let dict, let title = dict["title"] as? String else { return nil }
        let rawChildren = dict["children"] as? [[String: Any]] ?? []
        let children = rawChildren.compactMap { parseMindMapNode($0) }
        return MindMapNode(title: title, children: children)
    }

    private func parseAgentJSON(_ rawJSON: String, fallbackCommand: String) -> AgentPlanningResult {
        let cleaned = stripJSONFences(rawJSON)
        guard let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return AgentPlanningResult(reply: rawJSON, actions: [])
        }

        let reply = obj["reply"] as? String ?? "ดำเนินการวางแผนเรียบร้อยครับ"
        let rawActions = obj["actions"] as? [[String: Any]] ?? []
        let actions: [AgentActionPlan] = rawActions.compactMap { item in
            guard let toolRaw = item["tool"] as? String,
                  let tool = AgentToolType(rawValue: toolRaw) else { return nil }
            let rawParams = item["parameters"] as? [String: Any] ?? [:]
            var stringParams: [String: String] = [:]
            for (k, v) in rawParams {
                stringParams[k] = "\(v)"
            }
            return AgentActionPlan(
                tool: tool,
                title: item["title"] as? String ?? tool.displayName,
                summary: item["summary"] as? String ?? fallbackCommand,
                parameters: stringParams,
                requiresConfirmation: item["requiresConfirmation"] as? Bool ?? false
            )
        }

        return AgentPlanningResult(reply: reply, actions: actions)
    }

    private func stripJSONFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```json") {
            result = String(result.dropFirst(7))
        } else if result.hasPrefix("```") {
            result = String(result.dropFirst(3))
        }
        if result.hasSuffix("```") {
            result = String(result.dropLast(3))
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func mimeTypeForURL(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "ogg": return "audio/ogg"
        case "flac": return "audio/flac"
        case "caf": return "audio/x-caf"
        default: return "audio/mp4"
        }
    }

    private func formatTimestamp(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

import Foundation

// MARK: - App Interface Language

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case thai = "th"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return L10n.t("ตามระบบ macOS", "System Default")
        case .thai: return "ภาษาไทย"
        case .english: return "English"
        }
    }
}

// MARK: - AI Provider & Settings

enum AIProvider: String, Codable, CaseIterable, Identifiable {
    case onDevice = "on_device"
    case openThai = "openthai"
    case claudeCLI = "claude_cli"
    case codexCLI = "codex_cli"
    case gemini = "gemini"
    case openAI = "openai"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .onDevice: return L10n.t("On-Device (Apple Speech — ไม่ต้องใช้ Key)", "On-Device (Apple Speech — No API Key)")
        case .openThai: return L10n.t("OpenThai 2.0 (Local Ollama / vLLM Server)", "OpenThai 2.0 (Local Ollama / vLLM Server)")
        case .claudeCLI: return L10n.t("Claude Code CLI (ใช้สิทธิ์ CLI บนเครื่อง)", "Claude Code CLI (Local CLI Auth)")
        case .codexCLI: return L10n.t("Codex CLI (ใช้สิทธิ์ CLI บนเครื่อง)", "Codex CLI (Local CLI Auth)")
        case .gemini: return L10n.t("Google Gemini API (แนะนำสำหรับไทย-อังกฤษ)", "Google Gemini API (Recommended Thai-EN)")
        case .openAI: return "OpenAI API (Whisper + GPT)"
        }
    }

    var shortName: String {
        switch self {
        case .onDevice: return "Local"
        case .openThai: return "OpenThai 2.0"
        case .claudeCLI: return "Claude CLI"
        case .codexCLI: return "Codex CLI"
        case .gemini: return "Gemini"
        case .openAI: return "OpenAI"
        }
    }
}

enum ASREngine: String, Codable, CaseIterable, Identifiable {
    case auto = "auto"
    case openThaiStreaming = "openthai_streaming"
    case appleSpeech = "apple_speech"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return L10n.t("อัตโนมัติตามโหมด AI ที่เลือก", "Auto (Prefer OpenThai ASR if ready)")
        case .openThaiStreaming: return L10n.t("OpenThai 2.0 ASR Streaming (Real-time ไทย)", "OpenThai 2.0 ASR Streaming (Real-time Thai)")
        case .appleSpeech: return "Apple Speech On-Device"
        }
    }
}

enum SlideOCREngine: String, Codable, CaseIterable, Identifiable {
    case auto = "auto"
    case openThaiOCR = "openthai_ocr"
    case appleVision = "apple_vision"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return L10n.t("อัตโนมัติ (OpenThai OCR ถ้าพร้อม -> Apple Vision)", "Auto (OpenThai OCR if ready -> Apple Vision)")
        case .openThaiOCR: return "OpenThai OCR / Typhoon OCR (Ollama / vLLM)"
        case .appleVision: return L10n.t("Apple Vision On-Device (ออฟไลน์ทันที ไม่ต้องลงโมเดล)", "Apple Vision On-Device (Instant Offline)")
        }
    }
}

enum OpenThaiLatencyProfile: String, Codable, CaseIterable, Identifiable {
    case ultraFast80 = "80ms"
    case fast320 = "320ms"
    case balanced560 = "560ms"
    case accurate1120 = "1120ms"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ultraFast80: return L10n.t("80 ms (ไวสุด)", "80 ms (Ultra Fast)")
        case .fast320: return L10n.t("320 ms (เร็ว)", "320 ms (Fast)")
        case .balanced560: return L10n.t("560 ms (สมดุล — แนะนำ)", "560 ms (Balanced — Recommended)")
        case .accurate1120: return L10n.t("1,120 ms (แม่นยำสุด)", "1,120 ms (Most Accurate)")
        }
    }
}

enum DictationStyle: String, Codable, CaseIterable, Identifiable {
    case autoContext = "auto_context"
    case aiPrompt = "ai_prompt"
    case natural = "natural"
    case formal = "formal"
    case casual = "casual"
    case bulletPoints = "bullets"
    case technical = "technical"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .autoContext: return L10n.t("อัตโนมัติตามแอป (Smart Tone)", "Auto by App (Smart Tone)")
        case .aiPrompt: return L10n.t("สั่งงาน AI / Prompt (Structured)", "AI Chat / Agent Prompt")
        case .natural: return L10n.t("ธรรมชาติ (Clean Natural)", "Clean Natural")
        case .formal: return L10n.t("ทางการ / อีเมล (Formal)", "Formal / Email")
        case .casual: return L10n.t("แชทสบายๆ (Casual)", "Casual Chat")
        case .bulletPoints: return L10n.t("สรุปเป็นข้อ (Bullets)", "Bullet Points")
        case .technical: return L10n.t("งานเทคนิค / โค้ด (Technical)", "Technical / Code")
        }
    }

    var shortName: String {
        switch self {
        case .autoContext: return L10n.t("อัตโนมัติ", "Auto")
        case .aiPrompt: return "AI Prompt"
        case .natural: return L10n.t("ธรรมชาติ", "Natural")
        case .formal: return L10n.t("ทางการ", "Formal")
        case .casual: return L10n.t("แชทสบายๆ", "Casual")
        case .bulletPoints: return L10n.t("สรุปเป็นข้อ", "Bullets")
        case .technical: return L10n.t("งานเทคนิค", "Technical")
        }
    }

    var promptInstruction: String {
        let coreRules = """
        Core editing rules (Thai, English, and mixed Thai-English):
        - Remove verbal fillers and stutters (e.g. เอ่อ, อืม, แบบว่า, คือ, นะครับแบบ, um, uh, like, you know).
        - Backtrack & self-correction: if the speaker changes their mind mid-sentence (e.g. "เอ้ย ไม่ใช่", "เดี๋ยว เปลี่ยนเป็น", "ไม่เอา เอาเป็น", "แก้เป็น", "actually no", "wait", "scratch that", "make that"), discard the superseded phrase and output ONLY the speaker's final intended meaning.
        - Auto-formatting: if the speaker enumerates items (e.g. "หนึ่ง... สอง... สาม...", "ข้อแรก... ข้อสอง...", "first... second..."), format cleanly as a concise list or well-spaced paragraphs.
        - Preserve exact Thai/English code-switching, proper nouns, numbers, URLs, and dates cleanly.
        - Output ONLY the final text ready to paste — never add quotes, preambles, or explanations.
        """
        switch self {
        case .autoContext, .natural:
            return "\(coreRules)\nTone: Clear, natural, well-paced written prose matching the speaker's language and target app context."
        case .aiPrompt:
            return """
            \(coreRules)
            Tone (Interactive AI Chat / AI Agent Prompt):
            - Write a crisp, actionable prompt directed at an AI assistant or coding agent in the speaker's language (Thai or mixed Thai-English).
            - For short instructions (1-2 sentences), keep it direct, clear, and concise in a single paragraph.
            - For longer multi-part requests with multiple requirements or constraints, organize cleanly into a short goal line followed by concise bullet points (requirements / constraints) WITHOUT inventing any extra requirements the speaker did not say.
            - Preserve exact file names, code identifiers, CLI commands, and technical terms verbatim.
            """
        case .formal:
            return "\(coreRules)\nTone: Polite, well-structured formal business prose suitable for emails, clients, or official documents."
        case .casual:
            return "\(coreRules)\nTone: Friendly, concise, natural chat tone suitable for Slack, LINE, or team messaging."
        case .bulletPoints:
            return "\(coreRules)\nTone: Organize the spoken ideas into crisp bullet points with clear wording."
        case .technical:
            return "\(coreRules)\nTone: Precise technical writing for code, PR reviews, terminals, or engineering threads. Preserve English identifiers, camelCase/snake_case symbols, file paths, and CLI flags verbatim."
        }
    }
}

enum DictationPolishSpeed: String, Codable, CaseIterable, Identifiable {
    case fast = "fast"
    case balanced = "balanced"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fast: return L10n.t("เร็วสุด ⚡ (Fast Polish)", "Fastest ⚡ (Fast Polish)")
        case .balanced: return L10n.t("สมดุล (AI เกลาทุกครั้ง)", "Balanced (Always AI Polish)")
        }
    }

    var shortName: String {
        switch self {
        case .fast: return L10n.t("เร็วสุด ⚡", "Fast ⚡")
        case .balanced: return L10n.t("สมดุล", "Balanced")
        }
    }
}

enum SpeechLanguage: String, Codable, CaseIterable, Identifiable {
    case auto = "auto"
    case thai = "th-TH"
    case english = "en-US"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return L10n.t("อัตโนมัติ (ไทย + อังกฤษ)", "Auto (Thai + English)")
        case .thai: return L10n.t("ภาษาไทย (th-TH)", "Thai (th-TH)")
        case .english: return "English (en-US)"
        }
    }

    var appleLocaleIdentifier: String {
        switch self {
        case .auto, .thai: return "th-TH"
        case .english: return "en-US"
        }
    }
}

enum SummaryTemplate: String, Codable, CaseIterable, Identifiable {
    case meetingNotes = "meeting_notes"
    case executive = "executive"
    case brainstorm = "brainstorm"
    case interview = "interview"
    case standup = "standup"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .meetingNotes: return L10n.t("สรุปการประชุม (Meeting Notes)", "Meeting Notes")
        case .executive: return L10n.t("สรุปผู้บริหาร (Executive Brief)", "Executive Brief")
        case .brainstorm: return L10n.t("ระดมสมอง (Brainstorm)", "Brainstorm")
        case .interview: return L10n.t("บทสัมภาษณ์ (Interview)", "Interview")
        case .standup: return "Daily Standup"
        }
    }

    var icon: String {
        switch self {
        case .meetingNotes: return "doc.text.fill"
        case .executive: return "briefcase.fill"
        case .brainstorm: return "lightbulb.fill"
        case .interview: return "person.2.fill"
        case .standup: return "clock.arrow.circlepath"
        }
    }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return L10n.t("ตามระบบ", "System")
        case .light: return L10n.t("สว่าง (Alabaster)", "Light (Alabaster)")
        case .dark: return L10n.t("มืด (Obsidian)", "Dark (Obsidian)")
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    var next: AppAppearance {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }
}

enum GlassFinish: String, Codable, CaseIterable, Identifiable {
    case quiet = "quiet"
    case liquid = "liquid"
    case prism = "prism"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .quiet: return "Quiet Glass"
        case .liquid: return "Liquid Gloss"
        case .prism: return "Prism Crystal"
        }
    }
}

enum DictationHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case optionD = "opt_d"
    case controlOptionSpace = "ctrl_opt_space"
    case commandShiftD = "cmd_shift_d"
    case optionW = "opt_w"
    case optionSpace = "opt_space"

    var id: String { rawValue }

    var symbolLabel: String {
        switch self {
        case .optionD: return "⌥D"
        case .controlOptionSpace: return "⌃⌥Space"
        case .commandShiftD: return "⌘⇧D"
        case .optionW: return "⌥W"
        case .optionSpace: return "⌥Space"
        }
    }

    var displayName: String {
        switch self {
        case .optionD: return "⌥D (แนะนำ — ไม่ชน ChatGPT)"
        case .controlOptionSpace: return "⌃⌥Space"
        case .commandShiftD: return "⌘⇧D"
        case .optionW: return "⌥W"
        case .optionSpace: return "⌥Space (อาจชน ChatGPT Desktop)"
        }
    }
}

enum AgentHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case optionA = "opt_a"
    case controlOptionA = "ctrl_opt_a"
    case commandShiftA = "cmd_shift_a"
    case optionShiftSpace = "opt_shift_space"

    var id: String { rawValue }

    var symbolLabel: String {
        switch self {
        case .optionA: return "⌥A"
        case .controlOptionA: return "⌃⌥A"
        case .commandShiftA: return "⌘⇧A"
        case .optionShiftSpace: return "⌥⇧Space"
        }
    }

    var displayName: String {
        switch self {
        case .optionA: return "⌥A (แนะนำ)"
        case .controlOptionA: return "⌃⌥A"
        case .commandShiftA: return "⌘⇧A"
        case .optionShiftSpace: return "⌥⇧Space"
        }
    }
}

enum SlideHotkeyPreset: String, Codable, CaseIterable, Identifiable {
    case optionS = "opt_s"
    case controlOptionS = "ctrl_opt_s"
    case commandShiftS = "cmd_shift_s"
    case optionShiftS = "opt_shift_s"

    var id: String { rawValue }

    var symbolLabel: String {
        switch self {
        case .optionS: return "⌥S"
        case .controlOptionS: return "⌃⌥S"
        case .commandShiftS: return "⌘⇧S"
        case .optionShiftS: return "⌥⇧S"
        }
    }

    var displayName: String {
        switch self {
        case .optionS: return "⌥S (แนะนำ)"
        case .controlOptionS: return "⌃⌥S"
        case .commandShiftS: return "⌘⇧S"
        case .optionShiftS: return "⌥⇧S"
        }
    }
}

enum HoldToTalkKeyPreset: String, Codable, CaseIterable, Identifiable {
    case rightOption = "right_option"
    case fnGlobe = "fn_globe"
    case rightCommand = "right_command"
    case rightControl = "right_control"
    case disabled = "disabled"

    var id: String { rawValue }

    var symbolLabel: String {
        switch self {
        case .rightOption: return L10n.t("⌥ ขวา", "Right ⌥")
        case .fnGlobe: return "Fn"
        case .rightCommand: return L10n.t("⌘ ขวา", "Right ⌘")
        case .rightControl: return L10n.t("⌃ ขวา", "Right ⌃")
        case .disabled: return L10n.t("ปิด", "Off")
        }
    }

    var displayName: String {
        switch self {
        case .rightOption: return L10n.t("⌥ Option ขวา (แนะนำ — ไม่ชนคีย์ลัด)", "Right ⌥ Option (Recommended)")
        case .fnGlobe: return L10n.t("Fn / Globe (กดค้างพูด)", "Fn / Globe (Hold to Talk)")
        case .rightCommand: return L10n.t("⌘ Command ขวา", "Right ⌘ Command")
        case .rightControl: return L10n.t("⌃ Control ขวา", "Right ⌃ Control")
        case .disabled: return L10n.t("ปิดใช้ (ใช้เฉพาะคีย์ลัดสลับเปิด-ปิด)", "Disabled (Toggle Hotkey Only)")
        }
    }
}

enum SlideCaptureMode: String, Codable, CaseIterable, Identifiable {
    case fullScreen = "full_screen"
    case selectedWindow = "selected_window"
    case cropRegion = "crop_region"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fullScreen: return L10n.t("ทั้งหน้าจอ (ซ่อน Wipa)", "Full Screen (Hide Wipa)")
        case .selectedWindow: return L10n.t("เฉพาะหน้าต่างที่เลือก", "Selected Window")
        case .cropRegion: return L10n.t("ลากครอบกรอบสไลด์", "Drag to Crop Region")
        }
    }

    var shortName: String {
        switch self {
        case .fullScreen: return L10n.t("ทั้งหน้าจอ", "Full Screen")
        case .selectedWindow: return L10n.t("เฉพาะหน้าต่าง", "Window")
        case .cropRegion: return L10n.t("ลากครอบ", "Crop")
        }
    }

    var icon: String {
        switch self {
        case .fullScreen: return "display"
        case .selectedWindow: return "macwindow"
        case .cropRegion: return "crop"
        }
    }
}

struct CapturableWindowOption: Identifiable, Equatable {
    let id: UInt32
    let appName: String
    let title: String

    var displayLabel: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == appName {
            return appName
        }
        let shortTitle = trimmed.count > 40 ? String(trimmed.prefix(40)) + "…" : trimmed
        return "\(appName) — \(shortTitle)"
    }
}

struct AppSettings: Codable, Equatable {
    var appLanguage: AppLanguage = .system
    var appearance: AppAppearance = .system
    var glassFinish: GlassFinish = .liquid
    var dictationHotkey: DictationHotkeyPreset = .optionD
    var agentHotkey: AgentHotkeyPreset = .optionA
    var slideCaptureHotkey: SlideHotkeyPreset = .optionS
    var holdToTalkKey: HoldToTalkKeyPreset = .rightOption
    var enableDoubleTapHandsFree: Bool = true
    var slideCaptureMode: SlideCaptureMode = .fullScreen
    var autoMinimizeOnMeetingRecord: Bool = true
    var provider: AIProvider = .onDevice
    var asrEngine: ASREngine = .auto
    var openThaiASRBaseURL: String = "http://127.0.0.1:18081"
    var openThaiASRLatency: OpenThaiLatencyProfile = .balanced560
    var enableSpeakerDiarization: Bool = true
    var diarizationExpectedSpeakers: Int = 0 // 0 = auto-detect
    var openThaiLLMBaseURL: String = "http://127.0.0.1:11434/v1"
    var openThaiLLMModel: String = "openthai2.0"
    var openThaiLLMAPIKey: String = ""
    var slideOCREngine: SlideOCREngine = .auto
    var openThaiOCRBaseURL: String = "http://127.0.0.1:11434/v1"
    var openThaiOCRModel: String = "iapp/openthai2.0-ocr-markdown"
    var openThaiOCRAPIKey: String = ""
    var claudeCLIPath: String = ""
    var claudeCLIModel: String = ""
    var codexCLIPath: String = ""
    var codexCLIModel: String = ""
    var geminiAPIKey: String = ""
    var geminiModel: String = "gemini-2.5-flash"
    var openAIAPIKey: String = ""
    var openAIModel: String = "gpt-4o-mini"
    var language: SpeechLanguage = .auto
    var dictationStyle: DictationStyle = .autoContext
    var dictationPolishSpeed: DictationPolishSpeed = .fast
    var enableContextAwareness: Bool = true
    var enableVoiceCommandMode: Bool = true
    var autoPasteEnabled: Bool = true
    var preserveClipboardOnAutoPaste: Bool = true
    var enableSoundFeedback: Bool = true
    var enableVoiceAutoSubmit: Bool = true
    var showFloatingHUD: Bool = true
    var webhookURL: String = ""
    var workspaceNotesPath: String = "~/Documents/WipaNotes"
    var defaultShortcutName: String = ""

    enum CodingKeys: String, CodingKey {
        case appLanguage, appearance, glassFinish, dictationHotkey, agentHotkey, slideCaptureHotkey, holdToTalkKey, enableDoubleTapHandsFree
        case slideCaptureMode, autoMinimizeOnMeetingRecord
        case provider, asrEngine, openThaiASRBaseURL, openThaiASRLatency
        case enableSpeakerDiarization, diarizationExpectedSpeakers
        case openThaiLLMBaseURL, openThaiLLMModel, openThaiLLMAPIKey
        case slideOCREngine, openThaiOCRBaseURL, openThaiOCRModel, openThaiOCRAPIKey
        case claudeCLIPath, claudeCLIModel, codexCLIPath, codexCLIModel
        case geminiAPIKey, geminiModel, openAIAPIKey, openAIModel
        case language, dictationStyle, dictationPolishSpeed, enableContextAwareness, enableVoiceCommandMode, autoPasteEnabled, preserveClipboardOnAutoPaste, enableSoundFeedback, enableVoiceAutoSubmit, showFloatingHUD
        case webhookURL, workspaceNotesPath, defaultShortcutName
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appLanguage = try c.decodeIfPresent(AppLanguage.self, forKey: .appLanguage) ?? .system
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        glassFinish = try c.decodeIfPresent(GlassFinish.self, forKey: .glassFinish) ?? .liquid
        dictationHotkey = try c.decodeIfPresent(DictationHotkeyPreset.self, forKey: .dictationHotkey) ?? .optionD
        agentHotkey = try c.decodeIfPresent(AgentHotkeyPreset.self, forKey: .agentHotkey) ?? .optionA
        slideCaptureHotkey = try c.decodeIfPresent(SlideHotkeyPreset.self, forKey: .slideCaptureHotkey) ?? .optionS
        holdToTalkKey = try c.decodeIfPresent(HoldToTalkKeyPreset.self, forKey: .holdToTalkKey) ?? .rightOption
        enableDoubleTapHandsFree = try c.decodeIfPresent(Bool.self, forKey: .enableDoubleTapHandsFree) ?? true
        slideCaptureMode = try c.decodeIfPresent(SlideCaptureMode.self, forKey: .slideCaptureMode) ?? .fullScreen
        autoMinimizeOnMeetingRecord = try c.decodeIfPresent(Bool.self, forKey: .autoMinimizeOnMeetingRecord) ?? true
        provider = try c.decodeIfPresent(AIProvider.self, forKey: .provider) ?? .onDevice
        asrEngine = try c.decodeIfPresent(ASREngine.self, forKey: .asrEngine) ?? .auto
        openThaiASRBaseURL = try c.decodeIfPresent(String.self, forKey: .openThaiASRBaseURL) ?? "http://127.0.0.1:18081"
        openThaiASRLatency = try c.decodeIfPresent(OpenThaiLatencyProfile.self, forKey: .openThaiASRLatency) ?? .balanced560
        enableSpeakerDiarization = try c.decodeIfPresent(Bool.self, forKey: .enableSpeakerDiarization) ?? true
        diarizationExpectedSpeakers = try c.decodeIfPresent(Int.self, forKey: .diarizationExpectedSpeakers) ?? 0
        openThaiLLMBaseURL = try c.decodeIfPresent(String.self, forKey: .openThaiLLMBaseURL) ?? "http://127.0.0.1:11434/v1"
        openThaiLLMModel = try c.decodeIfPresent(String.self, forKey: .openThaiLLMModel) ?? "openthai2.0"
        openThaiLLMAPIKey = try c.decodeIfPresent(String.self, forKey: .openThaiLLMAPIKey) ?? ""
        slideOCREngine = try c.decodeIfPresent(SlideOCREngine.self, forKey: .slideOCREngine) ?? .auto
        openThaiOCRBaseURL = try c.decodeIfPresent(String.self, forKey: .openThaiOCRBaseURL) ?? "http://127.0.0.1:11434/v1"
        openThaiOCRModel = try c.decodeIfPresent(String.self, forKey: .openThaiOCRModel) ?? "iapp/openthai2.0-ocr-markdown"
        openThaiOCRAPIKey = try c.decodeIfPresent(String.self, forKey: .openThaiOCRAPIKey) ?? ""
        claudeCLIPath = try c.decodeIfPresent(String.self, forKey: .claudeCLIPath) ?? ""
        claudeCLIModel = try c.decodeIfPresent(String.self, forKey: .claudeCLIModel) ?? ""
        codexCLIPath = try c.decodeIfPresent(String.self, forKey: .codexCLIPath) ?? ""
        codexCLIModel = try c.decodeIfPresent(String.self, forKey: .codexCLIModel) ?? ""
        geminiAPIKey = try c.decodeIfPresent(String.self, forKey: .geminiAPIKey) ?? ""
        geminiModel = try c.decodeIfPresent(String.self, forKey: .geminiModel) ?? "gemini-2.5-flash"
        openAIAPIKey = try c.decodeIfPresent(String.self, forKey: .openAIAPIKey) ?? ""
        openAIModel = try c.decodeIfPresent(String.self, forKey: .openAIModel) ?? "gpt-4o-mini"
        language = try c.decodeIfPresent(SpeechLanguage.self, forKey: .language) ?? .auto
        dictationStyle = try c.decodeIfPresent(DictationStyle.self, forKey: .dictationStyle) ?? .autoContext
        dictationPolishSpeed = try c.decodeIfPresent(DictationPolishSpeed.self, forKey: .dictationPolishSpeed) ?? .fast
        enableContextAwareness = try c.decodeIfPresent(Bool.self, forKey: .enableContextAwareness) ?? true
        enableVoiceCommandMode = try c.decodeIfPresent(Bool.self, forKey: .enableVoiceCommandMode) ?? true
        autoPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPasteEnabled) ?? true
        preserveClipboardOnAutoPaste = try c.decodeIfPresent(Bool.self, forKey: .preserveClipboardOnAutoPaste) ?? true
        enableSoundFeedback = try c.decodeIfPresent(Bool.self, forKey: .enableSoundFeedback) ?? true
        enableVoiceAutoSubmit = try c.decodeIfPresent(Bool.self, forKey: .enableVoiceAutoSubmit) ?? true
        showFloatingHUD = try c.decodeIfPresent(Bool.self, forKey: .showFloatingHUD) ?? true
        webhookURL = try c.decodeIfPresent(String.self, forKey: .webhookURL) ?? ""
        workspaceNotesPath = try c.decodeIfPresent(String.self, forKey: .workspaceNotesPath) ?? "~/Documents/WipaNotes"
        defaultShortcutName = try c.decodeIfPresent(String.self, forKey: .defaultShortcutName) ?? ""
    }
}

// MARK: - Quick Dictate Models

struct DictationEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var rawText: String
    var polishedText: String
    var style: DictationStyle
    var language: SpeechLanguage
    var durationSeconds: TimeInterval
    var pastedAutomatically: Bool
    var providerUsed: AIProvider
    var targetAppName: String? = nil
    var isVoiceCommandEdit: Bool = false
    var polishLatencySeconds: TimeInterval? = nil

    enum CodingKeys: String, CodingKey {
        case id, createdAt, rawText, polishedText, style, language, durationSeconds, pastedAutomatically, providerUsed, targetAppName, isVoiceCommandEdit, polishLatencySeconds
    }

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        rawText: String,
        polishedText: String,
        style: DictationStyle,
        language: SpeechLanguage,
        durationSeconds: TimeInterval,
        pastedAutomatically: Bool,
        providerUsed: AIProvider,
        targetAppName: String? = nil,
        isVoiceCommandEdit: Bool = false,
        polishLatencySeconds: TimeInterval? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.rawText = rawText
        self.polishedText = polishedText
        self.style = style
        self.language = language
        self.durationSeconds = durationSeconds
        self.pastedAutomatically = pastedAutomatically
        self.providerUsed = providerUsed
        self.targetAppName = targetAppName
        self.isVoiceCommandEdit = isVoiceCommandEdit
        self.polishLatencySeconds = polishLatencySeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        rawText = try c.decode(String.self, forKey: .rawText)
        polishedText = try c.decode(String.self, forKey: .polishedText)
        style = try c.decodeIfPresent(DictationStyle.self, forKey: .style) ?? .natural
        language = try c.decodeIfPresent(SpeechLanguage.self, forKey: .language) ?? .auto
        durationSeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds) ?? 0
        pastedAutomatically = try c.decodeIfPresent(Bool.self, forKey: .pastedAutomatically) ?? false
        providerUsed = try c.decodeIfPresent(AIProvider.self, forKey: .providerUsed) ?? .onDevice
        targetAppName = try c.decodeIfPresent(String.self, forKey: .targetAppName)
        isVoiceCommandEdit = try c.decodeIfPresent(Bool.self, forKey: .isVoiceCommandEdit) ?? false
        polishLatencySeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .polishLatencySeconds)
    }
}

struct DictionaryEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var spokenTerm: String
    var replacement: String
    var note: String = ""
    var isEnabled: Bool = true
}

struct VoiceSnippet: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var triggerPhrase: String
    var expansion: String
    var note: String = ""
    var isEnabled: Bool = true
}

// MARK: - Voice Notes & Meetings Models

enum MeetingAudioSource: String, Codable, CaseIterable, Identifiable {
    case micAndSystem = "mic_and_system"
    case systemOnly = "system_only"
    case micOnly = "mic_only"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .micAndSystem: return L10n.t("ไมค์ + เสียงในเครื่อง", "Mic + System Audio")
        case .systemOnly: return L10n.t("เสียงในเครื่อง", "System Audio")
        case .micOnly: return L10n.t("ไมค์อย่างเดียว", "Mic Only")
        }
    }

    var shortName: String {
        switch self {
        case .micAndSystem: return L10n.t("ไมค์+ในเครื่อง", "Mic+System")
        case .systemOnly: return L10n.t("เสียงในเครื่อง", "System")
        case .micOnly: return L10n.t("ไมค์", "Mic")
        }
    }
}

struct MeetingSlideSnapshot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var timestamp: TimeInterval
    var imageFileName: String
    var caption: String = ""
    var ocrText: String = ""
    var ocrEngineUsed: String = ""

    enum CodingKeys: String, CodingKey {
        case id, timestamp, imageFileName, caption, ocrText, ocrEngineUsed
    }

    init(
        id: UUID = UUID(),
        timestamp: TimeInterval,
        imageFileName: String,
        caption: String = "",
        ocrText: String = "",
        ocrEngineUsed: String = ""
    ) {
        self.id = id
        self.timestamp = timestamp
        self.imageFileName = imageFileName
        self.caption = caption
        self.ocrText = ocrText
        self.ocrEngineUsed = ocrEngineUsed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        timestamp = try c.decode(TimeInterval.self, forKey: .timestamp)
        imageFileName = try c.decode(String.self, forKey: .imageFileName)
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        ocrText = try c.decodeIfPresent(String.self, forKey: .ocrText) ?? ""
        ocrEngineUsed = try c.decodeIfPresent(String.self, forKey: .ocrEngineUsed) ?? ""
    }
}

struct TranscriptSegment: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var speaker: String
    var timestamp: String
    var text: String
    var isHighlighted: Bool = false
}

struct ActionItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var owner: String = ""
    var dueDate: String = ""
    var isCompleted: Bool = false
    var sentToAgent: Bool = false
}

struct MindMapNode: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var children: [MindMapNode] = []
}

struct MeetingSummary: Codable, Equatable {
    var overview: String
    var keyPoints: [String]
    var decisions: [String]
    var actionItems: [ActionItem]
    var mindMap: MindMapNode
    var templateUsed: SummaryTemplate
    var generatedAt: Date = Date()
}

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var role: String // "user" or "assistant"
    var content: String
    var timestamp: Date = Date()
}

struct MeetingRecording: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var createdAt: Date = Date()
    var durationSeconds: TimeInterval
    var audioFileName: String
    var systemAudioFileName: String? = nil
    var audioSource: MeetingAudioSource = .micOnly
    var highlightTimestamps: [TimeInterval] = []
    var slides: [MeetingSlideSnapshot] = []
    var transcript: [TranscriptSegment] = []
    var fullTranscriptText: String = ""
    var summary: MeetingSummary?
    var askHistory: [ChatMessage] = []
    var tags: [String] = []
    var isProcessing: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, title, createdAt, durationSeconds, audioFileName
        case systemAudioFileName, audioSource, highlightTimestamps, slides
        case transcript, fullTranscriptText, summary, askHistory, tags, isProcessing
    }

    init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        durationSeconds: TimeInterval,
        audioFileName: String,
        systemAudioFileName: String? = nil,
        audioSource: MeetingAudioSource = .micOnly,
        highlightTimestamps: [TimeInterval] = [],
        slides: [MeetingSlideSnapshot] = [],
        transcript: [TranscriptSegment] = [],
        fullTranscriptText: String = "",
        summary: MeetingSummary? = nil,
        askHistory: [ChatMessage] = [],
        tags: [String] = [],
        isProcessing: Bool = false
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.audioFileName = audioFileName
        self.systemAudioFileName = systemAudioFileName
        self.audioSource = audioSource
        self.highlightTimestamps = highlightTimestamps
        self.slides = slides
        self.transcript = transcript
        self.fullTranscriptText = fullTranscriptText
        self.summary = summary
        self.askHistory = askHistory
        self.tags = tags
        self.isProcessing = isProcessing
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        durationSeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds) ?? 0
        audioFileName = try c.decode(String.self, forKey: .audioFileName)
        systemAudioFileName = try c.decodeIfPresent(String.self, forKey: .systemAudioFileName)
        audioSource = try c.decodeIfPresent(MeetingAudioSource.self, forKey: .audioSource) ?? .micOnly
        highlightTimestamps = try c.decodeIfPresent([TimeInterval].self, forKey: .highlightTimestamps) ?? []
        slides = try c.decodeIfPresent([MeetingSlideSnapshot].self, forKey: .slides) ?? []
        transcript = try c.decodeIfPresent([TranscriptSegment].self, forKey: .transcript) ?? []
        fullTranscriptText = try c.decodeIfPresent(String.self, forKey: .fullTranscriptText) ?? ""
        summary = try c.decodeIfPresent(MeetingSummary.self, forKey: .summary)
        askHistory = try c.decodeIfPresent([ChatMessage].self, forKey: .askHistory) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        isProcessing = try c.decodeIfPresent(Bool.self, forKey: .isProcessing) ?? false
    }
}

// MARK: - AI Agent Mode Models

enum AgentToolType: String, Codable, CaseIterable, Identifiable {
    case createTask = "create_task"
    case appleReminder = "apple_reminder"
    case calendarEvent = "calendar_event"
    case draftEmail = "draft_email"
    case saveNote = "save_note"
    case runShortcut = "run_shortcut"
    case triggerWebhook = "trigger_webhook"
    case answerOnly = "answer_only"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .createTask: return L10n.t("สร้างงานใน Wipa", "Create Wipa Task")
        case .appleReminder: return L10n.t("เพิ่มใน Apple Reminders", "Add to Apple Reminders")
        case .calendarEvent: return L10n.t("สร้างนัดหมาย Calendar", "Create Calendar Event")
        case .draftEmail: return L10n.t("ร่างอีเมล (Mail)", "Draft Email (Mail)")
        case .saveNote: return L10n.t("บันทึกไฟล์โน้ต Markdown", "Save Markdown Note")
        case .runShortcut: return L10n.t("รัน macOS Shortcut", "Run macOS Shortcut")
        case .triggerWebhook: return L10n.t("ส่ง Webhook (n8n / Make)", "Trigger Webhook")
        case .answerOnly: return L10n.t("ตอบคำถาม / แนะนำ", "Answer / Advice")
        }
    }

    var icon: String {
        switch self {
        case .createTask: return "checkmark.circle.fill"
        case .appleReminder: return "list.bullet.circle.fill"
        case .calendarEvent: return "calendar.badge.plus"
        case .draftEmail: return "envelope.fill"
        case .saveNote: return "doc.badge.plus"
        case .runShortcut: return "bolt.circle.fill"
        case .triggerWebhook: return "network"
        case .answerOnly: return "sparkles"
        }
    }
}

enum TaskPriority: String, Codable, CaseIterable, Identifiable {
    case low = "low"
    case medium = "medium"
    case high = "high"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .low: return L10n.t("ต่ำ", "Low")
        case .medium: return L10n.t("ปกติ", "Normal")
        case .high: return L10n.t("ด่วน", "High")
        }
    }
}

struct AgentTask: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var details: String = ""
    var dueDate: String = ""
    var priority: TaskPriority = .medium
    var isCompleted: Bool = false
    var source: String = "Voice Agent"
    var createdAt: Date = Date()
}

struct AgentActionPlan: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var tool: AgentToolType
    var title: String
    var summary: String
    var parameters: [String: String]
    var requiresConfirmation: Bool = false
    var executed: Bool = false
    var executionResult: String?
}

struct AgentRunLog: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var userCommand: String
    var assistantReply: String
    var actions: [AgentActionPlan]
}

// MARK: - App Navigation & HUD State

enum SidebarSection: String, CaseIterable, Identifiable {
    case dictation = "dictation"
    case meetings = "meetings"
    case agent = "agent"
    case dictionary = "dictionary"
    case settings = "settings"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dictation: return L10n.t("พิมพ์เสียง", "Quick Dictate")
        case .meetings: return L10n.t("บันทึก & สรุป", "Voice Notes")
        case .agent: return L10n.t("ผู้ช่วยวิภา", "Wipa Assistant")
        case .dictionary: return L10n.t("คำศัพท์ & ข้อความ", "Dictionary")
        case .settings: return L10n.t("ตั้งค่า", "Settings")
        }
    }

    var subtitle: String {
        switch self {
        case .dictation: return L10n.t("Quick Dictate", "Voice-to-Text")
        case .meetings: return L10n.t("Voice Notes", "Meetings & Slides")
        case .agent: return L10n.t("Assistant", "macOS Automation")
        case .dictionary: return L10n.t("พจนานุกรม & Snippets", "Terms & Snippets")
        case .settings: return L10n.t("Preferences", "AI & System")
        }
    }

    var icon: String {
        switch self {
        case .dictation: return "waveform.and.mic"
        case .meetings: return "mic.badge.plus"
        case .agent: return "cpu.fill"
        case .dictionary: return "text.book.closed.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

enum HUDMode: Equatable {
    case idle
    case recordingDictation
    case recordingAgent
    case processing(String)
    case completed(String)
    case error(String)
}

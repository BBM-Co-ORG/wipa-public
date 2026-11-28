import Foundation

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
        case .onDevice: return "On-Device (Apple Speech — ไม่ต้องใช้ Key)"
        case .openThai: return "OpenThai 2.0 (Local Ollama / vLLM Server)"
        case .claudeCLI: return "Claude Code CLI (ใช้สิทธิ์ CLI บนเครื่อง)"
        case .codexCLI: return "Codex CLI (ใช้สิทธิ์ CLI บนเครื่อง)"
        case .gemini: return "Google Gemini API (แนะนำสำหรับไทย-อังกฤษ)"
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
        case .auto: return "อัตโนมัติตามโหมด AI ที่เลือก"
        case .openThaiStreaming: return "OpenThai 2.0 ASR Streaming (Real-time ไทย)"
        case .appleSpeech: return "Apple Speech On-Device"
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
        case .ultraFast80: return "80 ms (ไวสุด)"
        case .fast320: return "320 ms (เร็ว)"
        case .balanced560: return "560 ms (สมดุล — แนะนำ)"
        case .accurate1120: return "1,120 ms (แม่นยำสุด)"
        }
    }
}

enum DictationStyle: String, Codable, CaseIterable, Identifiable {
    case natural = "natural"
    case formal = "formal"
    case casual = "casual"
    case bulletPoints = "bullets"
    case technical = "technical"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .natural: return "ธรรมชาติ (Clean Natural)"
        case .formal: return "ทางการ / อีเมล (Formal)"
        case .casual: return "แชทสบายๆ (Casual)"
        case .bulletPoints: return "สรุปเป็นข้อ (Bullets)"
        case .technical: return "งานเทคนิค / โค้ด (Technical)"
        }
    }

    var promptInstruction: String {
        switch self {
        case .natural:
            return "Clean up filler words, stutters, and self-corrections into clear, natural written prose preserving the speaker's language (Thai, English, or mixed Thai-English)."
        case .formal:
            return "Rewrite into polite, well-structured formal business prose suitable for emails or documents, preserving the speaker's language."
        case .casual:
            return "Keep a friendly, concise chat tone while removing fillers and fixing self-corrections."
        case .bulletPoints:
            return "Organize the spoken ideas into concise bullet points with clean phrasing."
        case .technical:
            return "Format cleanly for technical notes, Slack engineering threads, or code prompts, preserving technical terms and English identifiers accurately."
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
        case .auto: return "อัตโนมัติ (ไทย + อังกฤษ)"
        case .thai: return "ภาษาไทย (th-TH)"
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
        case .meetingNotes: return "สรุปการประชุม (Meeting Notes)"
        case .executive: return "สรุปผู้บริหาร (Executive Brief)"
        case .brainstorm: return "ระดมสมอง (Brainstorm)"
        case .interview: return "บทสัมภาษณ์ (Interview)"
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
        case .system: return "ตามระบบ"
        case .light: return "สว่าง (Alabaster)"
        case .dark: return "มืด (Obsidian)"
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

struct AppSettings: Codable, Equatable {
    var appearance: AppAppearance = .system
    var glassFinish: GlassFinish = .liquid
    var dictationHotkey: DictationHotkeyPreset = .optionD
    var agentHotkey: AgentHotkeyPreset = .optionA
    var provider: AIProvider = .onDevice
    var asrEngine: ASREngine = .auto
    var openThaiASRBaseURL: String = "http://127.0.0.1:18081"
    var openThaiASRLatency: OpenThaiLatencyProfile = .balanced560
    var openThaiLLMBaseURL: String = "http://127.0.0.1:11434/v1"
    var openThaiLLMModel: String = "openthai2.0"
    var openThaiLLMAPIKey: String = ""
    var claudeCLIPath: String = ""
    var claudeCLIModel: String = ""
    var codexCLIPath: String = ""
    var codexCLIModel: String = ""
    var geminiAPIKey: String = ""
    var geminiModel: String = "gemini-2.5-flash"
    var openAIAPIKey: String = ""
    var openAIModel: String = "gpt-4o-mini"
    var language: SpeechLanguage = .auto
    var dictationStyle: DictationStyle = .natural
    var autoPasteEnabled: Bool = true
    var showFloatingHUD: Bool = true
    var webhookURL: String = ""
    var workspaceNotesPath: String = "~/Documents/WipaNotes"
    var defaultShortcutName: String = ""

    enum CodingKeys: String, CodingKey {
        case appearance, glassFinish, dictationHotkey, agentHotkey, provider, asrEngine, openThaiASRBaseURL, openThaiASRLatency
        case openThaiLLMBaseURL, openThaiLLMModel, openThaiLLMAPIKey
        case claudeCLIPath, claudeCLIModel, codexCLIPath, codexCLIModel
        case geminiAPIKey, geminiModel, openAIAPIKey, openAIModel
        case language, dictationStyle, autoPasteEnabled, showFloatingHUD
        case webhookURL, workspaceNotesPath, defaultShortcutName
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        glassFinish = try c.decodeIfPresent(GlassFinish.self, forKey: .glassFinish) ?? .liquid
        dictationHotkey = try c.decodeIfPresent(DictationHotkeyPreset.self, forKey: .dictationHotkey) ?? .optionD
        agentHotkey = try c.decodeIfPresent(AgentHotkeyPreset.self, forKey: .agentHotkey) ?? .optionA
        provider = try c.decodeIfPresent(AIProvider.self, forKey: .provider) ?? .onDevice
        asrEngine = try c.decodeIfPresent(ASREngine.self, forKey: .asrEngine) ?? .auto
        openThaiASRBaseURL = try c.decodeIfPresent(String.self, forKey: .openThaiASRBaseURL) ?? "http://127.0.0.1:18081"
        openThaiASRLatency = try c.decodeIfPresent(OpenThaiLatencyProfile.self, forKey: .openThaiASRLatency) ?? .balanced560
        openThaiLLMBaseURL = try c.decodeIfPresent(String.self, forKey: .openThaiLLMBaseURL) ?? "http://127.0.0.1:11434/v1"
        openThaiLLMModel = try c.decodeIfPresent(String.self, forKey: .openThaiLLMModel) ?? "openthai2.0"
        openThaiLLMAPIKey = try c.decodeIfPresent(String.self, forKey: .openThaiLLMAPIKey) ?? ""
        claudeCLIPath = try c.decodeIfPresent(String.self, forKey: .claudeCLIPath) ?? ""
        claudeCLIModel = try c.decodeIfPresent(String.self, forKey: .claudeCLIModel) ?? ""
        codexCLIPath = try c.decodeIfPresent(String.self, forKey: .codexCLIPath) ?? ""
        codexCLIModel = try c.decodeIfPresent(String.self, forKey: .codexCLIModel) ?? ""
        geminiAPIKey = try c.decodeIfPresent(String.self, forKey: .geminiAPIKey) ?? ""
        geminiModel = try c.decodeIfPresent(String.self, forKey: .geminiModel) ?? "gemini-2.5-flash"
        openAIAPIKey = try c.decodeIfPresent(String.self, forKey: .openAIAPIKey) ?? ""
        openAIModel = try c.decodeIfPresent(String.self, forKey: .openAIModel) ?? "gpt-4o-mini"
        language = try c.decodeIfPresent(SpeechLanguage.self, forKey: .language) ?? .auto
        dictationStyle = try c.decodeIfPresent(DictationStyle.self, forKey: .dictationStyle) ?? .natural
        autoPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPasteEnabled) ?? true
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
}

struct DictionaryEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var spokenTerm: String
    var replacement: String
    var note: String = ""
    var isEnabled: Bool = true
}

// MARK: - Voice Notes & Meetings Models

enum MeetingAudioSource: String, Codable, CaseIterable, Identifiable {
    case micAndSystem = "mic_and_system"
    case micOnly = "mic_only"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .micAndSystem: return "ไมค์ + เสียงระบบ (ไร้บอท)"
        case .micOnly: return "ไมค์อย่างเดียว"
        }
    }

    var shortName: String {
        switch self {
        case .micAndSystem: return "ไมค์ + เสียงระบบ"
        case .micOnly: return "ไมค์"
        }
    }
}

struct MeetingSlideSnapshot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var timestamp: TimeInterval
    var imageFileName: String
    var caption: String = ""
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
        case .createTask: return "สร้างงานใน Wipa"
        case .appleReminder: return "เพิ่มใน Apple Reminders"
        case .calendarEvent: return "สร้างนัดหมาย Calendar"
        case .draftEmail: return "ร่างอีเมล (Mail)"
        case .saveNote: return "บันทึกไฟล์โน้ต Markdown"
        case .runShortcut: return "รัน macOS Shortcut"
        case .triggerWebhook: return "ส่ง Webhook (n8n / Make)"
        case .answerOnly: return "ตอบคำถาม / แนะนำ"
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
        case .low: return "ต่ำ"
        case .medium: return "ปกติ"
        case .high: return "ด่วน"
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
        case .dictation: return "พิมพ์เสียง"
        case .meetings: return "บันทึก & สรุป"
        case .agent: return "ผู้ช่วยวิภา"
        case .dictionary: return "คำศัพท์ของฉัน"
        case .settings: return "ตั้งค่า"
        }
    }

    var subtitle: String {
        switch self {
        case .dictation: return "Quick Dictate"
        case .meetings: return "Voice Notes"
        case .agent: return "Assistant"
        case .dictionary: return "Vocabulary"
        case .settings: return "Preferences"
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

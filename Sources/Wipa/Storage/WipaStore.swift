import Foundation
import Combine
import AppKit

@MainActor
final class WipaStore: ObservableObject {
    static let shared = WipaStore()

    @Published var settings: AppSettings {
        didSet {
            saveSettings()
            applyAppearance()
            if oldValue.dictationHotkey != settings.dictationHotkey || oldValue.agentHotkey != settings.agentHotkey {
                HotkeyAndPasteService.shared.registerHotkeys(
                    dictationPreset: settings.dictationHotkey,
                    agentPreset: settings.agentHotkey
                )
            }
        }
    }
    @Published var dictations: [DictationEntry] = [] {
        didSet { saveDictations() }
    }
    @Published var dictionary: [DictionaryEntry] = [] {
        didSet { saveDictionary() }
    }
    @Published var meetings: [MeetingRecording] = [] {
        didSet { saveMeetings() }
    }
    @Published var tasks: [AgentTask] = [] {
        didSet { saveTasks() }
    }
    @Published var agentLogs: [AgentRunLog] = [] {
        didSet { saveAgentLogs() }
    }

    @Published var selectedSection: SidebarSection = .dictation
    @Published var selectedMeetingID: UUID?
    @Published var hudMode: HUDMode = .idle
    @Published var hudLevel: Float = 0.0
    @Published var lastStatusBanner: String?

    let baseDirectory: URL
    let audioDirectory: URL
    let slidesDirectory: URL

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var isLoading = true

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.baseDirectory = appSupport.appendingPathComponent("Wipa", isDirectory: true)
        self.audioDirectory = baseDirectory.appendingPathComponent("Audio", isDirectory: true)
        self.slidesDirectory = baseDirectory.appendingPathComponent("Slides", isDirectory: true)

        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: slidesDirectory, withIntermediateDirectories: true)

        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .iso8601

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601

        self.settings = AppSettings()
        loadAll()
        isLoading = false
    }

    func applyAppearance() {
        switch settings.appearance {
        case .system:
            NSApp?.appearance = nil
        case .light:
            NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Helpers

    func audioURL(for fileName: String) -> URL {
        audioDirectory.appendingPathComponent(fileName)
    }

    func slideURL(for fileName: String) -> URL {
        slidesDirectory.appendingPathComponent(fileName)
    }

    func applyDictionary(to text: String) -> String {
        var result = text
        for entry in dictionary where entry.isEnabled && !entry.spokenTerm.isEmpty {
            result = result.replacingOccurrences(
                of: entry.spokenTerm,
                with: entry.replacement,
                options: [.caseInsensitive]
            )
        }
        return result
    }

    func dictionaryPromptContext() -> String {
        let active = dictionary.filter { $0.isEnabled && !$0.spokenTerm.isEmpty }
        guard !active.isEmpty else { return "" }
        let lines = active.map { "- \"\($0.spokenTerm)\" -> \"\($0.replacement)\"\($0.note.isEmpty ? "" : " (\($0.note))")" }
        return "Personal dictionary / preferred spellings:\n" + lines.joined(separator: "\n")
    }

    func addTaskFromActionItem(_ item: ActionItem, meetingTitle: String) {
        let newTask = AgentTask(
            title: item.title,
            details: item.owner.isEmpty ? "จากบันทึกเสียง: \(meetingTitle)" : "ผู้รับผิดชอบ: \(item.owner) | จากบันทึกเสียง: \(meetingTitle)",
            dueDate: item.dueDate,
            priority: .medium,
            source: "บันทึกเสียง: \(meetingTitle)"
        )
        tasks.insert(newTask, at: 0)
    }

    func deleteMeeting(_ meeting: MeetingRecording) {
        let url = audioURL(for: meeting.audioFileName)
        try? FileManager.default.removeItem(at: url)
        if let sysName = meeting.systemAudioFileName {
            try? FileManager.default.removeItem(at: audioURL(for: sysName))
        }
        for slide in meeting.slides {
            try? FileManager.default.removeItem(at: slideURL(for: slide.imageFileName))
        }
        meetings.removeAll { $0.id == meeting.id }
        if selectedMeetingID == meeting.id {
            selectedMeetingID = meetings.first?.id
        }
    }

    // MARK: - Persistence

    private func loadAll() {
        settings = load(AppSettings.self, from: "settings.json") ?? AppSettings()
        dictations = load([DictationEntry].self, from: "dictations.json") ?? []
        dictionary = load([DictionaryEntry].self, from: "dictionary.json") ?? defaultDictionary()
        meetings = load([MeetingRecording].self, from: "meetings.json") ?? []
        tasks = load([AgentTask].self, from: "tasks.json") ?? []
        agentLogs = load([AgentRunLog].self, from: "agent_logs.json") ?? []
        selectedMeetingID = meetings.first?.id
    }

    private func defaultDictionary() -> [DictionaryEntry] {
        [
            DictionaryEntry(spokenTerm: "วิภา", replacement: "Wipa", note: "ชื่อแอป (วิภา)"),
            DictionaryEntry(spokenTerm: "เอไอ", replacement: "AI", note: "คำย่อ"),
            DictionaryEntry(spokenTerm: "เอพีไอ", replacement: "API", note: "คำศัพท์เทคนิค")
        ]
    }

    private func load<T: Decodable>(_ type: T.Type, from filename: String) -> T? {
        let url = baseDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to filename: String) {
        guard !isLoading else { return }
        let url = baseDirectory.appendingPathComponent(filename)
        if let data = try? encoder.encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func saveSettings() { save(settings, to: "settings.json") }
    private func saveDictations() { save(dictations, to: "dictations.json") }
    private func saveDictionary() { save(dictionary, to: "dictionary.json") }
    private func saveMeetings() { save(meetings, to: "meetings.json") }
    private func saveTasks() { save(tasks, to: "tasks.json") }
    private func saveAgentLogs() { save(agentLogs, to: "agent_logs.json") }
}

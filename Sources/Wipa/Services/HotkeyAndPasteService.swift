import Foundation
import AppKit
import Carbon
import ApplicationServices

@MainActor
final class HotkeyAndPasteService: ObservableObject {
    static let shared = HotkeyAndPasteService()

    @Published var isAccessibilityTrusted: Bool = AXIsProcessTrusted()
    @Published var isHotkeyRegistered: Bool = false
    @Published var dictationHotkeyRegistered: Bool = false
    @Published var agentHotkeyRegistered: Bool = false
    @Published var hotkeyWarningMessage: String?

    var onDictationHotkey: (() -> Void)?
    var onAgentHotkey: (() -> Void)?

    private var dictationHotKeyRef: EventHotKeyRef?
    private var agentHotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private let dictationHotKeyID: UInt32 = 1
    private let agentHotKeyID: UInt32 = 2
    private let signature: OSType = 0x57495041 // "WIPA"
    private var pollTimer: Timer?
    private var activeObserver: NSObjectProtocol?

    private init() {
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityStatus()
                AudioRecorderService.shared.refreshMicrophoneStatus()
                SpeechService.shared.refreshStatus()
                SystemMeetingCaptureService.shared.refreshPermissionStatus()
            }
        }
        startPermissionPolling()
    }

    private func startPermissionPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let trusted = AXIsProcessTrusted()
                if trusted != self.isAccessibilityTrusted {
                    self.isAccessibilityTrusted = trusted
                    WipaLogger.shared.info("Permissions", "Accessibility status changed -> \(trusted)")
                }
                if trusted {
                    self.pollTimer?.invalidate()
                    self.pollTimer = nil
                }
            }
        }
    }

    // MARK: - Accessibility

    func refreshAccessibilityStatus() {
        isAccessibilityTrusted = AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refreshAccessibilityStatus()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Global Carbon Hotkeys (Customizable Presets + Conflict Reporting)

    func registerHotkeys(
        dictationPreset: DictationHotkeyPreset? = nil,
        agentPreset: AgentHotkeyPreset? = nil
    ) {
        let dictationPreset = dictationPreset ?? WipaStore.shared.settings.dictationHotkey
        let agentPreset = agentPreset ?? WipaStore.shared.settings.agentHotkey
        unregisterHotkeys()

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, eventRef, _ in
            guard let eventRef else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == noErr {
                let id = hotKeyID.id
                Task { @MainActor in
                    if id == 1 {
                        WipaLogger.shared.info("Hotkey", "Triggered Dictation hotkey")
                        HotkeyAndPasteService.shared.onDictationHotkey?()
                    } else if id == 2 {
                        WipaLogger.shared.info("Hotkey", "Triggered Agent hotkey")
                        HotkeyAndPasteService.shared.onAgentHotkey?()
                    }
                }
            }
            return noErr
        }

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )

        let (dictKeyCode, dictMods) = keySpec(for: dictationPreset)
        let id1 = EventHotKeyID(signature: signature, id: dictationHotKeyID)
        let reg1 = RegisterEventHotKey(
            dictKeyCode,
            dictMods,
            id1,
            GetApplicationEventTarget(),
            0,
            &dictationHotKeyRef
        )

        let (agentKeyCode, agentMods) = keySpec(for: agentPreset)
        let id2 = EventHotKeyID(signature: signature, id: agentHotKeyID)
        let reg2 = RegisterEventHotKey(
            agentKeyCode,
            agentMods,
            id2,
            GetApplicationEventTarget(),
            0,
            &agentHotKeyRef
        )

        dictationHotkeyRegistered = (installStatus == noErr && reg1 == noErr)
        agentHotkeyRegistered = (installStatus == noErr && reg2 == noErr)
        isHotkeyRegistered = dictationHotkeyRegistered && agentHotkeyRegistered

        var warnings: [String] = []
        if !dictationHotkeyRegistered {
            warnings.append("คีย์ลัดพิมพ์เสียง \(dictationPreset.symbolLabel) ลงทะเบียนไม่สำเร็จ (OSStatus \(reg1)) — อาจชนกับแอปอื่น กรุณาเปลี่ยนปุ่มในหน้าตั้งค่า")
        }
        if !agentHotkeyRegistered {
            warnings.append("คีย์ลัดผู้ช่วย \(agentPreset.symbolLabel) ลงทะเบียนไม่สำเร็จ (OSStatus \(reg2)) — อาจชนกับแอปอื่น")
        }
        if dictationPreset == .optionSpace {
            warnings.append("หมายเหตุ: ⌥Space มักชนกับ ChatGPT Desktop หรือตัวสลับภาษา macOS แนะนำใช้ ⌥D หรือ ⌃⌥Space")
        }

        hotkeyWarningMessage = warnings.isEmpty ? nil : warnings.joined(separator: "\n")

        if isHotkeyRegistered {
            WipaLogger.shared.info("Hotkey", "Registered hotkeys: Dictation=\(dictationPreset.symbolLabel), Agent=\(agentPreset.symbolLabel)")
        } else {
            WipaLogger.shared.error("Hotkey", "Hotkey conflict: install=\(installStatus), dict(\(dictationPreset.symbolLabel))=\(reg1), agent(\(agentPreset.symbolLabel))=\(reg2)")
        }
    }

    func unregisterHotkeys() {
        if let ref = dictationHotKeyRef {
            UnregisterEventHotKey(ref)
            dictationHotKeyRef = nil
        }
        if let ref = agentHotKeyRef {
            UnregisterEventHotKey(ref)
            agentHotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        dictationHotkeyRegistered = false
        agentHotkeyRegistered = false
        isHotkeyRegistered = false
    }

    private func keySpec(for preset: DictationHotkeyPreset) -> (UInt32, UInt32) {
        switch preset {
        case .optionD:
            return (UInt32(kVK_ANSI_D), UInt32(optionKey))
        case .controlOptionSpace:
            return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        case .commandShiftD:
            return (UInt32(kVK_ANSI_D), UInt32(cmdKey | shiftKey))
        case .optionW:
            return (UInt32(kVK_ANSI_W), UInt32(optionKey))
        case .optionSpace:
            return (UInt32(kVK_Space), UInt32(optionKey))
        }
    }

    private func keySpec(for preset: AgentHotkeyPreset) -> (UInt32, UInt32) {
        switch preset {
        case .optionA:
            return (UInt32(kVK_ANSI_A), UInt32(optionKey))
        case .controlOptionA:
            return (UInt32(kVK_ANSI_A), UInt32(controlKey | optionKey))
        case .commandShiftA:
            return (UInt32(kVK_ANSI_A), UInt32(cmdKey | shiftKey))
        case .optionShiftSpace:
            return (UInt32(kVK_Space), UInt32(optionKey | shiftKey))
        }
    }

    // MARK: - Copy & Auto-Paste into Active App

    func copyAndAutoPaste(text: String, autoPaste: Bool) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            WipaLogger.shared.warning("Paste", "Skipped paste because text is empty")
            return false
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        refreshAccessibilityStatus()
        guard autoPaste, isAccessibilityTrusted else {
            WipaLogger.shared.info("Paste", "Copied \(text.count) chars to clipboard (autoPaste=\(autoPaste), trusted=\(isAccessibilityTrusted))")
            return false
        }

        WipaLogger.shared.info("Paste", "Auto-pasting \(text.count) chars via CGEvent Cmd+V")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            Self.simulateCommandV()
        }
        return true
    }

    private static func simulateCommandV() {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
        keyDown?.flags = .maskCommand
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        keyUp?.flags = .maskCommand

        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}

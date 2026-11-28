import SwiftUI
import AppKit

struct MenuBarContentView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var openThai = OpenThaiStreamingService.shared
    @ObservedObject var coordinator = WipaCoordinator.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                WipaLogoView(size: 32)
                    .shadow(color: WipaTheme.prismCobalt.opacity(0.20), radius: 3, y: 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Wipa • วิภา")
                        .font(.system(size: 14.5, weight: .semibold))
                        .kerning(-0.2)
                        .foregroundStyle(WipaTheme.textPrimary)
                    Text("Voice Intelligence")
                        .font(.system(size: 11))
                        .foregroundStyle(WipaTheme.textSecondary)
                }
                Spacer()
                WipaPillBadge(
                    text: AIService.shared.effectiveProvider(settings: store.settings).shortName,
                    ink: WipaTheme.dictationInk,
                    tint: WipaTheme.dictationSoft
                )
            }

            Divider()

            let isDictating = recorder.activeMode == .dictation || openThai.isStreaming
            Button {
                Task { await coordinator.toggleDictationRecording() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isDictating ? "stop.circle.fill" : "mic.fill")
                        .foregroundStyle(isDictating ? WipaTheme.statusRecording : WipaTheme.dictationInk)
                        .frame(width: 18)
                    Text(isDictating ? L10n.t("หยุดและพิมพ์ข้อความ", "Stop & Paste Text") : L10n.t("พิมพ์เสียงทันที", "Quick Dictate"))
                        .foregroundStyle(WipaTheme.textPrimary)
                    Spacer()
                    Text(store.settings.dictationHotkey.symbolLabel)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(WipaTheme.textTertiary)
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Task { await coordinator.toggleAgentVoiceRecording() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: recorder.activeMode == .agentCommand ? "stop.circle.fill" : "cpu.fill")
                        .foregroundStyle(recorder.activeMode == .agentCommand ? WipaTheme.statusRecording : WipaTheme.agentIcon)
                        .frame(width: 18)
                    Text(recorder.activeMode == .agentCommand ? L10n.t("ส่งคำสั่งให้ผู้ช่วยวิภา", "Send to Wipa Assistant") : L10n.t("สั่งงานผู้ช่วยวิภา", "Wipa Assistant"))
                        .foregroundStyle(WipaTheme.textPrimary)
                    Spacer()
                    Text(store.settings.agentHotkey.symbolLabel)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(WipaTheme.textTertiary)
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.selectedSection = .meetings
                openMainWindow()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "record.circle")
                        .foregroundStyle(WipaTheme.meetingsInk)
                        .frame(width: 18)
                    Text(L10n.t("บันทึกเสียงและสรุปประชุม", "Voice Notes & Meetings"))
                        .foregroundStyle(WipaTheme.textPrimary)
                    Spacer()
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let latest = store.dictations.first {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("ข้อความล่าสุด", "Latest Dictation"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(WipaTheme.textSecondary)
                        Spacer()
                        Button(L10n.t("คัดลอก", "Copy")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(latest.polishedText, forType: .string)
                        }
                        .font(.system(size: 11, weight: .medium))
                        .buttonStyle(.link)
                    }
                    Text(latest.polishedText)
                        .font(.system(size: 12.5))
                        .lineSpacing(4)
                        .lineLimit(3)
                        .foregroundStyle(WipaTheme.textPrimary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WipaTheme.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            Divider()

            HStack {
                Button(L10n.t("เปิดหน้าต่างหลัก", "Open Wipa")) {
                    openMainWindow()
                }
                .buttonStyle(.borderedProminent)
                .tint(WipaTheme.prismCobalt)
                .controlSize(.small)

                Spacer()

                Button(L10n.t("ออกจากแอป", "Quit")) {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 312)
        .background(
            ZStack {
                VisualEffectBlur(material: .popover, blendingMode: .behindWindow)
                WipaTheme.windowCanvasTint(for: store.settings.glassFinish)
            }
        )
    }

    private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if !FloatingMeetingBarController.shared.restoreHiddenMainWindowIfNeeded() {
            openWindow(id: "main")
        }
    }
}

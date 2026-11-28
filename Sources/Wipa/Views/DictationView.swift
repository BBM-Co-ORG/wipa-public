import SwiftUI
import AppKit

struct DictationView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var openThai = OpenThaiStreamingService.shared
    @ObservedObject var coordinator = WipaCoordinator.shared
    @ObservedObject var hotkeys = HotkeyAndPasteService.shared

    @State private var expandedRawIDs: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let configIssue = AIService.shared.configurationIssue(settings: store.settings) {
                        configWarningBanner(message: configIssue)
                    }

                    if let hkWarning = hotkeys.hotkeyWarningMessage {
                        configWarningBanner(message: hkWarning)
                    }

                    heroDictationCard

                    if !hotkeys.isAccessibilityTrusted && store.settings.autoPasteEnabled {
                        accessibilityBanner
                    }

                    historySection
                }
                .padding(24)
            }
        }
        .background(Color.clear)
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("พิมพ์เสียงทันที")
                        .font(.system(size: 22, weight: .semibold))
                        .kerning(-0.35)
                        .foregroundStyle(WipaTheme.textPrimary)
                    Text("กด \(store.settings.dictationHotkey.symbolLabel) จากแอปใดก็ได้บน macOS พูดอย่างเป็นธรรมชาติแล้วให้วิภาเกลาคำพิมพ์ลงช่องอัตโนมัติ")
                        .font(.system(size: 12.5))
                        .foregroundStyle(WipaTheme.textSecondary)
                }
                .layoutPriority(1)

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Picker("สไตล์", selection: $store.settings.dictationStyle) {
                        ForEach(DictationStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 185)

                    Picker("ภาษา", selection: $store.settings.language) {
                        ForEach(SpeechLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 155)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color.clear)
    }

    private var heroDictationCard: some View {
        let isDictating = (recorder.isRecording && recorder.activeMode == .dictation) || openThai.isStreaming

        return VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 18) {
                WipaPrismOrbButton(isRecording: isDictating, size: 68) {
                    Task { await coordinator.toggleDictationRecording() }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(isDictating ? "กำลังฟัง..." : "พร้อมพิมพ์เสียง")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(WipaTheme.textPrimary)
                        if coordinator.isBusy {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                        WipaPillBadge(
                            text: store.settings.dictationHotkey.symbolLabel,
                            icon: "command",
                            ink: WipaTheme.dictationInk,
                            tint: WipaTheme.dictationSoft
                        )
                    }

                    Text(isDictating
                         ? "พูดได้ตามธรรมชาติทั้งไทยและอังกฤษ กดปุ่มหยุดหรือ \(store.settings.dictationHotkey.symbolLabel) อีกครั้งเพื่อเกลาคำและพิมพ์ลงแอป"
                         : "AI จะตัดคำฟุ่มเฟือย แก้ประโยคที่พูดเปลี่ยนใจ และใช้คำศัพท์ของคุณ (\(store.dictionary.filter(\.isEnabled).count) คำ)")
                        .font(.system(size: 13.5))
                        .lineSpacing(4)
                        .foregroundStyle(WipaTheme.textSecondary)

                    if isDictating {
                        WaveformStrip(samples: recorder.waveformSamples, tint: WipaTheme.prismCyan)
                            .frame(height: 30)
                            .padding(.top, 4)
                        if openThai.isStreaming {
                            Text(openThai.liveTranscript.isEmpty ? "กำลังสตรีมเสียงสดไปยัง OpenThai 2.0 ASR..." : "สด: \(openThai.liveTranscript)")
                                .wipaReadingBody()
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(WipaTheme.dictationSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }

            HStack {
                Toggle("พิมพ์ลงแอปที่เปิดอยู่อัตโนมัติ (Auto-Paste ⌘V)", isOn: $store.settings.autoPasteEnabled)
                Spacer()
                Toggle("แสดงแถบลอยขณะอัดเสียง (Floating HUD)", isOn: $store.settings.showFloatingHUD)
            }
            .font(.system(size: 12))
            .foregroundStyle(WipaTheme.textSecondary)
            .padding(.top, 4)
        }
        .wipaCard(
            cornerRadius: 18,
            padding: 20,
            role: .hero,
            highlightBorder: isDictating ? WipaTheme.dictationInk.opacity(0.65) : nil
        )
    }

    private func configWarningBanner(message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(WipaTheme.statusRecording)
            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(WipaTheme.textPrimary)
                .lineSpacing(3)
            Spacer()
            Button("ไปหน้าตั้งค่า") {
                store.selectedSection = .settings
            }
            .buttonStyle(.borderedProminent)
            .tint(WipaTheme.statusRecording)
            .controlSize(.small)
        }
        .padding(14)
        .background(WipaTheme.statusRecordingSoft)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(WipaTheme.statusRecording.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(WipaTheme.agentIcon)
            VStack(alignment: .leading, spacing: 2) {
                Text("ยังไม่ได้เปิดสิทธิ์ Accessibility สำหรับ Auto-Paste")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(WipaTheme.agentInk)
                Text("ตอนนี้ข้อความจะถูกคัดลอกลงคลิปบอร์ดให้แทน หากต้องการให้กด ⌘V พิมพ์ลงทุกแอปอัตโนมัติ ให้เปิดสิทธิ์ใน System Settings")
                    .font(.system(size: 12))
                    .foregroundStyle(WipaTheme.textSecondary)
            }
            Spacer()
            Button("เปิดการตั้งค่าสิทธิ์") {
                hotkeys.requestAccessibilityPermission()
                hotkeys.openAccessibilitySettings()
            }
            .buttonStyle(.borderedProminent)
            .tint(WipaTheme.prismCobalt)
            .controlSize(.small)
        }
        .padding(14)
        .background(WipaTheme.agentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ประวัติการพิมพ์ด้วยเสียง (\(store.dictations.count))")
                    .font(.headline)
                Spacer()
                if !store.dictations.isEmpty {
                    Button("ล้างประวัติ") {
                        store.dictations.removeAll()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            if store.dictations.isEmpty {
                ContentUnavailableView(
                    "ยังไม่มีประวัติการพิมพ์ด้วยเสียง",
                    systemImage: "waveform.and.mic",
                    description: Text("ลองกดปุ่มไมค์ด้านบน หรือกด ⌥Space จากแอปใดก็ได้เพื่อเริ่มพูด")
                )
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(store.dictations) { item in
                        dictationCard(item)
                    }
                }
            }
        }
    }

    private func dictationCard(_ item: DictationEntry) -> some View {
        let isExpanded = expandedRawIDs.contains(item.id)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                WipaPillBadge(
                    text: item.style.displayName,
                    icon: "sparkles",
                    ink: WipaTheme.dictationInk,
                    tint: WipaTheme.dictationSoft
                )
                Text(item.providerUsed.shortName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(WipaTheme.textSecondary)
                if item.pastedAutomatically {
                    WipaPillBadge(
                        text: "พิมพ์อัตโนมัติแล้ว",
                        ink: WipaTheme.statusReady,
                        tint: WipaTheme.statusReadySoft
                    )
                }
                Spacer()
                Text(item.createdAt, style: .time)
                    .font(.system(size: 11.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(WipaTheme.textTertiary)
            }

            Text(item.polishedText)
                .wipaReadingBody()
                .textSelection(.enabled)

            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    Text("เสียงดิบก่อนเกลาคำ")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(WipaTheme.textTertiary)
                    Text(item.rawText)
                        .font(.system(size: 13))
                        .lineSpacing(5)
                        .foregroundStyle(WipaTheme.textSecondary)
                        .textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WipaTheme.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 10) {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.polishedText, forType: .string)
                } label: {
                    Label("คัดลอก", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    if isExpanded {
                        expandedRawIDs.remove(item.id)
                    } else {
                        expandedRawIDs.insert(item.id)
                    }
                } label: {
                    Label(isExpanded ? "ซ่อนเสียงดิบ" : "ดูเทียบเสียงดิบ", systemImage: "text.magnifyingglass")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    store.selectedSection = .agent
                    Task { await coordinator.runAgentCommand(item.polishedText) }
                } label: {
                    Label("ส่งให้ผู้ช่วยวิภา", systemImage: "cpu")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button(role: .destructive) {
                    store.dictations.removeAll { $0.id == item.id }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
        .wipaCard(cornerRadius: 14, padding: 18)
    }
}

struct WaveformStrip: View {
    let samples: [Float]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, value in
                    Capsule()
                        .fill(tint.gradient)
                        .frame(
                            width: max(3, (geo.size.width / CGFloat(max(samples.count, 1))) - 3),
                            height: max(4, CGFloat(value) * geo.size.height)
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

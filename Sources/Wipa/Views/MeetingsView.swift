import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MeetingsView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var systemCapture = SystemMeetingCaptureService.shared
    @ObservedObject var slideOCR = SlideOCRService.shared
    @ObservedObject var coordinator = WipaCoordinator.shared

    @State private var selectedAudioSource: MeetingAudioSource = .micAndSystem
    @State private var searchQuery: String = ""
    @State private var detailTab: MeetingDetailTab = .summary
    @State private var askInput: String = ""
    @State private var showCancelRecordingConfirm: Bool = false
    @State private var speakerToRename: String? = nil
    @State private var speakerRenameDraft: String = ""

    enum MeetingDetailTab: String, CaseIterable, Identifiable {
        case summary = "summary"
        case transcript = "transcript"
        case slides = "slides"
        case mindMap = "mind_map"
        case ask = "ask"
        var id: String { rawValue }

        var title: String {
            switch self {
            case .summary: return L10n.t("สรุป & Action", "Summary & Actions")
            case .transcript: return L10n.t("ถอดเทป", "Transcript")
            case .slides: return L10n.t("สไลด์", "Slides")
            case .mindMap: return "Mind Map"
            case .ask: return "Ask Wipa"
            }
        }
    }

    private var filteredMeetings: [MeetingRecording] {
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return store.meetings
        }
        return store.meetings.filter { m in
            m.title.localizedCaseInsensitiveContains(searchQuery) ||
            m.fullTranscriptText.localizedCaseInsensitiveContains(searchQuery) ||
            (m.summary?.overview.localizedCaseInsensitiveContains(searchQuery) ?? false) ||
            m.slides.contains { $0.ocrText.localizedCaseInsensitiveContains(searchQuery) || $0.caption.localizedCaseInsensitiveContains(searchQuery) }
        }
    }

    private var selectedMeeting: MeetingRecording? {
        store.meetings.first { $0.id == store.selectedMeetingID }
    }

    var body: some View {
        HSplitView {
            leftListColumn
                .frame(minWidth: 300, idealWidth: 330, maxWidth: 390)

            rightDetailColumn
                .frame(minWidth: 440, maxWidth: .infinity)
        }
    }

    // MARK: - Left Column (Recorder + List)

    private var leftListColumn: some View {
        VStack(spacing: 0) {
            recorderPanel
            Divider()

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(WipaTheme.textTertiary)
                TextField("ค้นหาในบันทึกและคำถอดเทป...", text: $searchQuery)
                    .textFieldStyle(.plain)
            }
            .padding(10)
            .background(WipaTheme.subtle)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            if filteredMeetings.isEmpty {
                ContentUnavailableView(
                    "ยังไม่มีบันทึกการประชุม",
                    systemImage: "mic.badge.plus",
                    description: Text("เริ่มอัดเสียงหรือนำเข้าไฟล์ .m4a / .mp3 / .wav")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredMeetings) { meeting in
                            meetingRowCard(meeting)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func meetingRowCard(_ meeting: MeetingRecording) -> some View {
        let isSelected = store.selectedMeetingID == meeting.id
        return Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                store.selectedMeetingID = meeting.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(meeting.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(WipaTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    if meeting.isProcessing {
                        ProgressView().controlSize(.mini)
                    }
                }
                HStack(spacing: 6) {
                    Text(meeting.createdAt, style: .date)
                    if meeting.durationSeconds > 0 {
                        Text("• \(formatDuration(meeting.durationSeconds))")
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(WipaTheme.textSecondary)

                HStack(spacing: 5) {
                    if meeting.audioSource == .micAndSystem {
                        WipaPillBadge(text: "ไมค์+ในเครื่อง", ink: WipaTheme.dictationInk, tint: WipaTheme.dictationSoft)
                    } else if meeting.audioSource == .systemOnly {
                        WipaPillBadge(text: "เสียงในเครื่อง", ink: WipaTheme.aiInk, tint: WipaTheme.aiSoft)
                    }
                    if !meeting.slides.isEmpty {
                        WipaPillBadge(text: "\(meeting.slides.count) สไลด์", ink: WipaTheme.meetingsInk, tint: WipaTheme.meetingsSoft)
                    }
                    if let count = meeting.summary?.actionItems.count, count > 0 {
                        WipaPillBadge(text: "\(count) งาน", ink: WipaTheme.agentInk, tint: WipaTheme.agentSoft)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [WipaTheme.prismCyan.opacity(0.18), WipaTheme.prismCobalt.opacity(0.16)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WipaTheme.dictationInk.opacity(0.36), lineWidth: 1.1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(WipaTheme.cardSurfaceTint(for: store.settings.glassFinish, isHero: false))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(WipaTheme.borderHairline, lineWidth: 1)
                            )
                    }
                }
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("ลบรายการ", role: .destructive) {
                store.deleteMeeting(meeting)
            }
        }
    }

    private var recorderPanel: some View {
        let isMeetingRecording = coordinator.isMeetingRecordingActive

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("บันทึกเสียง & สรุป", "Record & Summarize"))
                    .font(.headline)
                Spacer()
                if isMeetingRecording {
                    Button {
                        FloatingMeetingBarController.shared.show(minimizeMainWindow: true)
                    } label: {
                        Label(L10n.t("ย่อเป็นแถบลอย", "Mini-Bar"), systemImage: "pip.enter")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .tint(WipaTheme.dictationInk)
                    .controlSize(.small)
                    .help(L10n.t("ซ่อนหน้าต่าง Wipa ใหญ่ เหลือแถบลอยเล็กๆ เพื่อมองเห็นสไลด์เต็มจอ", "Collapse Wipa into floating mini-bar"))
                } else {
                    Button {
                        importAudioFile()
                    } label: {
                        Label(L10n.t("นำเข้าไฟล์", "Import"), systemImage: "square.and.arrow.down")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            TextField(L10n.t("ชื่อการประชุม / บันทึกเสียง (ไม่ใส่ก็ได้)", "Meeting / Note Title (optional)"), text: $coordinator.draftMeetingTitle)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("แหล่งเสียง", "Audio Source"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(WipaTheme.textSecondary)
                Picker(L10n.t("แหล่งเสียง", "Audio Source"), selection: $selectedAudioSource) {
                    Text(L10n.t("ไมค์+ในเครื่อง", "Mic+System")).tag(MeetingAudioSource.micAndSystem)
                    Text(L10n.t("ในเครื่อง", "System")).tag(MeetingAudioSource.systemOnly)
                    Text(L10n.t("ไมค์", "Mic")).tag(MeetingAudioSource.micOnly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .disabled(isMeetingRecording)
            }

            Picker("เทมเพลตสรุป", selection: $coordinator.draftMeetingTemplate) {
                ForEach(SummaryTemplate.allCases) { tpl in
                    Text(tpl.displayName).tag(tpl)
                }
            }
            .labelsHidden()

            if selectedAudioSource != .micOnly && !systemCapture.isScreenCaptureAuthorized && !isMeetingRecording {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.dashed.badge.record")
                        .foregroundStyle(WipaTheme.agentIcon)
                    Text("ต้องเปิดสิทธิ์ Screen & System Audio เพื่ออัดเสียงในเครื่องและเก็บสไลด์")
                        .font(.caption2)
                        .foregroundStyle(WipaTheme.textSecondary)
                    Spacer()
                    Button("เปิดสิทธิ์") {
                        systemCapture.requestScreenCapturePermission()
                        systemCapture.openScreenCaptureSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(8)
                .background(WipaTheme.agentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if isMeetingRecording {
                WaveformStrip(samples: coordinator.activeMeetingWaveform, tint: WipaTheme.meetingsInk)
                    .frame(height: 28)

                HStack {
                    Text(formatDuration(coordinator.activeMeetingElapsedTime))
                        .font(.system(size: 20, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(WipaTheme.statusRecording)
                    if selectedAudioSource == .systemOnly {
                        WipaPillBadge(
                            text: "เสียงในเครื่อง",
                            icon: "speaker.wave.2.fill",
                            ink: WipaTheme.aiInk,
                            tint: WipaTheme.aiSoft
                        )
                    } else if systemCapture.isCapturingSystemAudio {
                        WipaPillBadge(
                            text: "ไมค์+ในเครื่อง",
                            icon: "waveform.badge.mic",
                            ink: WipaTheme.dictationInk,
                            tint: WipaTheme.dictationSoft
                        )
                    }
                    Spacer()
                    Text("ไฮไลต์: \(coordinator.activeMeetingHighlightCount) • สไลด์: \(systemCapture.capturedSlides.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(WipaTheme.textSecondary)
                }

                HStack(spacing: 6) {
                    Button {
                        coordinator.toggleMeetingPause()
                    } label: {
                        Label(coordinator.isMeetingPaused ? "ต่อ" : "พัก", systemImage: coordinator.isMeetingPaused ? "play.fill" : "pause.fill")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        coordinator.addMeetingHighlight()
                    } label: {
                        Label("ไฮไลต์", systemImage: "star.fill")
                    }
                    .buttonStyle(.bordered)
                    .tint(.yellow)
                    .controlSize(.small)

                    Button {
                        Task { await coordinator.captureMeetingSlide() }
                    } label: {
                        Label("เก็บสไลด์", systemImage: store.settings.slideCaptureMode.icon)
                    }
                    .buttonStyle(.bordered)
                    .tint(.purple)
                    .controlSize(.small)
                    .disabled(systemCapture.isCapturingSlide)
                    .help("เก็บสไลด์ (\(store.settings.slideCaptureMode.displayName)) • กด \(store.settings.slideCaptureHotkey.symbolLabel) ได้จากทุกแอป")

                    Menu {
                        Section("โหมดเก็บสไลด์ (\(store.settings.slideCaptureHotkey.symbolLabel))") {
                            ForEach(SlideCaptureMode.allCases) { mode in
                                Button {
                                    store.settings.slideCaptureMode = mode
                                    if mode == .selectedWindow {
                                        Task { await systemCapture.refreshAvailableWindows() }
                                    }
                                } label: {
                                    if store.settings.slideCaptureMode == mode {
                                        Label(mode.displayName, systemImage: "checkmark")
                                    } else {
                                        Label(mode.displayName, systemImage: mode.icon)
                                    }
                                }
                            }
                        }

                        Divider()

                        Menu("เลือกหน้าต่างเป้าหมาย") {
                            Button("รีเฟรชรายการหน้าต่าง") {
                                Task { await systemCapture.refreshAvailableWindows() }
                            }
                            Divider()
                            if systemCapture.availableWindows.isEmpty {
                                Text("ไม่พบหน้าต่างอื่น (กดรีเฟรช)")
                            } else {
                                ForEach(systemCapture.availableWindows) { win in
                                    Button {
                                        systemCapture.selectWindow(win)
                                        store.settings.slideCaptureMode = .selectedWindow
                                    } label: {
                                        if systemCapture.selectedWindowID == win.id {
                                            Label(win.displayLabel, systemImage: "checkmark")
                                        } else {
                                            Text(win.displayLabel)
                                        }
                                    }
                                }
                            }
                        }

                        Divider()

                        Button {
                            Task { await coordinator.captureMeetingSlide(overrideMode: .cropRegion) }
                        } label: {
                            Label("ลากครอบสไลด์ทันที", systemImage: "crop")
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)
                    .frame(width: 26)
                    .help("เลือกวิธีเก็บสไลด์")
                }

                // Active slide mode hint + Live captured slides thumbnail strip
                HStack(spacing: 4) {
                    Image(systemName: store.settings.slideCaptureMode.icon)
                        .font(.system(size: 10))
                        .foregroundStyle(WipaTheme.aiInk)
                    Text(activeSlideModeSummary)
                        .font(.system(size: 10.5))
                        .foregroundStyle(WipaTheme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    Text(store.settings.slideCaptureHotkey.symbolLabel)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(WipaTheme.textTertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(WipaTheme.subtle)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                if !systemCapture.capturedSlides.isEmpty {
                    liveCapturedSlidesStrip
                }

                HStack(spacing: 8) {
                    Button(role: .destructive) {
                        showCancelRecordingConfirm = true
                    } label: {
                        Label("ยกเลิก", systemImage: "xmark")
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("ยกเลิกการอัดเสียงนี้โดยไม่บันทึก")

                    Button {
                        let title = coordinator.draftMeetingTitle
                        let template = coordinator.draftMeetingTemplate
                        coordinator.draftMeetingTitle = ""
                        Task { await coordinator.finishMeetingRecording(title: title, template: template) }
                    } label: {
                        HStack {
                            Image(systemName: "stop.circle.fill")
                            Text("หยุดอัด & สรุป")
                                .bold()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(WipaTheme.statusRecording)
                    .controlSize(.small)
                }
                .alert("ยกเลิกการอัดเสียงนี้?", isPresented: $showCancelRecordingConfirm) {
                    Button("อัดต่อ", role: .cancel) {}
                    Button("ยืนยันยกเลิก (ไม่บันทึก)", role: .destructive) {
                        Task { await coordinator.cancelMeetingRecording() }
                    }
                } message: {
                    let elapsed = formatDuration(coordinator.activeMeetingElapsedTime)
                    let slides = systemCapture.capturedSlides.count
                    Text(slides > 0
                         ? "เสียงที่อัดไป \(elapsed) และสไลด์ \(slides) ภาพจะถูกลบทิ้งทันทีโดยไม่สรุปผล"
                         : "เสียงที่อัดไป \(elapsed) จะถูกลบทิ้งทันทีโดยไม่บันทึกหรือสรุปผล")
                }
            } else {
                Toggle(isOn: $store.settings.autoMinimizeOnMeetingRecord) {
                    Text("ย่อเป็นแถบลอยอัตโนมัติตอนเริ่มอัด (เก็บสไลด์กด \(store.settings.slideCaptureHotkey.symbolLabel))")
                        .font(.system(size: 11))
                        .foregroundStyle(WipaTheme.textSecondary)
                }
                .toggleStyle(.checkbox)

                Button {
                    Task { await coordinator.startMeetingRecording(source: selectedAudioSource) }
                } label: {
                    HStack {
                        Image(systemName: recordButtonIcon)
                        Text(recordButtonTitle)
                            .bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(WipaTheme.statusRecording)
                .disabled(recorder.isRecording || systemCapture.isCapturingSystemAudio)
            }
        }
        .wipaCard(cornerRadius: 16, padding: 14, role: .hero)
        .padding(12)
    }

    private var activeSlideModeSummary: String {
        switch store.settings.slideCaptureMode {
        case .fullScreen:
            return "เก็บสไลด์: ทั้งหน้าจอ (ซ่อน Wipa)"
        case .selectedWindow:
            return systemCapture.selectedWindowLabel.isEmpty
                ? "เก็บสไลด์: เฉพาะหน้าต่าง (อัตโนมัติ)"
                : "หน้าต่าง: \(systemCapture.selectedWindowLabel)"
        case .cropRegion:
            return "เก็บสไลด์: ลากครอบกรอบเอง"
        }
    }

    private var liveCapturedSlidesStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(systemCapture.capturedSlides) { slide in
                    let imgURL = store.slideURL(for: slide.imageFileName)
                    ZStack(alignment: .topTrailing) {
                        ZStack(alignment: .bottomLeading) {
                            if let nsImg = NSImage(contentsOf: imgURL) {
                                Image(nsImage: nsImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 92, height: 56)
                                    .clipped()
                            } else {
                                Rectangle()
                                    .fill(WipaTheme.subtle)
                                    .frame(width: 92, height: 56)
                                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
                            }

                            Text(formatDuration(slide.timestamp))
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(Color.black.opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .padding(3)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(WipaTheme.borderHairline, lineWidth: 1)
                        )
                        .onTapGesture {
                            NSWorkspace.shared.open(imgURL)
                        }
                        .help("\(slide.caption) — คลิกเพื่อดูภาพเต็ม")

                        Button {
                            systemCapture.removeCapturedSlide(slide, store: store)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.white, Color.black.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                        .offset(x: 4, y: -4)
                        .help("ลบสไลด์นี้")
                    }
                    .padding(.top, 4)
                    .padding(.trailing, 4)
                }
            }
        }
    }

    private var recordButtonIcon: String {
        switch selectedAudioSource {
        case .micAndSystem: return "waveform.badge.plus"
        case .systemOnly: return "speaker.wave.2.circle.fill"
        case .micOnly: return "record.circle.fill"
        }
    }

    private var recordButtonTitle: String {
        switch selectedAudioSource {
        case .micAndSystem: return L10n.t("เริ่มอัดเสียง (ไมค์ + ในเครื่อง)", "Start Recording (Mic + System)")
        case .systemOnly: return L10n.t("เริ่มอัดเสียง (ในเครื่องเท่านั้น)", "Start Recording (System Only)")
        case .micOnly: return L10n.t("เริ่มอัดเสียง (ไมค์เท่านั้น)", "Start Recording (Mic Only)")
        }
    }

    // MARK: - Right Column (Detail Workspace)

    @ViewBuilder
    private var rightDetailColumn: some View {
        if let meeting = selectedMeeting {
            VStack(spacing: 0) {
                meetingHeader(meeting)
                Divider()

                Picker("", selection: $detailTab) {
                    ForEach(MeetingDetailTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

                Divider()

                if meeting.isProcessing {
                    VStack(spacing: 14) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("กำลังถอดเสียง แยกผู้พูด สร้างสรุปและ Mind Map...")
                            .font(.headline)
                        Text("โหมด AI: \(AIService.shared.effectiveProvider(settings: store.settings).displayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    switch detailTab {
                    case .summary:
                        summaryTabView(meeting)
                    case .transcript:
                        transcriptTabView(meeting)
                    case .slides:
                        slidesTabView(meeting)
                    case .mindMap:
                        mindMapTabView(meeting)
                    case .ask:
                        askWipaTabView(meeting)
                    }
                }
            }
        } else {
            ContentUnavailableView(
                "เลือกบันทึกการประชุม",
                systemImage: "doc.text.magnifyingglass",
                description: Text("อัดเสียงการประชุมใหม่หรือนำเข้าไฟล์เสียงด้านซ้าย เพื่อถอดเทป สรุป Action Items สร้าง Mind Map และถาม-ตอบด้วย Ask Wipa")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func meetingHeader(_ meeting: MeetingRecording) -> some View {
        let audioURL = store.audioURL(for: meeting.audioFileName)
        let isThisPlaying = recorder.isPlaying && recorder.playingURL == audioURL

        return HStack(spacing: 14) {
            Button {
                recorder.togglePlayback(url: audioURL)
            } label: {
                Image(systemName: isThisPlaying ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.pink)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(meeting.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(WipaTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(meeting.createdAt, format: .dateTime.day().month().year().hour().minute())
                    Text("• \(meeting.audioSource.shortName)")
                    if isThisPlaying && recorder.playbackDuration > 0 {
                        Text("• \(formatDuration(recorder.playbackCurrentTime)) / \(formatDuration(recorder.playbackDuration))")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WipaTheme.meetingsInk)
                    } else if let tpl = meeting.summary?.templateUsed {
                        Text("• \(tpl.displayName)")
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(WipaTheme.textSecondary)
                .lineLimit(1)

                if isThisPlaying && recorder.playbackDuration > 0 {
                    Slider(
                        value: Binding(
                            get: { recorder.playbackProgress },
                            set: { recorder.seekPlayback(toFraction: $0) }
                        ),
                        in: 0...1
                    )
                    .controlSize(.mini)
                    .tint(WipaTheme.meetingsInk)
                    .frame(maxWidth: 240)
                }
            }
            .layoutPriority(1)

            Spacer()

            Menu {
                Button {
                    let chatText = MeetingExportService.shared.formatForChat(meeting)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(chatText, forType: .string)
                    store.lastStatusBanner = "คัดลอกสรุปสำหรับ LINE / Slack แล้ว"
                } label: {
                    Label("คัดลอกสรุปสำหรับ LINE / Slack", systemImage: "bubble.left.and.bubble.right")
                }

                Button {
                    let md = MeetingExportService.shared.formatMarkdown(meeting)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(md, forType: .string)
                    store.lastStatusBanner = "คัดลอก Markdown ฉบับเต็มแล้ว"
                } label: {
                    Label("คัดลอก Markdown ฉบับเต็ม", systemImage: "doc.on.doc")
                }

                Divider()

                Button {
                    do {
                        let url = try MeetingExportService.shared.exportMarkdownToNotesFolder(meeting, store: store)
                        store.lastStatusBanner = "บันทึกไฟล์ \(url.lastPathComponent) แล้ว"
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } catch {
                        coordinator.errorMessage = "ส่งออกไฟล์ Markdown ไม่สำเร็จ: \(error.localizedDescription)"
                    }
                } label: {
                    Label("บันทึกเป็นไฟล์ Markdown (.md + สไลด์)", systemImage: "square.and.arrow.up")
                }

                Button {
                    MeetingExportService.shared.draftFollowUpEmail(meeting, store: store)
                } label: {
                    Label("สร้างร่างอีเมล Follow-up (Apple Mail)", systemImage: "envelope")
                }
            } label: {
                Label("ส่งออก", systemImage: "square.and.arrow.up")
            }
            .controlSize(.small)
            .help("คัดลอกสรุป / ส่งออก Markdown / สร้างร่างอีเมล Follow-up")

            Menu("สรุปใหม่") {
                ForEach(SummaryTemplate.allCases) { tpl in
                    Button(tpl.displayName) {
                        Task { await coordinator.processMeeting(meetingID: meeting.id, template: tpl) }
                    }
                }
            }
            .controlSize(.small)
            .help("สรุปการประชุมใหม่ด้วยเทมเพลตอื่น")

            Button(role: .destructive) {
                store.deleteMeeting(meeting)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func summaryTabView(_ meeting: MeetingRecording) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let summary = meeting.summary {
                    sectionCard(title: "สรุปภาพรวม", icon: "text.alignleft", tint: WipaTheme.dictationInk) {
                        Text(summary.overview)
                            .wipaReadingBody()
                            .textSelection(.enabled)
                    }

                    if !summary.keyPoints.isEmpty {
                        sectionCard(title: "ประเด็นสำคัญ (Key Takeaways)", icon: "star.fill", tint: WipaTheme.agentInk) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(summary.keyPoints, id: \.self) { point in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("•").bold().foregroundStyle(WipaTheme.agentIcon)
                                        Text(point)
                                            .wipaReadingBody()
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                        }
                    }

                    if !summary.decisions.isEmpty {
                        sectionCard(title: "ข้อสรุป / การตัดสินใจ", icon: "checkmark.seal.fill", tint: WipaTheme.statusReady) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(summary.decisions, id: \.self) { decision in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "checkmark.circle")
                                            .foregroundStyle(WipaTheme.statusReady)
                                            .padding(.top, 3)
                                        Text(decision)
                                            .wipaReadingBody()
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                        }
                    }

                    sectionCard(title: "Action Items (\(summary.actionItems.count))", icon: "checklist", tint: WipaTheme.agentInk) {
                        if summary.actionItems.isEmpty {
                            Text("ไม่พบรายการ Action Items ในบันทึกนี้")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                if summary.actionItems.count > 1 {
                                    HStack {
                                        Spacer()
                                        Button {
                                            for item in summary.actionItems {
                                                store.addTaskFromActionItem(item, meetingTitle: meeting.title)
                                            }
                                            store.lastStatusBanner = "ส่งงานทั้งหมด \(summary.actionItems.count) รายการไปที่ผู้ช่วยวิภาแล้ว"
                                        } label: {
                                            Label("ส่งทั้งหมด (\(summary.actionItems.count) งาน) ไปผู้ช่วยวิภา", systemImage: "tray.and.arrow.down.fill")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                                ForEach(summary.actionItems) { item in
                                    HStack(alignment: .center, spacing: 10) {
                                        Image(systemName: item.isCompleted ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(item.isCompleted ? .green : .secondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.body)
                                            if !item.owner.isEmpty || !item.dueDate.isEmpty {
                                                Text([item.owner, item.dueDate].filter { !$0.isEmpty }.joined(separator: " • "))
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            store.addTaskFromActionItem(item, meetingTitle: meeting.title)
                                        } label: {
                                            Label("ส่งไป AI Agent", systemImage: "arrow.right.circle.fill")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                    .padding(10)
                                    .background(Color.secondary.opacity(0.07))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                } else {
                    Text("ยังไม่มีข้อมูลสรุป กดปุ่ม \"สรุปใหม่ด้วยเทมเพลต\" ด้านบนเพื่อประมวลผล")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
    }

    private func transcriptTabView(_ meeting: MeetingRecording) -> some View {
        let audioURL = store.audioURL(for: meeting.audioFileName)
        let uniqueSpeakers: [String] = {
            var seen = Set<String>()
            return meeting.transcript.map(\.speaker).filter { !$0.isEmpty && seen.insert($0).inserted }
        }()

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("คำถอดเสียง (\(meeting.transcript.count) ช่วง)")
                        .font(.headline)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(meeting.fullTranscriptText, forType: .string)
                    } label: {
                        Label("คัดลอกทั้งหมด", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if !uniqueSpeakers.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("ผู้พูด (คลิกเพื่อเปลี่ยนชื่อทั้งเทป):")
                                .font(.caption2)
                                .foregroundStyle(WipaTheme.textTertiary)
                            ForEach(uniqueSpeakers, id: \.self) { speaker in
                                Button {
                                    speakerToRename = speaker
                                    speakerRenameDraft = speaker
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 10))
                                        Text(speaker)
                                            .font(.system(size: 11, weight: .semibold))
                                        Image(systemName: "pencil")
                                            .font(.system(size: 9))
                                            .opacity(0.75)
                                    }
                                    .foregroundStyle(WipaTheme.meetingsInk)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(WipaTheme.meetingsSoft)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .help("คลิกเพื่อตั้งชื่อจริงให้ \"\(speaker)\" ทั้งการประชุม")
                            }
                        }
                    }
                }

                if meeting.transcript.isEmpty {
                    Text(meeting.fullTranscriptText.isEmpty ? "ไม่มีข้อความถอดเสียง" : meeting.fullTranscriptText)
                        .textSelection(.enabled)
                } else {
                    ForEach(meeting.transcript) { seg in
                        let seekSeconds = parseTimestampSeconds(seg.timestamp)
                        HStack(alignment: .top, spacing: 14) {
                            Button {
                                recorder.playAndSeek(url: audioURL, to: seekSeconds)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 8))
                                    Text(seg.timestamp)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(WipaTheme.dictationInk)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(WipaTheme.dictationSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .frame(width: 62, alignment: .leading)
                            .padding(.top, 1)
                            .help("คลิกเพื่อฟังเสียงตั้งแต่นาทีที่ \(seg.timestamp)")

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 8) {
                                    Button {
                                        speakerToRename = seg.speaker
                                        speakerRenameDraft = seg.speaker
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(seg.speaker)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(WipaTheme.meetingsInk)
                                            Image(systemName: "pencil")
                                                .font(.system(size: 9))
                                                .foregroundStyle(WipaTheme.textTertiary)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .help("คลิกเพื่อเปลี่ยนชื่อผู้พูดนี้ทั้งการประชุม")

                                    if seg.isHighlighted {
                                        WipaPillBadge(
                                            text: "Highlight",
                                            icon: "star.fill",
                                            ink: WipaTheme.agentInk,
                                            tint: WipaTheme.agentSoft
                                        )
                                    }
                                }
                                Text(seg.text)
                                    .wipaReadingBody()
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(seg.isHighlighted ? WipaTheme.agentSoft : WipaTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(WipaTheme.borderHairline, lineWidth: 1)
                        )
                    }
                }
            }
            .padding(20)
        }
        .alert("เปลี่ยนชื่อผู้พูดทั้งการประชุม", isPresented: Binding(
            get: { speakerToRename != nil },
            set: { if !$0 { speakerToRename = nil } }
        )) {
            TextField("ชื่อจริง เช่น พี่ต้น / คุณมิน", text: $speakerRenameDraft)
            Button("ยกเลิก", role: .cancel) {
                speakerToRename = nil
            }
            Button("บันทึกชื่อใหม่") {
                if let oldName = speakerToRename {
                    store.renameSpeaker(in: meeting.id, from: oldName, to: speakerRenameDraft)
                }
                speakerToRename = nil
            }
        } message: {
            Text("เปลี่ยนชื่อ \"\(speakerToRename ?? "")\" ในคำถอดเสียงและสรุปทั้งหมดของการประชุมนี้")
        }
    }

    private func slidesTabView(_ meeting: MeetingRecording) -> some View {
        ScrollView {
            if meeting.slides.isEmpty {
                ContentUnavailableView(
                    "ยังไม่มีภาพสไลด์ในบันทึกนี้",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("ระหว่างอัดเสียงประชุม กดปุ่ม \"เก็บสไลด์\" หรือกด \(store.settings.slideCaptureHotkey.symbolLabel) เพื่อบันทึกภาพสไลด์คู่กับเวลา")
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text("ภาพสไลด์ทั้งหมด (\(meeting.slides.count) ภาพ)")
                            .font(.headline)
                        Spacer()
                        Button {
                            Task { await coordinator.runSlideOCR(meetingID: meeting.id, forceReprocess: true) }
                        } label: {
                            HStack(spacing: 5) {
                                if slideOCR.isRunningOCR {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "text.viewfinder")
                                }
                                Text(slideOCR.isRunningOCR ? "กำลังอ่าน OCR..." : "อ่านข้อความสไลด์ (OCR)")
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(slideOCR.isRunningOCR)
                    }

                    let columns = [GridItem(.adaptive(minimum: 290), spacing: 16)]
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(meeting.slides) { slide in
                            let imgURL = store.slideURL(for: slide.imageFileName)
                            VStack(alignment: .leading, spacing: 8) {
                                if let nsImage = NSImage(contentsOf: imgURL) {
                                    Image(nsImage: nsImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(maxHeight: 190)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        .onTapGesture {
                                            NSWorkspace.shared.open(imgURL)
                                        }
                                }
                                HStack(spacing: 6) {
                                    Button {
                                        recorder.playAndSeek(url: store.audioURL(for: meeting.audioFileName), to: slide.timestamp)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 8.5))
                                            Text(formatDuration(slide.timestamp))
                                                .font(.caption.monospaced().bold())
                                        }
                                        .foregroundStyle(WipaTheme.aiInk)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(WipaTheme.aiSoft)
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .help("คลิกเพื่อฟังเสียงช่วงที่เปิดสไลด์นี้")
                                    if !slide.ocrEngineUsed.isEmpty {
                                        WipaPillBadge(
                                            text: slide.ocrEngineUsed,
                                            icon: "text.viewfinder",
                                            ink: WipaTheme.dictationInk,
                                            tint: WipaTheme.dictationSoft
                                        )
                                    }
                                    Spacer()
                                    Button("เปิดดูเต็มจอ") {
                                        NSWorkspace.shared.open(imgURL)
                                    }
                                    .buttonStyle(.link)
                                    .font(.caption)
                                }

                                if !slide.ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("ข้อความที่อ่านจากสไลด์ (OCR)")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundStyle(WipaTheme.textSecondary)
                                            Spacer()
                                            Button {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(slide.ocrText, forType: .string)
                                            } label: {
                                                Image(systemName: "doc.on.doc")
                                                    .font(.system(size: 10.5))
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(WipaTheme.textSecondary)
                                            .help("คัดลอกข้อความ OCR ของสไลด์นี้")
                                        }
                                        ScrollView {
                                            Text(slide.ocrText)
                                                .font(.system(size: 11.5))
                                                .lineSpacing(3)
                                                .foregroundStyle(WipaTheme.textPrimary)
                                                .textSelection(.enabled)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .frame(maxHeight: 92)
                                    }
                                    .padding(8)
                                    .background(WipaTheme.subtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                            .padding(10)
                            .background(Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(20)
            }
        }
    }

    private func mindMapTabView(_ meeting: MeetingRecording) -> some View {
        ScrollView([.horizontal, .vertical]) {
            if let root = meeting.summary?.mindMap {
                MindMapNodeView(node: root, depth: 0)
                    .padding(28)
            } else {
                Text("ยังไม่มีข้อมูล Mind Map")
                    .foregroundStyle(.secondary)
                    .padding(32)
            }
        }
    }

    private func askWipaTabView(_ meeting: MeetingRecording) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if meeting.askHistory.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ask Wipa — ถาม-ตอบจากเนื้อหาการประชุมนี้")
                                .font(.headline)
                            Text("ลองเลือกคำถามด่วนหรือพิมพ์ถามเองได้เลย:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack {
                                ForEach(["สรุปสิ่งที่ต้องทำต่อ", "มีการตัดสินใจอะไรบ้าง", "ร่างอีเมลสรุปประชุม"], id: \.self) { prompt in
                                    Button(prompt) {
                                        Task { await coordinator.askWipa(question: prompt, meetingID: meeting.id) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                        .padding(16)
                    } else {
                        ForEach(meeting.askHistory) { msg in
                            HStack {
                                if msg.role == "user" { Spacer() }
                                Text(msg.content)
                                    .textSelection(.enabled)
                                    .padding(12)
                                    .background(msg.role == "user" ? Color.accentColor.opacity(0.2) : Color(nsColor: .controlBackgroundColor))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                if msg.role != "user" { Spacer() }
                            }
                        }
                    }
                }
                .padding(20)
            }

            Divider()

            HStack(spacing: 10) {
                TextField("ถามอะไรก็ได้เกี่ยวกับการประชุมนี้...", text: $askInput)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { sendAsk(meetingID: meeting.id) }

                Button("ถาม") {
                    sendAsk(meetingID: meeting.id)
                }
                .buttonStyle(.borderedProminent)
                .disabled(askInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
        }
    }

    private func sendAsk(meetingID: UUID) {
        let q = askInput
        askInput = ""
        Task { await coordinator.askWipa(question: q, meetingID: meetingID) }
    }

    private func sectionCard<Content: View>(title: String, icon: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wipaCard(cornerRadius: 14, padding: 18)
    }

    private func importAudioFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .mpeg4Audio, .mp3, .wav]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            Task { await coordinator.importMeetingAudio(from: url, template: coordinator.draftMeetingTemplate) }
        }
    }

    private func parseTimestampSeconds(_ timestamp: String) -> TimeInterval {
        let cleaned = timestamp.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        let parts = cleaned.split(separator: ":").compactMap { Double($0) }
        if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        } else if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        }
        return 0
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct MindMapNodeView: View {
    let node: MindMapNode
    let depth: Int

    private var nodeColor: Color {
        switch depth {
        case 0: return .pink
        case 1: return .cyan
        case 2: return .orange
        default: return .purple
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            Text(node.title)
                .font(depth == 0 ? .headline : .subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(nodeColor.opacity(depth == 0 ? 0.22 : 0.13))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(nodeColor.opacity(0.7), lineWidth: 1.2)
                        )
                )
                .frame(maxWidth: 240, alignment: .leading)

            if !node.children.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(node.children) { child in
                        HStack(spacing: 10) {
                            Rectangle()
                                .fill(nodeColor.opacity(0.45))
                                .frame(width: 22, height: 1.5)
                            MindMapNodeView(node: child, depth: depth + 1)
                        }
                    }
                }
            }
        }
    }
}

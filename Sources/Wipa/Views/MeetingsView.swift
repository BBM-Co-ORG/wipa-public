import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MeetingsView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var systemCapture = SystemMeetingCaptureService.shared
    @ObservedObject var coordinator = WipaCoordinator.shared

    @State private var newMeetingTitle: String = ""
    @State private var selectedTemplate: SummaryTemplate = .meetingNotes
    @State private var selectedAudioSource: MeetingAudioSource = .micAndSystem
    @State private var searchQuery: String = ""
    @State private var detailTab: MeetingDetailTab = .summary
    @State private var askInput: String = ""

    enum MeetingDetailTab: String, CaseIterable, Identifiable {
        case summary = "สรุป & Action"
        case transcript = "ถอดเทป"
        case slides = "สไลด์"
        case mindMap = "Mind Map"
        case ask = "Ask Wipa"
        var id: String { rawValue }
    }

    private var filteredMeetings: [MeetingRecording] {
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return store.meetings
        }
        return store.meetings.filter { m in
            m.title.localizedCaseInsensitiveContains(searchQuery) ||
            m.fullTranscriptText.localizedCaseInsensitiveContains(searchQuery) ||
            (m.summary?.overview.localizedCaseInsensitiveContains(searchQuery) ?? false)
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
                List(filteredMeetings, selection: $store.selectedMeetingID) { meeting in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(meeting.title)
                                .font(.headline)
                                .lineLimit(1)
                            Spacer()
                            if meeting.isProcessing {
                                ProgressView().controlSize(.mini)
                            }
                        }
                        HStack(spacing: 8) {
                            Text(meeting.createdAt, style: .date)
                            if meeting.durationSeconds > 0 {
                                Text("• \(formatDuration(meeting.durationSeconds))")
                            }
                            if meeting.audioSource == .micAndSystem {
                                Text("• ไร้บอท")
                                    .foregroundStyle(.cyan)
                            }
                            if !meeting.slides.isEmpty {
                                Text("• \(meeting.slides.count) สไลด์")
                                    .foregroundStyle(.purple)
                            }
                            if let count = meeting.summary?.actionItems.count, count > 0 {
                                Text("• \(count) งาน")
                                    .foregroundStyle(.orange)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .tag(meeting.id)
                    .contextMenu {
                        Button("ลบรายการ", role: .destructive) {
                            store.deleteMeeting(meeting)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var recorderPanel: some View {
        let isMeetingRecording = recorder.isRecording && recorder.activeMode == .meeting

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("บันทึกเสียง & สรุป")
                    .font(.headline)
                Spacer()
                Button {
                    importAudioFile()
                } label: {
                    Label("นำเข้าไฟล์", systemImage: "square.and.arrow.down")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isMeetingRecording)
            }

            TextField("ชื่อการประชุม / บันทึกเสียง (ไม่ใส่ก็ได้)", text: $newMeetingTitle)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 5) {
                Text("แหล่งเสียง")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(WipaTheme.textSecondary)
                Picker("แหล่งเสียง", selection: $selectedAudioSource) {
                    Text("ไมค์ + ระบบ (ไร้บอท)").tag(MeetingAudioSource.micAndSystem)
                    Text("ไมค์อย่างเดียว").tag(MeetingAudioSource.micOnly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .disabled(isMeetingRecording)
            }

            Picker("เทมเพลตสรุป", selection: $selectedTemplate) {
                ForEach(SummaryTemplate.allCases) { tpl in
                    Text(tpl.displayName).tag(tpl)
                }
            }
            .labelsHidden()

            if selectedAudioSource == .micAndSystem && !systemCapture.isScreenCaptureAuthorized && !isMeetingRecording {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.dashed.badge.record")
                        .foregroundStyle(.orange)
                    Text("ต้องเปิดสิทธิ์ Screen & System Audio เพื่ออัดเสียงระบบไร้บอทและเก็บสไลด์")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("เปิดสิทธิ์") {
                        systemCapture.requestScreenCapturePermission()
                        systemCapture.openScreenCaptureSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(8)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if isMeetingRecording {
                WaveformStrip(samples: recorder.waveformSamples, tint: WipaTheme.meetingsInk)
                    .frame(height: 28)

                HStack {
                    Text(formatDuration(recorder.elapsedTime))
                        .font(.system(size: 20, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(WipaTheme.statusRecording)
                    if systemCapture.isCapturingSystemAudio {
                        WipaPillBadge(
                            text: "ไร้บอท",
                            icon: "waveform.badge.mic",
                            ink: WipaTheme.dictationInk,
                            tint: WipaTheme.dictationSoft
                        )
                    }
                    Spacer()
                    Text("ไฮไลต์: \(recorder.highlightTimestamps.count) • สไลด์: \(systemCapture.capturedSlides.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(WipaTheme.textSecondary)
                }

                HStack(spacing: 6) {
                    Button {
                        coordinator.toggleMeetingPause()
                    } label: {
                        Label(recorder.isPaused ? "ต่อ" : "พัก", systemImage: recorder.isPaused ? "play.fill" : "pause.fill")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        recorder.addHighlight()
                    } label: {
                        Label("ไฮไลต์", systemImage: "star.fill")
                    }
                    .buttonStyle(.bordered)
                    .tint(.yellow)
                    .controlSize(.small)

                    Button {
                        Task { await coordinator.captureMeetingSlide() }
                    } label: {
                        Label("เก็บสไลด์", systemImage: "camera.viewfinder")
                    }
                    .buttonStyle(.bordered)
                    .tint(.purple)
                    .controlSize(.small)
                }

                Button {
                    let title = newMeetingTitle
                    newMeetingTitle = ""
                    Task { await coordinator.finishMeetingRecording(title: title, template: selectedTemplate) }
                } label: {
                    HStack {
                        Image(systemName: "stop.circle.fill")
                        Text("หยุดอัด & สรุปการประชุม")
                            .bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
                .controlSize(.small)
            } else {
                Button {
                    Task { await coordinator.startMeetingRecording(source: selectedAudioSource) }
                } label: {
                    HStack {
                        Image(systemName: selectedAudioSource == .micAndSystem ? "waveform.badge.plus" : "record.circle.fill")
                        Text(selectedAudioSource == .micAndSystem ? "เริ่มอัดประชุมไร้บอท (ไมค์ + ระบบ)" : "เริ่มอัดเสียง (ไมค์อย่างเดียว)")
                            .bold()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
                .disabled(recorder.isRecording)
            }
        }
        .wipaCard(cornerRadius: 16, padding: 14, role: .hero)
        .padding(12)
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
                        Text(tab.rawValue).tag(tab)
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

            VStack(alignment: .leading, spacing: 2) {
                Text(meeting.title)
                    .font(.title3.bold())
                HStack(spacing: 8) {
                    Text(meeting.createdAt, format: .dateTime.day().month().year().hour().minute())
                    if let tpl = meeting.summary?.templateUsed {
                        Text("• \(tpl.displayName)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Menu("สรุปใหม่ด้วยเทมเพลต") {
                ForEach(SummaryTemplate.allCases) { tpl in
                    Button(tpl.displayName) {
                        Task { await coordinator.processMeeting(meetingID: meeting.id, template: tpl) }
                    }
                }
            }
            .controlSize(.small)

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
        ScrollView {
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

                if meeting.transcript.isEmpty {
                    Text(meeting.fullTranscriptText.isEmpty ? "ไม่มีข้อความถอดเสียง" : meeting.fullTranscriptText)
                        .textSelection(.enabled)
                } else {
                    ForEach(meeting.transcript) { seg in
                        HStack(alignment: .top, spacing: 14) {
                            Text(seg.timestamp)
                                .font(.system(size: 11.5, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(WipaTheme.textTertiary)
                                .frame(width: 48, alignment: .leading)
                                .padding(.top, 3)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 8) {
                                    Text(seg.speaker)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(WipaTheme.meetingsInk)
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
    }

    private func slidesTabView(_ meeting: MeetingRecording) -> some View {
        ScrollView {
            if meeting.slides.isEmpty {
                ContentUnavailableView(
                    "ยังไม่มีภาพสไลด์ในบันทึกนี้",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("ระหว่างอัดเสียงประชุม กดปุ่ม \"เก็บสไลด์\" เพื่อบันทึกภาพหน้าจอ/สไลด์คู่กับเวลา (โดยระบบจะซ่อนหน้าต่าง Wipa ออกให้โดยอัตโนมัติ)")
                )
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                let columns = [GridItem(.adaptive(minimum: 260), spacing: 16)]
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
                            HStack {
                                Label(formatDuration(slide.timestamp), systemImage: "clock")
                                    .font(.caption.monospaced().bold())
                                    .foregroundStyle(.purple)
                                Spacer()
                                Button("เปิดดูเต็มจอ") {
                                    NSWorkspace.shared.open(imgURL)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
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
            Task { await coordinator.importMeetingAudio(from: url, template: selectedTemplate) }
        }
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

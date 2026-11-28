import SwiftUI

struct AgentWorkspaceView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var coordinator = WipaCoordinator.shared

    @State private var commandInput: String = ""
    @State private var quickTaskTitle: String = ""

    private var sampleCommands: [String] {
        L10n.isEnglish
            ? [
                "Schedule team sync tomorrow at 10 AM",
                "Add urgent task to review Q4 budget",
                "Save note on Wipa launch ideas",
                "Draft weekly update email for team"
            ]
            : [
                "สร้างนัดประชุมทีมพรุ่งนี้ 10 โมง",
                "เพิ่มงานสรุปงบ Q4 เป็นงานด่วน",
                "บันทึกโน้ตไอเดียเปิดตัว Wipa",
                "ร่างอีเมลอัปเดตงานให้ทีม"
            ]
    }

    var body: some View {
        VStack(spacing: 0) {
            commandBarHeader
            Divider()

            HSplitView {
                agentLogStream
                    .frame(minWidth: 420, maxWidth: .infinity)

                tasksBoardColumn
                    .frame(minWidth: 300, idealWidth: 340, maxWidth: 420)
            }
        }
    }

    private var commandBarHeader: some View {
        let isAgentListening = recorder.isRecording && recorder.activeMode == .agentCommand

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("ผู้ช่วยวิภา (Wipa Assistant)", "Wipa Assistant"))
                        .font(.system(size: 22, weight: .semibold))
                        .kerning(-0.35)
                        .foregroundStyle(WipaTheme.textPrimary)
                    Text(L10n.t(
                        "สั่งงานข้ามแอปบน macOS ด้วยเสียง (\(store.settings.agentHotkey.symbolLabel)) หรือพิมพ์คำสั่ง — สร้างงาน, Reminders, Calendar, ร่างอีเมล, โน้ต, Shortcuts และ Webhook",
                        "Control macOS workflows by voice (\(store.settings.agentHotkey.symbolLabel)) or text — Tasks, Reminders, Calendar, Mail drafts, Notes, Shortcuts & Webhooks."
                    ))
                        .font(.system(size: 12.5))
                        .foregroundStyle(WipaTheme.textSecondary)
                }
                Spacer()
                if coordinator.isBusy {
                    ProgressView().controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Button {
                    Task { await coordinator.toggleAgentVoiceRecording() }
                } label: {
                    Label(isAgentListening ? L10n.t("หยุดฟัง", "Stop") : L10n.t("พูดสั่งงาน", "Voice Command"), systemImage: isAgentListening ? "stop.circle.fill" : "mic.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(isAgentListening ? WipaTheme.statusRecording : WipaTheme.agentIcon)

                TextField(L10n.t("เช่น \"สร้างนัดประชุมพรุ่งนี้ 14:00\" หรือ \"เพิ่มงานส่งรายงานภายในวันศุกร์\"", "e.g. \"Schedule meeting tomorrow at 2 PM\" or \"Add task to send report by Friday\""), text: $commandInput)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { submitCommand() }

                Button(L10n.t("สั่งงาน", "Run")) {
                    submitCommand()
                }
                .buttonStyle(.borderedProminent)
                .disabled(commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coordinator.isBusy)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sampleCommands, id: \.self) { sample in
                        Button(sample) {
                            commandInput = sample
                            submitCommand()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .wipaCard(cornerRadius: 18, padding: 18, role: .hero)
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var agentLogStream: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("ประวัติคำสั่งและการทำงานของ Agent (\(store.agentLogs.count))")
                    .font(.headline)

                if store.agentLogs.isEmpty {
                    ContentUnavailableView(
                        "พร้อมรับคำสั่งทำงาน",
                        systemImage: "cpu.fill",
                        description: Text("ลองกดปุ่ม \"พูดสั่งงาน\" (หรือ ⌥⇧Space จากแอปไหนก็ได้) เพื่อให้ Wipa ช่วยวางแผนและลงมือจัดการงานบน macOS")
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    ForEach(store.agentLogs) { log in
                        agentLogCard(log)
                    }
                }
            }
            .padding(20)
        }
    }

    private func agentLogCard(_ log: AgentRunLog) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(log.userCommand, systemImage: "person.wave.2.fill")
                    .font(.headline)
                Spacer()
                Text(log.createdAt, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(log.assistantReply)
                .wipaReadingBody()

            ForEach(log.actions) { action in
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: action.tool.icon)
                        .font(.title3)
                        .foregroundStyle(action.executed ? WipaTheme.statusReady : WipaTheme.agentIcon)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(action.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(WipaTheme.textPrimary)
                            Text("(\(action.tool.displayName))")
                                .font(.system(size: 11.5))
                                .foregroundStyle(WipaTheme.textTertiary)
                        }
                        Text(action.executionResult ?? action.summary)
                            .font(.system(size: 12.5))
                            .foregroundStyle(action.executed ? WipaTheme.statusReady : WipaTheme.textSecondary)
                    }

                    Spacer()

                    if !action.executed {
                        Button("อนุมัติ & รัน") {
                            Task { await coordinator.approveAndExecuteAction(logID: log.id, actionID: action.id) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(WipaTheme.prismCobalt)
                        .controlSize(.small)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(WipaTheme.statusReady)
                    }
                }
                .padding(12)
                .background(WipaTheme.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .wipaCard(cornerRadius: 14, padding: 18)
    }

    private var tasksBoardColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("รายการงาน (\(store.tasks.filter { !$0.isCompleted }.count) ค้าง)")
                    .font(.headline)
                Spacer()
            }

            HStack(spacing: 8) {
                TextField("เพิ่มงานใหม่...", text: $quickTaskTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addQuickTask() }
                Button {
                    addQuickTask()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .disabled(quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if store.tasks.isEmpty {
                ContentUnavailableView(
                    "ยังไม่มีรายการงาน",
                    systemImage: "checklist",
                    description: Text("งานจากบันทึกการประชุมและคำสั่งเสียงจะมารวมที่นี่")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach($store.tasks) { $task in
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                task.isCompleted.toggle()
                            } label: {
                                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(task.isCompleted ? .green : .secondary)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title)
                                    .strikethrough(task.isCompleted)
                                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                                if !task.details.isEmpty {
                                    Text(task.details)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 6) {
                                    Text(task.source)
                                    if !task.dueDate.isEmpty {
                                        Text("• \(task.dueDate)")
                                    }
                                    Text("• \(task.priority.displayName)")
                                        .foregroundStyle(task.priority == .high ? .red : .secondary)
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .contextMenu {
                            Button("ส่งไป Apple Reminders") {
                                let plan = AgentActionPlan(
                                    tool: .appleReminder,
                                    title: task.title,
                                    summary: task.details,
                                    parameters: ["title": task.title, "notes": task.details]
                                )
                                Task { _ = await AgentExecutorService.shared.execute(action: plan, store: store) }
                            }
                            Button("ลบงาน", role: .destructive) {
                                store.tasks.removeAll { $0.id == task.id }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .padding(16)
    }

    private func submitCommand() {
        let cmd = commandInput
        commandInput = ""
        Task { await coordinator.runAgentCommand(cmd) }
    }

    private func addQuickTask() {
        let trimmed = quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.tasks.insert(AgentTask(title: trimmed, source: "Manual"), at: 0)
        quickTaskTitle = ""
    }
}

import SwiftUI
import AppKit
import Combine

@MainActor
final class FloatingHUDController {
    static let shared = FloatingHUDController()

    private var panel: NSPanel?
    private var cancellable: AnyCancellable?

    private init() {}

    func startObserving() {
        cancellable = WipaStore.shared.$hudMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.updateVisibility(for: mode)
            }
    }

    private func updateVisibility(for mode: HUDMode) {
        guard WipaStore.shared.settings.showFloatingHUD else {
            panel?.orderOut(nil)
            return
        }
        switch mode {
        case .idle:
            panel?.orderOut(nil)
        default:
            showPanel()
        }
    }

    private func showPanel() {
        if panel == nil {
            let hosting = NSHostingView(rootView: FloatingHUDView())
            hosting.frame = NSRect(x: 0, y: 0, width: 396, height: 68)

            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 396, height: 68),
                styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered,
                defer: false
            )
            p.contentView = hosting
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.ignoresMouseEvents = false
            p.isMovableByWindowBackground = true
            self.panel = p
        }

        if let screen = NSScreen.main ?? NSScreen.screens.first, let panel {
            let frame = screen.visibleFrame
            let x = frame.midX - (panel.frame.width / 2)
            let y = frame.minY + 34
            panel.setFrameOrigin(NSPoint(x: x, y: y))
            panel.orderFrontRegardless()
        }
    }
}

struct FloatingHUDView: View {
    @ObservedObject var store = WipaStore.shared
    @ObservedObject var recorder = AudioRecorderService.shared
    @ObservedObject var openThai = OpenThaiStreamingService.shared

    var body: some View {
        HStack(spacing: 12) {
            statusEmblem

            VStack(alignment: .leading, spacing: 2) {
                Text(primaryTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(nsColor: NSColor(hex: 0xF1F5F9)))
                    .lineLimit(1)
                Text(secondarySubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(nsColor: NSColor(hex: 0x9CA7BC)))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isRecordingMode {
                MiniWaveformView(level: store.hudLevel, tint: accentColor)
                    .frame(width: 44, height: 22)

                Button {
                    Task {
                        if store.hudMode == .recordingDictation {
                            await WipaCoordinator.shared.finishDictationRecording()
                        } else if store.hudMode == .recordingAgent {
                            await WipaCoordinator.shared.finishAgentVoiceRecording()
                        }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(nsColor: NSColor(hex: 0xF43F5E, alpha: 0.24)))
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color(nsColor: NSColor(hex: 0xFB7185, alpha: 0.55)), lineWidth: 1)
                            )
                        Image(systemName: "stop.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color(nsColor: NSColor(hex: 0xFB7185)))
                    }
                }
                .buttonStyle(.plain)
                .help("หยุดและประมวลผล")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(width: 390, height: 62)
        .background(
            ZStack {
                VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                WipaTheme.hudBackground
                LinearGradient(
                    colors: [Color.white.opacity(0.20), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .clipShape(Capsule())
        )
        .overlay(
            Capsule()
                .strokeBorder(borderStyle, lineWidth: 1.35)
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.38), Color.clear, Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
    }

    private var isRecordingMode: Bool {
        store.hudMode == .recordingDictation || store.hudMode == .recordingAgent
    }

    private var accentColor: Color {
        switch store.hudMode {
        case .recordingDictation: return WipaTheme.prismCyan
        case .recordingAgent: return Color(nsColor: NSColor(hex: 0xFBBF24))
        case .processing: return Color(nsColor: NSColor(hex: 0xA78BFA))
        case .completed: return Color(nsColor: NSColor(hex: 0x34D399))
        case .error: return Color(nsColor: NSColor(hex: 0xFB7185))
        case .idle: return .gray
        }
    }

    private var borderStyle: AnyShapeStyle {
        switch store.hudMode {
        case .recordingDictation, .processing:
            return AnyShapeStyle(WipaTheme.prismGradient)
        default:
            return AnyShapeStyle(accentColor.opacity(0.75))
        }
    }

    @ViewBuilder
    private var statusEmblem: some View {
        switch store.hudMode {
        case .recordingDictation:
            WipaLogoView(size: 32)
                .shadow(color: WipaTheme.prismCyan.opacity(0.45), radius: 6)
        case .recordingAgent:
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(nsColor: NSColor(hex: 0xF59E0B)), Color(nsColor: NSColor(hex: 0xEA580C))], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 32, height: 32)
                Image(systemName: "cpu.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
        case .processing:
            ProgressView()
                .controlSize(.small)
                .tint(Color(nsColor: NSColor(hex: 0xA78BFA)))
                .frame(width: 32, height: 32)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color(nsColor: NSColor(hex: 0x34D399)))
                .frame(width: 32, height: 32)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color(nsColor: NSColor(hex: 0xFB7185)))
                .frame(width: 32, height: 32)
        case .idle:
            EmptyView()
        }
    }

    private var primaryTitle: String {
        switch store.hudMode {
        case .recordingDictation: return "วิภากำลังฟัง..."
        case .recordingAgent: return "ผู้ช่วยวิภากำลังฟังคำสั่ง..."
        case .processing(let msg): return msg
        case .completed(let msg): return msg
        case .error(let msg): return msg
        case .idle: return ""
        }
    }

    private var secondarySubtitle: String {
        if openThai.isStreaming && !openThai.liveTranscript.isEmpty {
            return openThai.liveTranscript
        }
        switch store.hudMode {
        case .recordingDictation: return "กด \(store.settings.dictationHotkey.symbolLabel) อีกครั้งเพื่อพิมพ์ข้อความ"
        case .recordingAgent: return "กด \(store.settings.agentHotkey.symbolLabel) อีกครั้งเพื่อส่งคำสั่ง"
        case .processing: return "โหมด \(store.settings.provider.shortName)"
        case .completed: return "พร้อมใช้งานต่อ"
        case .error: return "ตรวจสอบสิทธิ์หรือการตั้งค่าใน Wipa"
        case .idle: return ""
        }
    }
}

struct MiniWaveformView: View {
    let level: Float
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<6, id: \.self) { index in
                let factor = [0.45, 0.85, 1.0, 0.75, 0.95, 0.55][index]
                let barHeight = max(4, CGFloat(level) * 20 * factor)
                Capsule()
                    .fill(LinearGradient(colors: [tint, WipaTheme.prismViolet], startPoint: .top, endPoint: .bottom))
                    .frame(width: 3.5, height: barHeight)
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
    }
}

import Foundation
import AppKit
import AVFoundation
import ScreenCaptureKit
import CoreMedia
import CoreGraphics

private final class SystemAudioWriterOutput: NSObject, SCStreamOutput {
    private let assetWriter: AVAssetWriter
    private let audioInput: AVAssetWriterInput
    private var hasStartedSession = false
    private(set) var sampleCount = 0
    var isPaused = false
    var onAudioLevel: ((Float) -> Void)?

    init(outputURL: URL) throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        self.assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .m4a)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128000
        ]
        self.audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        self.audioInput.expectsMediaDataInRealTime = true
        if assetWriter.canAdd(audioInput) {
            assetWriter.add(audioInput)
        }
        super.init()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, !isPaused else { return }
        guard CMSampleBufferDataIsReady(sampleBuffer),
              CMSampleBufferIsValid(sampleBuffer) else { return }

        if let level = Self.computeRMSLevel(from: sampleBuffer) {
            onAudioLevel?(level)
        }

        if !hasStartedSession {
            guard assetWriter.startWriting() else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            assetWriter.startSession(atSourceTime: pts)
            hasStartedSession = true
        }

        if audioInput.isReadyForMoreMediaData && assetWriter.status == .writing {
            if audioInput.append(sampleBuffer) {
                sampleCount += 1
            }
        }
    }

    private static func computeRMSLevel(from sampleBuffer: CMSampleBuffer) -> Float? {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return nil }
        var length = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)
        guard status == kCMBlockBufferNoErr, let ptr = dataPointer, length >= MemoryLayout<Float>.size else { return nil }

        let floatCount = min(length / MemoryLayout<Float>.size, 1024)
        let floatPtr = UnsafeRawPointer(ptr).bindMemory(to: Float.self, capacity: floatCount)
        var sum: Float = 0
        for i in 0..<floatCount {
            let v = floatPtr[i]
            if v.isFinite {
                sum += v * v
            }
        }
        let rms = sqrt(sum / Float(max(floatCount, 1)))
        return max(0.06, min(1.0, rms * 8.0))
    }

    func finish() async -> Bool {
        guard hasStartedSession, assetWriter.status == .writing else {
            assetWriter.cancelWriting()
            return false
        }
        audioInput.markAsFinished()
        await withCheckedContinuation { continuation in
            assetWriter.finishWriting {
                continuation.resume()
            }
        }
        return assetWriter.status == .completed && sampleCount > 0
    }
}

@MainActor
final class SystemMeetingCaptureService: ObservableObject {
    static let shared = SystemMeetingCaptureService()

    @Published var isScreenCaptureAuthorized: Bool = CGPreflightScreenCaptureAccess()
    @Published var isCapturingSystemAudio: Bool = false
    @Published var isPaused: Bool = false
    @Published var elapsedTime: TimeInterval = 0
    @Published var audioLevel: Float = 0.08
    @Published var waveformSamples: [Float] = Array(repeating: 0.08, count: 36)
    @Published var highlightTimestamps: [TimeInterval] = []
    @Published var capturedSlides: [MeetingSlideSnapshot] = []
    @Published var availableWindows: [CapturableWindowOption] = []
    @Published var selectedWindowID: UInt32? = nil
    @Published var selectedWindowLabel: String = ""
    @Published var latestSlidePreview: MeetingSlideSnapshot? = nil
    @Published var isCapturingSlide: Bool = false
    @Published var lastCaptureError: String?

    private var stream: SCStream?
    private var outputHandler: SystemAudioWriterOutput?
    private var currentSystemAudioURL: URL?
    private var meterTimer: Timer?
    private var slidePreviewDismissTask: Task<Void, Never>?
    private var latestLevel: Float = 0.08
    private let audioQueue = DispatchQueue(label: "com.wipa.system-audio", qos: .userInitiated)

    private init() {}

    // MARK: - Permissions

    func refreshPermissionStatus() {
        isScreenCaptureAuthorized = CGPreflightScreenCaptureAccess()
    }

    func requestScreenCapturePermission() {
        _ = CGRequestScreenCaptureAccess()
        refreshPermissionStatus()
    }

    func openScreenCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - System Audio Capture (Bot-Free via ScreenCaptureKit)

    func startSystemAudioCapture(to outputURL: URL) async throws {
        refreshPermissionStatus()
        guard isScreenCaptureAuthorized else {
            requestScreenCapturePermission()
            throw NSError(
                domain: "Wipa.ScreenCapture",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "ยังไม่ได้เปิดสิทธิ์ Screen & System Audio Recording กรุณาอนุญาตให้ Wipa ใน System Settings > Privacy & Security > Screen & System Audio Recording แล้วเปิดแอปใหม่"]
            )
        }

        await stopSystemAudioCaptureAndDiscard()

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else {
            throw NSError(domain: "Wipa.ScreenCapture", code: 2, userInfo: [NSLocalizedDescriptionKey: "ไม่พบหน้าจอหลักสำหรับดักเสียงระบบ"])
        }

        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 2
        // Minimal video footprint since we only need the system audio stream here
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        config.showsCursor = false

        let writer = try SystemAudioWriterOutput(outputURL: outputURL)
        writer.onAudioLevel = { [weak self] level in
            Task { @MainActor in
                self?.latestLevel = level
            }
        }
        let scStream = SCStream(filter: filter, configuration: config, delegate: nil)
        try scStream.addStreamOutput(writer, type: .audio, sampleHandlerQueue: audioQueue)
        try await scStream.startCapture()

        self.stream = scStream
        self.outputHandler = writer
        self.currentSystemAudioURL = outputURL
        self.isCapturingSystemAudio = true
        self.isPaused = false
        self.elapsedTime = 0
        self.audioLevel = 0.08
        self.latestLevel = 0.08
        self.waveformSamples = Array(repeating: 0.08, count: 36)
        self.highlightTimestamps = []
        self.capturedSlides = []
        self.lastCaptureError = nil

        startMeterTimer()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        outputHandler?.isPaused = paused
        if paused {
            audioLevel = 0.06
            latestLevel = 0.06
        }
    }

    func addHighlight() {
        guard isCapturingSystemAudio else { return }
        highlightTimestamps.append(elapsedTime)
    }

    private func startMeterTimer() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isCapturingSystemAudio, !self.isPaused else { return }
                self.elapsedTime += 0.06
                self.audioLevel = self.latestLevel
                var updated = self.waveformSamples
                if updated.count >= 36 { updated.removeFirst() }
                updated.append(self.latestLevel)
                self.waveformSamples = updated
            }
        }
    }

    func stopSystemAudioCapture() async -> (url: URL, duration: TimeInterval, highlights: [TimeInterval])? {
        guard let scStream = stream, let writer = outputHandler, let url = currentSystemAudioURL else {
            resetState()
            return nil
        }

        let duration = elapsedTime
        let highlights = highlightTimestamps
        try? await scStream.stopCapture()
        let wroteAudio = await writer.finish()
        resetState()

        if wroteAudio && FileManager.default.fileExists(atPath: url.path) {
            return (url, duration, highlights)
        } else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    func stopSystemAudioCaptureAndDiscard() async {
        if let scStream = stream {
            try? await scStream.stopCapture()
        }
        if let url = currentSystemAudioURL {
            try? FileManager.default.removeItem(at: url)
        }
        resetState()
    }

    private func resetState() {
        meterTimer?.invalidate()
        meterTimer = nil
        stream = nil
        outputHandler = nil
        currentSystemAudioURL = nil
        isCapturingSystemAudio = false
        isPaused = false
        audioLevel = 0.08
    }

    // MARK: - Slide / Screen Snapshot Capture

    func refreshAvailableWindows() async {
        refreshPermissionStatus()
        guard isScreenCaptureAuthorized else {
            availableWindows = []
            return
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let ownPID = ProcessInfo.processInfo.processIdentifier
            let ignoredApps: Set<String> = [
                "Window Server", "Dock", "Control Center", "Notification Center",
                "SystemUIServer", "Wallpaper", "Spotlight", "UniversalControl"
            ]

            let options: [CapturableWindowOption] = content.windows.compactMap { win in
                guard let app = win.owningApplication else { return nil }
                guard app.processID != ownPID else { return nil }
                let appName = app.applicationName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !appName.isEmpty, !ignoredApps.contains(appName) else { return nil }
                guard win.isOnScreen, win.frame.width >= 200, win.frame.height >= 120 else { return nil }
                let title = (win.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return CapturableWindowOption(id: win.windowID, appName: appName, title: title)
            }
            availableWindows = options

            if let selectedID = selectedWindowID {
                if let match = options.first(where: { $0.id == selectedID }) {
                    selectedWindowLabel = match.displayLabel
                } else {
                    selectedWindowID = nil
                    selectedWindowLabel = ""
                }
            }
        } catch {
            WipaLogger.shared.warning("Slide", "Failed to enumerate windows: \(error.localizedDescription)")
        }
    }

    func selectWindow(_ option: CapturableWindowOption?) {
        selectedWindowID = option?.id
        selectedWindowLabel = option?.displayLabel ?? ""
    }

    func showSlidePreview(_ snapshot: MeetingSlideSnapshot, durationSeconds: Double = 4.0) {
        slidePreviewDismissTask?.cancel()
        latestSlidePreview = snapshot
        slidePreviewDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(durationSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            if self?.latestSlidePreview?.id == snapshot.id {
                self?.latestSlidePreview = nil
            }
        }
    }

    func dismissSlidePreview() {
        slidePreviewDismissTask?.cancel()
        latestSlidePreview = nil
    }

    func removeCapturedSlide(_ slide: MeetingSlideSnapshot, store: WipaStore) {
        capturedSlides.removeAll { $0.id == slide.id }
        if latestSlidePreview?.id == slide.id {
            dismissSlidePreview()
        }
        let url = store.slideURL(for: slide.imageFileName)
        try? FileManager.default.removeItem(at: url)
    }

    func captureSlideSnapshot(
        timestamp: TimeInterval,
        store: WipaStore,
        mode: SlideCaptureMode = .fullScreen,
        windowID: UInt32? = nil,
        onBeforeInteractiveCapture: (() -> Void)? = nil,
        onAfterInteractiveCapture: (() -> Void)? = nil
    ) async throws -> MeetingSlideSnapshot? {
        guard !isCapturingSlide else { return nil }
        isCapturingSlide = true
        defer { isCapturingSlide = false }

        let fileName = "slide-\(UUID().uuidString).png"
        let destURL = store.slideURL(for: fileName)

        // Mode 3: Interactive drag-to-crop using native macOS screencapture -i -x
        if mode == .cropRegion {
            onBeforeInteractiveCapture?()
            // Brief settle so floating panel hides before crosshair appears
            try? await Task.sleep(nanoseconds: 120_000_000)
            let captured = await runInteractiveRegionCapture(to: destURL)
            onAfterInteractiveCapture?()

            guard captured, FileManager.default.fileExists(atPath: destURL.path) else {
                // User pressed Esc to cancel — return nil gracefully
                return nil
            }

            let snapshot = MeetingSlideSnapshot(
                timestamp: timestamp,
                imageFileName: fileName,
                caption: "สไลด์ \(formatTime(timestamp)) • ลากครอบ"
            )
            capturedSlides.append(snapshot)
            showSlidePreview(snapshot)
            return snapshot
        }

        // Modes 1 & 2 require ScreenCaptureKit permission
        refreshPermissionStatus()
        guard isScreenCaptureAuthorized else {
            requestScreenCapturePermission()
            throw NSError(
                domain: "Wipa.ScreenCapture",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "กรุณาอนุญาตสิทธิ์ Screen & System Audio Recording ก่อนเก็บภาพสไลด์"]
            )
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let scale = Double(NSScreen.main?.backingScaleFactor ?? 2.0)

        let filter: SCContentFilter
        let config = SCStreamConfiguration()
        config.showsCursor = false
        let captionSuffix: String

        if mode == .selectedWindow {
            let targetID = windowID ?? selectedWindowID
            let matchedWindow: SCWindow? = {
                if let targetID, let exact = content.windows.first(where: { $0.windowID == targetID }) {
                    return exact
                }
                // Fallback to first sensible non-Wipa on-screen window
                return content.windows.first(where: { win in
                    guard let app = win.owningApplication, app.processID != ownPID else { return false }
                    let name = app.applicationName
                    return win.isOnScreen
                        && win.frame.width >= 200
                        && win.frame.height >= 120
                        && !["Window Server", "Dock", "Control Center", "Notification Center", "Wallpaper"].contains(name)
                })
            }()

            guard let targetWindow = matchedWindow else {
                throw NSError(
                    domain: "Wipa.ScreenCapture",
                    code: 6,
                    userInfo: [NSLocalizedDescriptionKey: "ไม่พบหน้าต่างเป้าหมายที่เปิดอยู่ กรุณาเลือกหน้าต่างใหม่หรือสลับเป็นโหมดทั้งหน้าจอ"]
                )
            }

            filter = SCContentFilter(desktopIndependentWindow: targetWindow)
            let rawW = max(320.0, Double(targetWindow.frame.width) * scale)
            let rawH = max(200.0, Double(targetWindow.frame.height) * scale)
            let downscale = min(1.0, 2560.0 / max(rawW, rawH))
            config.width = Int(rawW * downscale)
            config.height = Int(rawH * downscale)
            let appName = targetWindow.owningApplication?.applicationName ?? "หน้าต่าง"
            captionSuffix = appName
        } else {
            guard let display = content.displays.first else {
                throw NSError(domain: "Wipa.ScreenCapture", code: 4, userInfo: [NSLocalizedDescriptionKey: "ไม่พบหน้าจอสำหรับบันทึกภาพสไลด์"])
            }
            // Exclude Wipa's own windows & floating bar so the screenshot captures slides cleanly
            let wipaApps = content.applications.filter { $0.processID == ownPID }
            filter = SCContentFilter(display: display, excludingApplications: wipaApps, exceptingWindows: [])
            let rawW = Double(display.width) * scale
            let rawH = Double(display.height) * scale
            let downscale = min(1.0, 2560.0 / max(rawW, rawH))
            config.width = Int(rawW * downscale)
            config.height = Int(rawH * downscale)
            captionSuffix = "ทั้งหน้าจอ"
        }

        let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Wipa.ScreenCapture", code: 5, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถเข้ารหัสภาพสไลด์เป็น PNG ได้"])
        }

        try pngData.write(to: destURL, options: .atomic)

        let snapshot = MeetingSlideSnapshot(
            timestamp: timestamp,
            imageFileName: fileName,
            caption: "สไลด์ \(formatTime(timestamp)) • \(captionSuffix)"
        )
        capturedSlides.append(snapshot)
        showSlidePreview(snapshot)
        return snapshot
    }

    private func runInteractiveRegionCapture(to destURL: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                // -i interactive selection, -x mute shutter sound so it doesn't leak into mic
                process.arguments = ["-i", "-x", destURL.path]
                do {
                    try process.run()
                    process.waitUntilExit()
                    let ok = process.terminationStatus == 0 && FileManager.default.fileExists(atPath: destURL.path)
                    continuation.resume(returning: ok)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    func clearCapturedSlides() {
        capturedSlides = []
        dismissSlidePreview()
    }

    // MARK: - Merge Mic + System Audio into a single playback M4A

    func mergeAudioTracks(micURL: URL, systemURL: URL, outputURL: URL) async -> URL? {
        let composition = AVMutableComposition()
        let micAsset = AVURLAsset(url: micURL)
        let sysAsset = AVURLAsset(url: systemURL)

        do {
            if let micTrack = try await micAsset.loadTracks(withMediaType: .audio).first,
               let compMic = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let dur = try await micAsset.load(.duration)
                try compMic.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: micTrack, at: .zero)
            }
            if let sysTrack = try await sysAsset.loadTracks(withMediaType: .audio).first,
               let compSys = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let dur = try await sysAsset.load(.duration)
                try compSys.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: sysTrack, at: .zero)
            }
        } catch {
            return nil
        }

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            return nil
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .m4a

        await exporter.export()
        return exporter.status == .completed ? outputURL : nil
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

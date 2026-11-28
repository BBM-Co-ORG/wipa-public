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
    @Published var capturedSlides: [MeetingSlideSnapshot] = []
    @Published var lastCaptureError: String?

    private var stream: SCStream?
    private var outputHandler: SystemAudioWriterOutput?
    private var currentSystemAudioURL: URL?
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
        let scStream = SCStream(filter: filter, configuration: config, delegate: nil)
        try scStream.addStreamOutput(writer, type: .audio, sampleHandlerQueue: audioQueue)
        try await scStream.startCapture()

        self.stream = scStream
        self.outputHandler = writer
        self.currentSystemAudioURL = outputURL
        self.isCapturingSystemAudio = true
        self.capturedSlides = []
        self.lastCaptureError = nil
    }

    func setPaused(_ paused: Bool) {
        outputHandler?.isPaused = paused
    }

    func stopSystemAudioCapture() async -> URL? {
        guard let scStream = stream, let writer = outputHandler, let url = currentSystemAudioURL else {
            resetState()
            return nil
        }

        try? await scStream.stopCapture()
        let wroteAudio = await writer.finish()
        resetState()

        if wroteAudio && FileManager.default.fileExists(atPath: url.path) {
            return url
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
        stream = nil
        outputHandler = nil
        currentSystemAudioURL = nil
        isCapturingSystemAudio = false
    }

    // MARK: - Slide / Screen Snapshot Capture

    func captureSlideSnapshot(timestamp: TimeInterval, store: WipaStore) async throws -> MeetingSlideSnapshot {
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
        guard let display = content.displays.first else {
            throw NSError(domain: "Wipa.ScreenCapture", code: 4, userInfo: [NSLocalizedDescriptionKey: "ไม่พบหน้าจอสำหรับบันทึกภาพสไลด์"])
        }

        // Exclude Wipa's own windows so the screenshot captures the meeting/slides cleanly
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let wipaApps = content.applications.filter { $0.processID == ownPID }
        let filter = SCContentFilter(display: display, excludingApplications: wipaApps, exceptingWindows: [])

        let config = SCStreamConfiguration()
        config.width = Int(display.width)
        config.height = Int(display.height)
        config.showsCursor = false

        let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Wipa.ScreenCapture", code: 5, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถเข้ารหัสภาพสไลด์เป็น PNG ได้"])
        }

        let fileName = "slide-\(UUID().uuidString).png"
        let destURL = store.slideURL(for: fileName)
        try pngData.write(to: destURL, options: .atomic)

        let snapshot = MeetingSlideSnapshot(
            timestamp: timestamp,
            imageFileName: fileName,
            caption: "สไลด์เวลา \(formatTime(timestamp))"
        )
        capturedSlides.append(snapshot)
        return snapshot
    }

    func clearCapturedSlides() {
        capturedSlides = []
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

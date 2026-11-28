import Foundation
import AVFoundation

@MainActor
final class OpenThaiStreamingService: ObservableObject {
    static let shared = OpenThaiStreamingService()

    @Published var isStreaming: Bool = false
    @Published var liveTranscript: String = ""
    @Published var serverReachable: Bool = false
    @Published var diarizationReady: Bool = false
    @Published var llmReachable: Bool = false
    @Published var availableLLMModels: [String] = []
    @Published var statusNote: String = ""
    @Published var isLocalServerManaged: Bool = false

    private var audioEngine: AVAudioEngine?
    private var webSocketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var streamStartDate: Date?
    private var sidecarProcess: Process?

    private init() {}

    // MARK: - Models Directory (External to .app bundle)

    var externalModelsDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Wipa/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var isLocalASRModelDownloaded: Bool {
        let modelDir = externalModelsDirectory.appendingPathComponent("openthai2.0-asr-streaming", isDirectory: true)
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: modelDir.path)) ?? []
        return contents.contains { $0.hasSuffix(".onnx") || $0.hasSuffix(".nemo") }
    }

    // MARK: - Health Checks

    func checkEndpoints(settings: AppSettings) async {
        serverReachable = await pingASRServer(baseURL: settings.openThaiASRBaseURL)
        let (ok, models) = await fetchOpenAICompatibleModels(baseURL: settings.openThaiLLMBaseURL, apiKey: settings.openThaiLLMAPIKey)
        llmReachable = ok
        availableLLMModels = models
    }

    func pingASRServer(baseURL: String) async -> Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + "/health") else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 2.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return false
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ready = json["ready"] as? Bool {
            diarizationReady = (json["diarization_ready"] as? Bool) ?? false
            if !ready {
                let err = (json["error"] as? String) ?? "กำลังโหลดโมเดล OpenThai ASR..."
                WipaLogger.shared.warning("OpenThaiASR", "Health check not ready: \(err)")
            }
            return ready
        }
        return true
    }

    func fetchOpenAICompatibleModels(baseURL: String, apiKey: String) async -> (Bool, [String]) {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + "/models") else { return (false, []) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 3.0
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return (false, [])
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let list = json["data"] as? [[String: Any]] {
            let ids = list.compactMap { $0["id"] as? String }
            return (true, ids)
        }
        return (true, [])
    }

    // MARK: - Real-time WebSocket Streaming (16kHz 16-bit Mono PCM -> ws://.../v1/live)

    func startLiveStreaming(baseURL: String) async throws {
        let granted = await AudioRecorderService.shared.requestMicrophonePermission()
        guard granted else {
            throw NSError(domain: "Wipa.OpenThai", code: 1, userInfo: [NSLocalizedDescriptionKey: "ไม่ได้รับสิทธิ์ไมโครโฟน"])
        }

        let wsURL = try makeWebSocketURL(from: baseURL, path: "/v1/live")
        stopLiveStreamingInternal()

        WipaLogger.shared.info("OpenThaiASR", "Connecting live WebSocket -> \(wsURL.absoluteString)")
        let task = URLSession.shared.webSocketTask(with: wsURL)
        task.resume()
        self.webSocketTask = task
        self.liveTranscript = ""
        self.isStreaming = true
        self.streamStartDate = Date()

        startReceiveLoop(task: task)

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            channels: 1,
            interleaved: true
        ), let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            stopLiveStreamingInternal()
            throw NSError(domain: "Wipa.OpenThai", code: 2, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถตั้งค่าตัวแปลงเสียง 16kHz PCM ได้"])
        }

        let wsRef = task
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { buffer, _ in
            // Compute visual meter level
            let level = Self.computeLevel(from: buffer)
            Task { @MainActor in
                AudioRecorderService.shared.audioLevel = level
                WipaStore.shared.hudLevel = level
                var samples = AudioRecorderService.shared.waveformSamples
                if samples.count >= 36 { samples.removeFirst() }
                samples.append(level)
                AudioRecorderService.shared.waveformSamples = samples
            }

            // Convert to 16kHz Int16 mono PCM
            let ratio = targetFormat.sampleRate / inputFormat.sampleRate
            let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
            guard let pcmBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else { return }

            var error: NSError?
            var consumed = false
            converter.convert(to: pcmBuffer, error: &error) { _, outStatus in
                if consumed {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                consumed = true
                outStatus.pointee = .haveData
                return buffer
            }

            if error == nil, pcmBuffer.frameLength > 0, let int16Ptr = pcmBuffer.int16ChannelData {
                let byteCount = Int(pcmBuffer.frameLength) * MemoryLayout<Int16>.size
                let data = Data(bytes: int16Ptr[0], count: byteCount)
                wsRef.send(.data(data)) { _ in }
            }
        }

        engine.prepare()
        try engine.start()
        self.audioEngine = engine
    }

    func stopLiveStreaming() async -> (text: String, duration: TimeInterval) {
        let duration = Date().timeIntervalSince(streamStartDate ?? Date())
        // Allow final WebSocket message to flush cleanly
        if let ws = webSocketTask {
            try? await ws.send(.string("{\"type\":\"eof\"}"))
            try? await Task.sleep(nanoseconds: 450_000_000)
        }
        let finalText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        WipaLogger.shared.info("OpenThaiASR", "Stopped live stream (duration=\(String(format: "%.1f", duration))s, chars=\(finalText.count))")
        stopLiveStreamingInternal()
        return (finalText, duration)
    }

    private func stopLiveStreamingInternal() {
        receiveTask?.cancel()
        receiveTask = nil
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isStreaming = false
        streamStartDate = nil
        WipaStore.shared.hudLevel = 0
    }

    private func startReceiveLoop(task: URLSessionWebSocketTask) {
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    let rawString: String?
                    switch message {
                    case .string(let s): rawString = s
                    case .data(let d): rawString = String(data: d, encoding: .utf8)
                    @unknown default: rawString = nil
                    }
                    guard let rawString, let data = rawString.data(using: .utf8) else { continue }
                    if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        let text = (obj["text"] as? String)
                            ?? (obj["transcript"] as? String)
                            ?? (obj["partial"] as? String)
                            ?? ""
                        if !text.isEmpty {
                            await MainActor.run {
                                self?.liveTranscript = text
                            }
                        }
                    } else if !rawString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        await MainActor.run {
                            self?.liveTranscript = rawString
                        }
                    }
                } catch {
                    break
                }
            }
        }
    }

    // MARK: - HTTP Batch Transcription (POST /v1/transcribe)

    func transcribeFile(audioURL: URL, baseURL: String) async throws -> String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + "/v1/transcribe") else {
            throw NSError(domain: "Wipa.OpenThai", code: 3, userInfo: [NSLocalizedDescriptionKey: "URL ของ OpenThai ASR ไม่ถูกต้อง"])
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 180

        let audioData = try Data(contentsOf: audioURL)
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(audioURL.lastPathComponent)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP error"
            throw NSError(domain: "Wipa.OpenThai", code: 4, userInfo: [NSLocalizedDescriptionKey: "OpenThai ASR Server error: \(errText)"])
        }

        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = (obj["text"] as? String) ?? (obj["transcript"] as? String) {
            return text
        }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    // MARK: - Voiceprint Speaker Diarization + Thai ASR (POST /v1/transcribe_diarized)

    struct DiarizedResponse {
        let segments: [TranscriptSegment]
        let fullText: String
        let speakerCount: Int
        let diarized: Bool
    }

    func transcribeFileDiarized(
        audioURL: URL,
        baseURL: String,
        numSpeakers: Int = 0,
        speakerPrefix: String = "Speaker"
    ) async throws -> DiarizedResponse {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + "/v1/transcribe_diarized") else {
            throw NSError(domain: "Wipa.OpenThai", code: 6, userInfo: [NSLocalizedDescriptionKey: "URL ของ OpenThai Diarization ไม่ถูกต้อง"])
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 300

        let audioData = try Data(contentsOf: audioURL)
        var body = Data()

        func addField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        addField("num_speakers", "\(numSpeakers > 0 ? numSpeakers : -1)")
        addField("threshold", "0.5")
        addField("speaker_prefix", speakerPrefix)

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(audioURL.lastPathComponent)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        WipaLogger.shared.info("Diarization", "POST /v1/transcribe_diarized (file=\(audioURL.lastPathComponent), expectedSpeakers=\(numSpeakers))")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP error"
            throw NSError(domain: "Wipa.Diarization", code: 7, userInfo: [NSLocalizedDescriptionKey: "Speaker Diarization error: \(errText)"])
        }

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "Wipa.Diarization", code: 8, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่าน JSON จาก Speaker Diarization ได้"])
        }

        let rawSegs = obj["segments"] as? [[String: Any]] ?? []
        let segments: [TranscriptSegment] = rawSegs.compactMap { item in
            let text = (item["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return TranscriptSegment(
                speaker: item["speaker"] as? String ?? "Speaker 1",
                timestamp: item["timestamp"] as? String ?? "00:00",
                text: text,
                isHighlighted: false
            )
        }

        let fullText = (obj["text"] as? String) ?? segments.map { "[\($0.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
        let count = obj["speaker_count"] as? Int ?? Set(segments.map(\.speaker)).count
        let diarized = obj["diarized"] as? Bool ?? true

        WipaLogger.shared.info("Diarization", "Completed: \(count) speakers, \(segments.count) segments")
        return DiarizedResponse(segments: segments, fullText: fullText, speakerCount: count, diarized: diarized)
    }

    // MARK: - Local Sidecar Management (Optional 1-Click Start if installed)

    func startLocalSidecarIfAvailable() {
        let scriptPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("projects/Wipa/scripts/run-openthai-asr.sh").path
        guard FileManager.default.fileExists(atPath: scriptPath) else {
            statusNote = "ไม่พบสคริปต์ run-openthai-asr.sh"
            return
        }
        stopLocalSidecar()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [scriptPath]
        do {
            try proc.run()
            self.sidecarProcess = proc
            self.isLocalServerManaged = true
            self.statusNote = "กำลังเปิด OpenThai ASR Streaming Local Server (พอร์ต 18081)..."
        } catch {
            statusNote = "ไม่สามารถเปิด Local Server ได้: \(error.localizedDescription)"
        }
    }

    func stopLocalSidecar() {
        sidecarProcess?.terminate()
        sidecarProcess = nil
        isLocalServerManaged = false
    }

    // MARK: - Helpers

    private func makeWebSocketURL(from baseURL: String, path: String) throws -> URL {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.hasPrefix("https://") {
            trimmed = "wss://" + trimmed.dropFirst(8)
        } else if trimmed.hasPrefix("http://") {
            trimmed = "ws://" + trimmed.dropFirst(7)
        } else if !trimmed.hasPrefix("ws://") && !trimmed.hasPrefix("wss://") {
            trimmed = "ws://" + trimmed
        }
        guard let url = URL(string: trimmed + path) else {
            throw NSError(domain: "Wipa.OpenThai", code: 5, userInfo: [NSLocalizedDescriptionKey: "WebSocket URL ไม่ถูกต้อง"])
        }
        return url
    }

    private static func computeLevel(from buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0.1 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0.1 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frameLength))
        return max(0.06, min(1.0, rms * 14.0))
    }
}

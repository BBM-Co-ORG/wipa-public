import Foundation
import AppKit
import Vision

@MainActor
final class SlideOCRService: ObservableObject {
    static let shared = SlideOCRService()

    @Published var isServerReachable: Bool = false
    @Published var availableOCRModels: [String] = []
    @Published var isRunningOCR: Bool = false
    @Published var lastStatusNote: String = ""

    private init() {}

    // MARK: - Server Health Check (Ollama / llama-server / vLLM OpenAI-Compatible)

    func checkServer(settings: AppSettings) async -> Bool {
        let base = settings.openThaiOCRBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/models") else {
            isServerReachable = false
            availableOCRModels = []
            return false
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 1.8
        let apiKey = settings.openThaiOCRAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                isServerReachable = false
                availableOCRModels = []
                return false
            }
            var models: [String] = []
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let list = json["data"] as? [[String: Any]] {
                models = list.compactMap { $0["id"] as? String }
            }
            availableOCRModels = models
            isServerReachable = true
            let wanted = settings.openThaiOCRModel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let hasModel = wanted.isEmpty || models.isEmpty || models.contains(where: { $0.lowercased().contains(wanted) || wanted.contains($0.lowercased()) })
            lastStatusNote = hasModel
                ? "พร้อมใช้งาน OpenThai / Vision OCR (\(models.count) โมเดล)"
                : "เชื่อมต่อ Server ได้ แต่ยังไม่พบโมเดล \(settings.openThaiOCRModel) (จะสลับไป Apple Vision อัตโนมัติ)"
            return hasModel
        } catch {
            isServerReachable = false
            availableOCRModels = []
            lastStatusNote = "ไม่พบ OpenThai OCR Server ที่ \(base) — ใช้ Apple Vision On-Device แทน"
            return false
        }
    }

    // MARK: - Pluggable Slide OCR Execution

    func extractText(from imageURL: URL, settings: AppSettings) async -> (text: String, engineUsed: String) {
        guard FileManager.default.fileExists(atPath: imageURL.path) else {
            return ("", "")
        }

        switch settings.slideOCREngine {
        case .appleVision:
            let text = await recognizeWithAppleVision(imageURL: imageURL)
            return (text, "Apple Vision")

        case .openThaiOCR:
            if let text = try? await callOpenThaiVisionOCR(imageURL: imageURL, settings: settings),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return (text, openThaiEngineBadge(for: settings))
            }
            WipaLogger.shared.warning("SlideOCR", "OpenThai OCR endpoint failed — falling back to Apple Vision On-Device")
            let fallback = await recognizeWithAppleVision(imageURL: imageURL)
            return (fallback, "Apple Vision (Fallback)")

        case .auto:
            let serverHasModel = await checkServer(settings: settings)
            if serverHasModel,
               let text = try? await callOpenThaiVisionOCR(imageURL: imageURL, settings: settings),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return (text, openThaiEngineBadge(for: settings))
            }
            let text = await recognizeWithAppleVision(imageURL: imageURL)
            return (text, "Apple Vision")
        }
    }

    private func openThaiEngineBadge(for settings: AppSettings) -> String {
        let model = settings.openThaiOCRModel.lowercased()
        if model.contains("typhoon") {
            return "Typhoon OCR"
        }
        return "OpenThai OCR"
    }

    // MARK: - Engine 1: OpenThai OCR / Typhoon OCR (OpenAI-Compatible Vision API)

    private func callOpenThaiVisionOCR(imageURL: URL, settings: AppSettings) async throws -> String {
        let base = settings.openThaiOCRBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/chat/completions") else {
            throw NSError(domain: "Wipa.SlideOCR", code: 1, userInfo: [NSLocalizedDescriptionKey: "URL ของ OpenThai OCR ไม่ถูกต้อง"])
        }

        guard let jpegData = prepareVisionJPEG(from: imageURL, maxDimension: 1600) else {
            throw NSError(domain: "Wipa.SlideOCR", code: 2, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถเตรียมไฟล์ภาพสไลด์สำหรับ OCR ได้"])
        }

        let dataURL = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
        let model = settings.openThaiOCRModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = """
        Extract all text, headings, bullet points, numbers, charts, and tables from this presentation slide accurately in clean Markdown.
        Preserve Thai and English wording, numbers, currency, and technical terms verbatim.
        Return ONLY the extracted slide content with no extra commentary.
        """

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let apiKey = settings.openThaiOCRAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.timeoutInterval = 45

        let body: [String: Any] = [
            "model": model.isEmpty ? "iapp/openthai2.0-ocr-markdown" : model,
            "temperature": 0.0,
            "max_tokens": 1200,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url", "image_url": ["url": dataURL]]
                    ]
                ]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP error"
            throw NSError(domain: "Wipa.SlideOCR", code: 3, userInfo: [NSLocalizedDescriptionKey: "OpenThai OCR error: \(errText)"])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw NSError(domain: "Wipa.SlideOCR", code: 4, userInfo: [NSLocalizedDescriptionKey: "ไม่สามารถอ่านผลลัพธ์จาก OpenThai OCR ได้"])
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func prepareVisionJPEG(from imageURL: URL, maxDimension: CGFloat) -> Data? {
        guard let nsImage = NSImage(contentsOf: imageURL) else { return nil }
        var rect = NSRect(origin: .zero, size: nsImage.size)
        guard let cgImg = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }

        let origW = CGFloat(cgImg.width)
        let origH = CGFloat(cgImg.height)
        let scale = min(1.0, maxDimension / max(origW, origH))
        let targetW = max(1, Int(origW * scale))
        let targetH = max(1, Int(origH * scale))

        let rep: NSBitmapImageRep
        if scale < 0.99,
           let ctx = CGContext(
               data: nil,
               width: targetW,
               height: targetH,
               bitsPerComponent: 8,
               bytesPerRow: 0,
               space: CGColorSpaceCreateDeviceRGB(),
               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ) {
            ctx.interpolationQuality = .high
            ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
            guard let scaledCG = ctx.makeImage() else { return nil }
            rep = NSBitmapImageRep(cgImage: scaledCG)
        } else {
            rep = NSBitmapImageRep(cgImage: cgImg)
        }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }

    // MARK: - Engine 2: Apple Vision On-Device OCR (Thai + English, Offline, Zero Dependencies)

    private func recognizeWithAppleVision(imageURL: URL) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let nsImage = NSImage(contentsOf: imageURL) else {
                    continuation.resume(returning: "")
                    return
                }
                var rect = NSRect(origin: .zero, size: nsImage.size)
                guard let cgImage = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
                    continuation.resume(returning: "")
                    return
                }

                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["th-TH", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    let observations = request.results ?? []
                    let lines: [String] = observations.compactMap { obs in
                        obs.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    }.filter { !$0.isEmpty }
                    continuation.resume(returning: lines.joined(separator: "\n"))
                } catch {
                    continuation.resume(returning: "")
                }
            }
        }
    }
}

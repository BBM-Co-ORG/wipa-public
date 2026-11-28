# Changelog

การเปลี่ยนแปลงสำคัญทั้งหมดของโปรเจกต์ **Wipa (วิภา)** จะถูกบันทึกไว้ในไฟล์นี้ตามมาตรฐาน [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) และใช้ระบบเลขเวอร์ชันตาม [RELEASE_POLICY.md](docs/RELEASE_POLICY.md)

## [Unreleased]

## [0.3.1] - 2026-11-29

### Added
- **Separate Bilingual Public Documentation (English + Thai):**
  - [README.md](README.md) (English) & [README.th.md](README.th.md) (ภาษาไทย) with top language switcher links.
  - [docs/USER_GUIDE.md](docs/USER_GUIDE.md) (English) & [docs/USER_GUIDE.th.md](docs/USER_GUIDE.th.md) (ภาษาไทย).
  - Language-aware in-app Help links automatically open the matching English or Thai guide based on the active app language.

## [0.3.0] - 2026-11-29

### Added
- **Pro Quick Dictate Suite:**
  - **Hold-to-Talk & Double-Tap Hands-Free Lock:** Hold Right `⌥` (configurable to `Fn`, Right `⌘`, Right `⌃`) to speak and release to paste, or double-tap to lock hands-free mode with combo-key safety guard.
  - **App & Context-Aware Smart Tone + AI Prompt Mode:** Automatically detects active macOS app, window title, and text around cursor via Accessibility to adapt tone (Casual for LINE/Slack, Formal for Mail/Docs, Technical for IDEs/Terminals, Structured `AI Prompt` for interactive AI chats & agents).
  - **Voice Command Mode (Voice Edit Selection):** Highlight text in any app and speak an edit instruction to transform and replace it in place.
  - **Voice Snippets:** Multi-line template expansion with dynamic `{{date}}`, `{{time}}`, `{{weekday}}`, and `{{iso_date}}` variables (instant `<0.05s` exact match expansion).
  - **Fast Polish Mode (`เร็วสุด ⚡`):** Sub-second local cleanup for short utterances + fast model routing with latency badges on dictation history cards.
  - **Clipboard Preservation, `Esc` Cancel, Audio Earcons & Voice Auto-Submit:** Restores previous clipboard after `⌘V`, supports `Esc` cancel, plays gentle macOS earcons, and supports trailing `"ส่งเลย"` / `"send it"` auto-Enter submission.
- **Meeting Intelligence Upgrades:**
  - **System-Only Recording Mode & Live Audio Metering:** 3 aligned audio modes (`ไมค์+ในเครื่อง`, `ในเครื่อง`, `ไมค์`) with real-time RMS waveform metering for system audio.
  - **Local Voiceprint Speaker Diarization:** Offline Pyannote 3.0 + TitaNet speaker diarization (`POST /v1/transcribe_diarized`) separating `Speaker 1, 2, 3...` across all recording modes.
  - **Floating Meeting Mini-Bar:** Draggable Liquid Glass panel with auto-minimize main window, toggleable expand/collapse button, live slide thumbnail preview toast, and cancel recording with explicit confirmation.
  - **3-Mode Slide Capture + Global Hotkey (`⌥S`):** Full Screen (hiding Wipa), Selected Window, and interactive Drag-to-Crop (`screencapture -i -x`), plus live thumbnail strip in the recording card.
  - **Pluggable Slide OCR:** Supports **OpenThai OCR / Typhoon OCR** (Ollama / llama.cpp / vLLM OpenAI-compatible Vision API) with automatic fallback to **Apple Vision On-Device OCR**, feeding slide content into summaries, search, and `Ask Wipa`.
  - **1-Click Speaker Rename & Click-to-Seek Audio:** Rename any speaker across the entire transcript and summary in 1 click, and click any transcript or slide timestamp to jump playback immediately.
  - **1-Click Export & Follow-Up:** Copy for LINE/Slack, export Markdown with embedded slide assets to `~/Documents/WipaNotes`, draft follow-up emails in Apple Mail, and batch-send Action Items to Wipa Assistant.
- **Full Bilingual Thai / English UI & Native macOS Menu Bar:**
  - Live Thai / English interface switcher (`L10n`), bundled `en.lproj` + `th.lproj` and `CFBundleLocalizations` so native macOS system menus match cleanly with zero mixed languages.
  - Complete macOS Top Menu Bar (`⌘,`, `⌘1–⌘5`, `⌘I`, `⌘⇧E`, `⌘⇧R`, `⌘⇧H`, `⌘?`), built-in **Quick Guide & Shortcuts sheet (`⌘?`)**, [docs/USER_GUIDE.md](docs/USER_GUIDE.md), and [docs/BACKLOG.md](docs/BACKLOG.md).

## [0.2.0] - 2026-11-28

### Added
- **Brand Identity & Assets:** โลโก้ Frosted Crystal `Wi` ([Assets/AppIcon.icns](Assets/AppIcon.icns), [Assets/AppIcon.png](Assets/AppIcon.png)), เวกเตอร์ [Assets/WipaLogo.svg](Assets/WipaLogo.svg), [Assets/WipaMark-Mono.svg](Assets/WipaMark-Mono.svg), ไอคอน Menu Bar ขาวดำแบบ Monochrome Template และคู่มือ [docs/BRAND_GUIDE.md](docs/BRAND_GUIDE.md)
- **Liquid Glass & Quiet Luminance UI:** ระบบธีม [WipaTheme.swift](Sources/Wipa/Theme/WipaTheme.swift), หน้าต่างกระจกโปร่งแสงไร้ขอบ Titlebar, Sidebar แคปซูลกระจกเงา, ปุ่มไมค์ 3D Prism Orb, Floating Liquid Glass HUD พร้อมตัวเลือกโหมดสี (`ตามระบบ / สว่าง / มืด`) และระดับความใส 3 แบบ (`Quiet Glass / Liquid Gloss / Prism Crystal`)
- **Diagnostic Logger (`WipaLogger`):** บันทึกการทำงานและข้อผิดพลาดลง `~/Library/Logs/Wipa/wipa.log` + `OSLog` พร้อมหน้าต่างดู/คัดลอก/เปิดไฟล์ Log ในหน้าตั้งค่า
- **Customizable Global Hotkeys:** เลือกเปลี่ยนคีย์ลัดได้ในหน้าตั้งค่า (ค่าเริ่มต้นใหม่ `⌥D` พิมพ์เสียง และ `⌥A` ผู้ช่วยวิภา เพื่อไม่ชน `⌥Space` ของ ChatGPT Desktop) พร้อมแจ้งเตือนเมื่อคีย์ลัดชน

### Fixed
- **OpenThai 2.0 ASR Streaming Server:** Preload โมเดล ONNX ตั้งแต่เปิดเซิร์ฟเวอร์ (`/health` รายงาน `"ready": true`) และปิด WebSocket สมบูรณ์ (`code=1000`) หลังส่ง `is_final: true`
- **Long Dictation Reliability:** เพิ่มระบบหั่นไฟล์เสียงอัตโนมัติทีละ 45 วินาทีสำหรับ Apple Speech (แก้ปัญหาพูดเกิน 60 วินาทีแล้วได้ค่าว่าง), ล็อก `isBusy` กันกดอัดซ้อน, และเก็บข้อความดิบ/ไฟล์เสียงสำรองไว้เสมอเมื่อ LLM เกลาคำไม่สำเร็จ
- **Fail-Loud Config Validation:** แสดงแถบแจ้งเตือนชัดเจนเมื่อเลือก Provider ที่ยังไม่ได้ใส่ API Key หรือ CLI ไม่พร้อม พร้อมย่อข้อความ Error ของ CLI ให้อ่านง่าย
- **Narrow Window Layout:** แก้ปัญหาป้าย `แหล่งเสียง` โดนบีบแนวตั้ง, ปรับคอนทราสต์แถวที่เลือกบน Sidebar และป้องกันข้อความคีย์ลัดตัดบรรทัด

## [0.1.0] - 2026-11-28

### Added
- แอป Native macOS (Swift + SwiftUI) สำหรับ **Wipa (วิภา)** พร้อมแถบเมนู (Menu Bar) และแถบลอย (Floating HUD)
- **พิมพ์เสียง (Quick Dictate):** ถอดเสียงสด, เกลาคำตามสไตล์, คำศัพท์ส่วนตัว (My Vocabulary) และพิมพ์อัตโนมัติลงแอปที่เปิดอยู่ (`⌘V`)
- **บันทึก & สรุป (Voice Notes & Meetings):** อัดเสียงประชุมไร้บอท (`ScreenCaptureKit` ไมค์ + เสียงระบบ), แยกแทร็กผู้พูด, ปุ่มเก็บภาพสไลด์พร้อมแกลเลอรี, สรุปตามเทมเพลต, Action Items, Mind Map และแชทถาม-ตอบ Ask Wipa
- **ผู้ช่วยวิภา (Wipa Assistant):** สั่งงานด้วยเสียงและข้อความ เชื่อมต่อ Task Board, Apple Reminders, Apple Calendar, Mail, Markdown Notes, macOS Shortcuts และ Webhook
- รองรับ **OpenThai 2.0 ASR Streaming**, **OpenThai 2.0 LLM (Ollama/vLLM)**, **Claude Code CLI**, **Codex CLI**, **Gemini API**, **OpenAI API** และ **Apple Speech On-Device**
- เอกสาร [Platform Capability Matrix](docs/PLATFORM_MATRIX.md) และ [Release Policy](docs/RELEASE_POLICY.md)

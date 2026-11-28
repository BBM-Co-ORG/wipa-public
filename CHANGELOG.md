# Changelog

การเปลี่ยนแปลงสำคัญทั้งหมดของโปรเจกต์ **Wipa (วิภา)** จะถูกบันทึกไว้ในไฟล์นี้ตามมาตรฐาน [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) และใช้ระบบเลขเวอร์ชันตาม [RELEASE_POLICY.md](docs/RELEASE_POLICY.md)

## [Unreleased]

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

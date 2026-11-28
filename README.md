# Wipa (วิภา) — Voice Intelligence for macOS

**Wipa (วิภา)** เป็นแอป Native macOS ที่รวม 3 เวิร์กโฟลว์ด้านเสียงและผู้ช่วยอัจฉริยะไว้ในที่เดียว พร้อมโครงสร้างที่ออกแบบให้รองรับการขยายสู่ **Windows, Mobile และ Web** ในอนาคต

## ความสามารถหลัก
1. **พิมพ์เสียง (Quick Dictate — `⌥Space`):**
   - กดคีย์ลัดจากทุกแอปบน macOS พร้อมแถบลอย (Floating HUD) แสดงคำที่ถอดเสียงสด
   - เกลาคำอัตโนมัติ (ตัดคำฟุ่มเฟือย, แก้ประโยคที่พูดเปลี่ยนใจ, เลือกสไตล์การเขียน) ใช้คำศัพท์ส่วนตัว (My Vocabulary) และพิมพ์ลงช่องอัตโนมัติ (`⌘V`)
2. **บันทึก & สรุป (Voice Notes & Meetings — ไร้บอท):**
   - อัดเสียงประชุม **ไมค์ + เสียงระบบ (System Audio)** ผ่าน `ScreenCaptureKit` โดยไม่ต้องมีบอทเข้าห้องประชุม (ใช้ได้แม้ใส่หูฟัง)
   - แยกแทร็กเสียง **คุณ (ไมค์)** กับ **ผู้ร่วมประชุม (เสียงระบบ)**, กดปุ่ม **เก็บสไลด์** (ซ่อนหน้าต่าง Wipa อัตโนมัติ), สร้างสรุปตามเทมเพลต, Action Items, **Mind Map** และแชทถาม-ตอบ **Ask Wipa**
3. **ผู้ช่วยวิภา (Wipa Assistant — `⌥⇧Space`):**
   - สั่งงานด้วยเสียงหรือข้อความให้สร้างรายการงาน, เพิ่ม Apple Reminders, สร้างนัดใน Apple Calendar, ร่างอีเมล, บันทึกโน้ต Markdown, รัน macOS Shortcuts และส่ง Webhook (n8n / Make / Backend)

## เครื่องยนต์เสียงและ AI ที่รองรับ
- **ถอดเสียง (ASR):** OpenThai 2.0 ASR Streaming (WebSocket `/v1/live` เรียลไทม์, แยกโมเดลนอกแอป), Apple Speech On-Device, Gemini Multimodal, OpenAI Whisper
- **ประมวลผล/เกลาคำ/สรุป (LLM):** OpenThai 2.0 (Ollama / vLLM), Claude Code CLI (`claude -p`), Codex CLI (`codex exec`), Google Gemini API, OpenAI API และโหมด Local ออฟไลน์

## การสร้างและเปิดใช้งาน (macOS 14+)

```bash
./scripts/build-app.sh
open build/Wipa.app
```

### ติดตั้งและรัน OpenThai 2.0 ASR Streaming (เก็บไฟล์โมเดลแยกนอก repo และนอก `.app`)

```bash
./scripts/setup-openthai-asr.sh
./scripts/run-openthai-asr.sh
```

> ข้อมูลผู้ใช้ API Key ไฟล์เสียง และโมเดล OpenThai ถูกเก็บแยกไว้นอกโฟลเดอร์โปรเจกต์ที่ `~/Library/Application Support/Wipa/` เพื่อไม่ให้ไฟล์ขนาดใหญ่หรือความลับติดขึ้น Git

## เอกสารเพิ่มเติม
- [Brand Identity & UI Design Guide (Quiet Luminance)](docs/BRAND_GUIDE.md)
- [Platform Capability Matrix (macOS / Windows / iOS / Android / Web Desktop & Mobile)](docs/PLATFORM_MATRIX.md)
- [Versioning & Release Policy (Private → Public Workflow)](docs/RELEASE_POLICY.md)
- [Changelog](CHANGELOG.md)

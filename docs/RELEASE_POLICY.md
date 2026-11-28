# Wipa (วิภา) — Versioning & Release Policy

เอกสารนี้เป็นกติกากลางร่วมกันสำหรับการกำหนดเลขเวอร์ชัน การแตกสาขา การจัดการ Private vs Public Repository และขั้นตอนปล่อย Release ของโปรเจกต์ **Wipa (วิภา)**

---

## 1. โครงสร้าง 2 Repository (Private Dev vs Public Release)

| Repository | Git Remote Name | บทบาท | สิ่งที่อยู่ใน Repo |
| :--- | :---: | :--- | :--- |
| `https://github.com/BBM-Co-ORG/wipa` | `origin` | **Private (Source of Truth)** | โค้ดพัฒนาทั้งหมด, ประวัติ commit เต็ม, ฟีเจอร์ทดลอง (WIP), เอกสารภายใน |
| `https://github.com/BBM-Co-ORG/wipa-public` | `public` | **Public (Curated Releases)** | เฉพาะโค้ด/เอกสาร/ไบนารีที่ผ่านการคัดกรองแล้ว ปล่อยเป็นระยะตามรอบ Release (ไม่ดันประวัติ commit ภายในขึ้นไป) |

### กติกาเหล็กสำหรับ `wipa-public`
1. **ห้าม `git push public main` ตรงๆ จากประวัติ Private:** เพื่อป้องกันไม่ให้ข้อความ commit ภายใน, พาธเครื่องส่วนตัว หรือไฟล์ทดลองในประวัติเก่าหลุดออกสู่สาธารณะ
2. **ปล่อยเป็น Clean Squashed Snapshot ต่อ Release เท่านั้น:** 1 Release บน `wipa-public` = 1 Commit สะอาดๆ (เช่น `Release v0.2.0`) พร้อม Tag `v0.2.0` และ Release Notes จาก `CHANGELOG.md`
3. **แยกไฟล์ลับและไฟล์ใหญ่ไว้นอก Repo เสมอ:** โมเดล AI (`*.onnx`, `*.nemo`, `*.gguf`), API Keys, ไฟล์เสียง และไฟล์ใน `docs/internal/` (ถ้ามีในอนาคต) จะถูกตัดออกอัตโนมัติ

---

## 2. รูปแบบเลขเวอร์ชัน (Version Numbering Scheme)

ใช้มาตรฐาน **Semantic Versioning 2.0 (SemVer)** คู่กับ **Build Number** สำหรับ macOS/Mobile:

```
<MAJOR>.<MINOR>.<PATCH>[-<CHANNEL>.<NUM>]   +   Build <YYYYMMDDNN>
```

### ความหมายของแต่ละหลัก
- **`MAJOR`** (เช่น `1.0.0` → `2.0.0`): เปลี่ยนสถาปัตยกรรมใหญ่ หรือเปลี่ยนรูปแบบข้อมูล/API ที่ไม่เข้ากันกับเวอร์ชันเดิม (Breaking Changes)
- **`MINOR`** (เช่น `0.1.0` → `0.2.0`): เพิ่มฟีเจอร์ใหม่สำคัญ หรือยกเครื่อง UX/UI โดยยังใช้งานกับข้อมูลเดิมได้
- **`PATCH`** (เช่น `0.1.0` → `0.1.1`): แก้บั๊ก, ปรับประสิทธิภาพ, ปรับข้อความเล็กน้อย (ไม่เปลี่ยนสคีมาข้อมูล)
- **`Build Number` (`CFBundleVersion`)**: ใช้รูปแบบ **`YYYYMMDDNN`** (เช่น `2026112801`, `2026112802`) เพื่อ:
  - ค่าเพิ่มขึ้นเรื่อยๆ เสมอ (รองรับระบบ Auto-Update / Sparkle / App Store / TestFlight)
  - มองเห็นวันที่บิลด์และลำดับบิลด์ของวันนั้นได้ทันที

### ตัวอย่างเลขเวอร์ชันและ Git Tag
| ประเภท | Version (`VERSION` file) | Git Tag | ปลายทาง |
| :--- | :--- | :--- | :--- |
| Internal Alpha (ระหว่างพัฒนา) | `0.2.0-alpha.1` | `v0.2.0-alpha.1` | Private (`origin`) เท่านั้น |
| Public Preview / Beta | `0.2.0-beta.1` | `v0.2.0-beta.1` | Private + (เลือกปล่อย `public` เป็น Pre-release ได้) |
| Release Candidate (แช่แข็งฟีเจอร์) | `0.2.0-rc.1` | `v0.2.0-rc.1` | Private (ทดสอบขั้นสุดท้าย) |
| Stable Release | `0.2.0` | `v0.2.0` | Private (`origin`) + **Public (`public`)** |
| Hotfix / Patch | `0.2.1` | `v0.2.1` | Private (`origin`) + **Public (`public`)** |

---

## 3. แผน Milestone เลขเวอร์ชันของ Wipa (0.x → 1.0)

ในช่วง `0.x.y` ถือเป็นช่วงพัฒนาและทดลองปรับโครงสร้างก่อนเปิดโปรดักชันเต็มรูปแบบ:
- **`v0.1.x`** — Foundation macOS Prototype (พิมพ์เสียง, ประชุมไร้บอท + สไลด์, ผู้ช่วยวิภา, OpenThai 2.0 ASR, CLI/API Backends)
- **`v0.2.x`** — Streamlined Wipa UX/UI, Local/Developer Code Signing, และความเสถียรระดับใช้งานจริงทุกวัน
- **`v0.3.x`** — Shared Backend Sync & Web Companion (Desktop + Mobile Web)
- **`v0.4.x`** — Cross-Platform Desktop (Windows + macOS) และเตรียม Mobile App
- **`v1.0.0`** — First Production Public Release (สคีมานิ่ง, ตัวติดตั้งที่ Sign/Notarize เรียบร้อย, เอกสารสมบูรณ์)

---

## 4. แหล่งความจริงเดียวของเลขเวอร์ชัน (Single Source of Truth)

- เก็บเลขเวอร์ชันไว้ที่ไฟล์ **`VERSION`** ที่รากโปรเจกต์เพียงจุดเดียว (ปัจจุบันคือ `0.1.0`)
- สคริปต์ [scripts/build-app.sh](../scripts/build-app.sh) จะอ่านไฟล์ `VERSION` ไปใส่ใน `CFBundleShortVersionString` และสร้าง `CFBundleVersion` (`YYYYMMDDNN`) ให้ `Wipa.app` โดยอัตโนมัติ
- เวลา Bump Version ให้แก้แค่:
  1. ไฟล์ `VERSION`
  2. หัวข้อใหม่ใน `CHANGELOG.md`
  3. Commit + สร้าง Git Tag `v<VERSION>`

---

## 5. Checklist ก่อนปล่อย Release ขึ้น `wipa-public`

- [ ] อัปเดตไฟล์ `VERSION` และ `CHANGELOG.md` ตรงกันแล้ว
- [ ] คอมไพล์ `./scripts/build-app.sh release` ผ่านและตรวจ `plutil -lint` ผ่าน
- [ ] ไม่มี API Key, Token, พาธเครื่องส่วนตัวที่อ่อนไหว หรือไฟล์โมเดลขนาดใหญ่ใน Git Tree
- [ ] ไม่มีชื่อเครื่องหมายการค้าบุคคลที่สามที่ไม่ได้รับอนุญาตใน UI/Prompt/Docs
- [ ] รันสคริปต์ตรวจทานแบบ Dry-run ก่อนปล่อยจริง:
  ```bash
  ./scripts/prepare-public-release.sh --dry-run
  ```
- [ ] เมื่อตรวจสอบรายการไฟล์สะอาด 100% แล้ว จึงรันปล่อยจริงพร้อม Tag:
  ```bash
  ./scripts/prepare-public-release.sh --push
  ```

---

## 6. แนวทางการ Commit, Branch และ Git Worktree ระหว่างพัฒนา

| สถานการณ์ | แนวทางที่ใช้ | เหตุผล |
| :--- | :--- | :--- |
| **งานเล็ก–กลาง, ปรับ UI, แก้บั๊ก 1–3 เรื่องในรอบเดียว** | ทำบน `main` แล้ว **แยก Commit ทีละเรื่อง** ตาม Conventional Commits (`feat(...)`, `fix(...)`, `docs(...)`, `chore(...)`) | เดินงานไว ไม่เสียจังหวะสลับสาขา และยัง `git revert` ย้อนเฉพาะเรื่องได้ง่าย |
| **ฟีเจอร์ใหญ่ / เปลี่ยนโครงสร้างเสี่ยงพังของเดิม** *(เช่น ย้ายไป Tauri v2, เพิ่ม Backend Sync, เปลี่ยน Schema ข้อมูล)* | แตก **Feature Branch** (เช่น `feat/backend-sync`, `refactor/tauri-v2`) | รักษา `main` ให้คอมไพล์ผ่านและเปิดใช้งานได้ตลอดเวลา พอทดสอบผ่านค่อย Merge กลับ `main` |
| **ทำ 2 งานใหญ่พร้อมกันแบบขนาน** *(เช่น รัน Agent ทำ Web App ควบคู่กับทดสอบ/แก้ macOS App)* | แยก **Git Worktree** | แต่ละงานมีโฟลเดอร์บิลด์แยกอิสระ ไม่ต้องคอย `git stash` หรือคอมไพล์ทับกัน |

### กติกาเสริมสำหรับการแยก Commit
- **1 Commit = 1 เรื่องที่คอมไพล์ผ่าน:** แม้ใน 1 คำสั่งจะขอหลายเรื่องพร้อมกัน ให้แยก commit ตามลำดับ dependency (เช่น แก้ Model/Service ก่อน แล้วค่อยตามด้วย UI) เพื่อไม่ให้มี commit กลางทางที่บิลด์ไม่ผ่าน
- **เขียนข้อความ Commit ให้ไล่ประวัติได้ทันที:** ใช้รูปแบบ `<type>(<scope>): <สรุปสั้น>` เช่น `feat(ui): ...`, `fix(asr): ...`, `docs(policy): ...`, `chore(release): ...`


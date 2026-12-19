# บันทึกการเปลี่ยนแปลง (Changelog)

รายการใหม่อยู่บนสุด · ⚠️ = กระทบข้อมูลใน Firebase หรือทีม WebApp

---

## 2026-12-19 — แก้ UI: แป้นพิมพ์ · การเปลี่ยนหน้า · ไอคอน login

- `HeroPage`: ซ่อนปุ่มล่าง (`BottomCta`) ตอนแป้นพิมพ์เปิด ไม่ลอยตามแป้นพิมพ์มาบังช่องกรอก · ปัดหน้าลงเพื่อปิดแป้นพิมพ์
- เปลี่ยนหน้าแบบเดียวกันทั้งแอป: เลื่อนเข้าจากขวา (`pageTransitionsTheme` ใน `app_theme.dart`) · `smoothRoute` ใช้ theme แทน fade + เลื่อนขึ้น
- `HeroHeader`: เนื้อหากว้างเต็ม Hero → มาสคอต/ไอคอนในหน้า login และลืมรหัสผ่านอยู่กลางจอ

---

## 2026-12-16 — UI ใหม่ "Hero A" + ชุดสี A (ฟ้าสด + แดดเหลือง) ⚠️

ทำตาม `Docs/UI/CLAUDE_UI_TASK.md` ทุก Phase · รายละเอียด/จุดที่ต่างจาก mockup: `Docs/UI/UI_Implementation_Notes.md`
**ยังไม่ได้รัน `flutter pub get` / `flutter analyze` / ทดสอบบนเครื่อง** (เครื่องที่เขียนโค้ดไม่มี Flutter SDK)

- ชุดสี A ใน `app_tokens.dart` (+ warm / highlight / success) · Android splash = พื้นฟ้า
- package ใหม่ `flutter_svg` · ภาพวาด/มาสคอตใน `assets/svg/` (`lib/sak_art.dart`)
- component กลาง `lib/hero_kit.dart` · แถบล่างปุ่มสแกนกลาง (`navbar.dart`) · demo `lib/dev/hero_kit_gallery_main.dart`
- แก้หน้า 01–05, 10–16, 18, 20–29 · ตัดทางเข้าหน้า "ตรวจผ้าในเครื่อง" (ไฟล์ยังอยู่)
- ⚠️ Firestore: `USER.Saved_dorm_ids` (array ของ Dormitory_ID) — หอพักที่บันทึก
- ⚠️ REPORT: `Report_image` (URL) เมื่อแนบรูป → อัปโหลดไป **Supabase Storage bucket `reports`** (ต้องสร้าง bucket + policy ก่อน)
- หน้าใหม่: รายการคิวของฉัน (`my_queues_screen.dart`) · PromptPay หน้าเต็ม · เติมเงินสำเร็จ

---

## 2026-12-07 — ESP32: ตั้งโหมดซักเร็วที่สุดตอนเริ่มซัก

### ESP32 — ต้อง upload ใหม่ · ยังไม่ได้ทดสอบกับบอร์ด
- รีเลย์ใหม่ 2 ตัว: GPIO25 = ปุ่มปรับรอบซัก · GPIO26 = ปุ่มปรับรอบปั่น
- เริ่มซัก: Power → รอ 1.5 วิ → ปรับรอบซัก ×3 → ปรับรอบปั่น ×3 → Start (กดครั้งละ 0.3 วิ เว้น 0.7 วิ · ใช้เวลาเพิ่ม ~6 วิ)
- ค่าปรับได้ด้านบน `performStartSequence()`: `MODE_WASH_PRESSES`, `MODE_SPIN_PRESSES`, `MODE_PRESS_MS`, `MODE_PRESS_GAP_MS`, `POWER_ON_SETTLE_MS`
- คำสั่ง Serial ใหม่: `mode` (ตั้งโหมดอย่างเดียว) · `r3` / `r4` (กดปุ่มรอบซัก/รอบปั่น 1 ครั้ง)

---

## 2026-12-06 — เครื่องจริง: Hitachi SF-100HJ ฝาบน 10 กก. ⚠️

- ใหม่ `tools/firestore_migration/washer_model.js` — สร้าง WASHER_BRAND "Hitachi" + WASHER_TYPE "ฝาบน 10 กก." (Capacity_kg 10) แล้วผูกกับเครื่องที่ 1 (`9RQXPbPJWmp9GGpsFQUw`) · dry-run ก่อน, `--apply` เขียนจริง · ยังไม่ได้รัน
- ไม่แก้ Samsung / ฝาบน 14 กก. เดิม (เครื่อง "test 1" ยังใช้)
- README ของ ESP32 ระบุรุ่นเครื่องและน้ำหนักบนโหลดเซลล์

---

## 2026-12-06 — ESP32: แก้ "มีผ้า" ค้างหลังวางเครื่องบนโหลดเซลล์

### ESP32 — ต้อง upload ใหม่ · ยังไม่ได้ทดสอบกับบอร์ด
- อาการจริง: หลัง `setup` ถังว่างอ่านได้ 49 g (เกณฑ์ 20 g) → ขึ้น "มีผ้า" ตลอด · สาเหตุ: โหลดเซลล์ยืดตัว (creep) หลังรับเครื่อง ~50 kg ค่าลอยเร็วกว่าที่ auto-zero เดิมแก้ทัน พอเกินเกณฑ์ก็ค้างเป็นมีผ้า (auto-zero ไม่ทำงานตอนมีผ้า)
- auto-zero ใหม่: ตามศูนย์ทีละนิดทุก 1 วิ (τ ≈ 20 วิ) เมื่อค่านิ่งและอยู่ในช่วง "ไม่มีผ้า" · ของที่วางลงทันทียังถูกจับเป็นผ้าตามเดิม
- `setup` ตั้งเกณฑ์ = noise × 1.5 ต่ำสุด 40 g (เดิม 20 g) · เกิน 60 g เตือนว่าถุงเท้าอาจจับไม่ได้

---

## 2026-12-02 — ESP32: คำสั่ง `setup` หลังวางเครื่องซักผ้าบนโหลดเซลล์

### ESP32 (`Sakphajao_ESP32.ino`) — ต้อง upload ใหม่ · ยังไม่ได้ทดสอบกับบอร์ด
- คำสั่ง Serial ใหม่ `setup` พาทำ 3 ขั้น: ถังว่าง `ok` → tare (ศูนย์รวมน้ำหนักเครื่อง) · ใส่ของรู้น้ำหนัก พิมพ์ kg → คาลิเบรต + แก้ทิศสายกลับอัตโนมัติ (`any` = แก้ทิศอย่างเดียว) · เอาของออก `ok` → วัด noise ตั้งเกณฑ์มีผ้า (20–500 g) · `cancel` ยกเลิก
- ระหว่าง setup หยุดตัดสินมีผ้า/ไม่มีผ้า และหยุด auto-zero (ไม่ส่ง Clothes_detected ผิด ๆ)
- Auto-zero ที่ขยับเกิน 1 kg พิมพ์เตือนให้ใช้ `setup` (เจอจริง: `Auto-zero -11293 g` หลังวางเครื่อง)
- `tareScale()` คืนค่าสำเร็จ/ไม่สำเร็จ · แยก `measureNoise()` ใช้ร่วมกับคำสั่ง `noise`
- เอกสาร: README ของ ESP32, TEST_PLAN ข้อ C3

---

## 2026-11-30 — หน้าจองคิวระดับหอเป็นหน้าเต็มจอ

- ใหม่ `lib/dorm_booking_screen.dart` (`DormBookingScreen`) แทน bottom sheet `showDormBookingSheet` — ดีไซน์การ์ดซ้อน ขั้นที่ 1: "ถ้าจองตอนนี้ ได้คิวที่ N | ซักได้ประมาณ HH:MM น." + ชื่อเครื่องที่ระบบเลือก, การ์ดเลือกจำนวนเครื่อง, กติกา, ปุ่ม "ยืนยันจองคิว" ล่างจอ
- เปิดด้วย `openDormBooking()` จากการ์ดจองคิวในหน้าหอ และปุ่มจองในหน้าคิว · จองสำเร็จ → แทนที่ด้วยหน้าคิวของเครื่องที่ได้ (ย้อนกลับแล้วกลับหน้าเดิม)
- ตรรกะจองไม่เปลี่ยน (`DormBookingService.preview` / `book` เหมือนเดิม)

---

## 2026-11-30 — UI แบบ 4 (การ์ดซ้อนตามขั้นตอน) · เขียนโค้ดแล้ว ยังไม่ได้ทดสอบ

แผน: `Docs/Queue/Queue_UI_Plan_Stepper.md` · commit แยกตามเฟส

### เฟส 1 — token กลาง + navy ทั้งแอป
- ใหม่ `lib/app_tokens.dart`: `AppColors`, `AppText` (Display 64/700 tabular), `AppSpace`, `AppRadius`, `AppShadow`, `AppMotion` (เคารพ "ลดการเคลื่อนไหว"), `SakTokens` (ThemeExtension light/dark) + `context.sak`
- `AppConstants.primaryColor` Cyan #0891B2 → navy #101725 · `accentColor` → #204A87 · พื้นหลัง #F5F7FA · มุมการ์ด 14 → 20 · มุมปุ่ม 12 → 14
- เพิ่ม `AppConstants.primaryOf(context)` (พื้นที่มีตัวอักษรขาว · dark #204A87) และ `primaryTextOf(context)` (ตัวอักษร/ไอคอน · light #204A87 · dark #9DB7E0) แทนที่การใช้ `primaryColor` ตรง ๆ 96 จุดใน 20 ไฟล์ (เหลือหมุดบนแผนที่ 1 จุด)
- `_buildTheme`: colorScheme primary light #101725 / dark #9DB7E0, ปุ่ม ElevatedButton dark #204A87 + ตัวอักษรขาว, ลงทะเบียน `SakTokens`
- Splash Android `splash_background` #EEF8FB → #F5F7FA
- `ui_tokens.dart` อ่านค่าจาก token กลาง + แก้สีที่ไม่ผ่าน AA (ชิปพักเครื่อง 3.7:1, ตัวอักษรรองบนพื้นเทา 4.4:1)

### เฟส 2 — แยกการตัดสินสถานะหน้าคิว
- ใหม่ `lib/queue_view_state.dart`: `QueueMode` (9 สถานะ) + `QueueViewState.compute()` ฟังก์ชันบริสุทธิ์ คัดลอกเงื่อนไขจาก `queue_screen.dart` ตรงตัว (ไม่เปลี่ยนกติกาคิว)
- ใหม่ `test/queue_view_state_test.dart` (15 เคส: ครบ 9 สถานะ + ลำดับความสำคัญ + ค่าเก่าแบบ string) · รัน `flutter test test/queue_view_state_test.dart`
- `queue_screen.dart` ใช้ `QueueViewState` แทนโค้ดเดิม (หน้าตาเหมือนเดิม)

### เฟส 3 — component ใหม่ (ยังไม่ได้ใช้ในหน้าจริง)
- ใหม่ `lib/step_stack.dart`: `StepStack`, `DoneStepTab`, `StepCard` (preview / committed / action / paused), `StepCardTitle`, `PeekLayers`, `StatSplit`, `CountdownText`, `StepProgressBar`, `NoteRow`, `StepChip`, `StackSkeleton`, `SecondTicker`, `formatMmss`
- ใหม่ `lib/app_buttons.dart`: `PrimaryButton`, `SoftButton`, `DangerButton`, `UrgentButton` (วงกระพริบ · นิ่งเมื่อลดการเคลื่อนไหว), `InlineLinkButton`, `BottomActionBar` — ทุกปุ่มสูง ≥ 44
- ย้าย `_buildTheme` จาก `main.dart` → `lib/app_theme.dart` (`buildAppTheme`) เพื่อใช้ร่วมกับ gallery
- ใหม่ `lib/dev/queue_gallery_main.dart` → `flutter run -t lib/dev/queue_gallery_main.dart`
- ใหม่ `test/step_stack_test.dart`: 360×640 · light/dark · 4 บทบาท · ตัวอักษร 100%/130% ต้องไม่ล้น + ปุ่มสูง ≥ 44

### เฟส 4–5 — หน้าคิวใช้การ์ดซ้อนตามขั้นตอนทุกสถานะ (รวมเป็น commit เดียว)
- `queue_screen.dart` เขียนใหม่: `QueueScreen` (ต่อ Firebase) + `QueueView` (แสดงผลอย่างเดียว ใช้ใน gallery ได้)
- การ์ดหน้า 4 บทบาท: preview ขาว (1, 2, 3, 6a) · committed กรมท่า (4, 5, 6b) · action วงเหลือง + นับถอยหลัง + ปุ่มกระพริบ (7) · paused ขอบประ (8, 9)
- (2)/(3) แสดง "ถ้าจองตอนนี้ ได้คิวที่ N · ซักได้ HH:MM" จาก `DormBookingService.preview()` (ค่าจริงตามที่ระบบจะเลือก — D3) · บอกชื่อเครื่องถ้าระบบเลือกเครื่องอื่น
- (8) ปุ่ม "ดูเครื่องอื่นในหอ" → หน้าหอ · ถ้าจองไว้บอก "คุณยังอยู่ในคิวที่ N"
- (9) ปุ่ม "ลองใหม่" สร้าง stream ใหม่ · WASHER stream error ไม่ค้างที่ loading แล้ว · กำลังโหลด = โครงสำรับ (skeleton)
- dialog ยกเลิกคิวใหม่ (ปุ่ม "อยู่ในคิวต่อ" เด่น) · ปุ่มยกเลิกในขั้นถึงคิวสูง 44 (เดิม 40)
- gallery: `flutter run -t lib/dev/queue_gallery_main.dart` → เลือกดูได้ทุกสถานะ
- `WashScreen` รับ `bookedAt` / `turnAt` (ส่งจากหน้าคิว)

### เฟส 6 — หน้าซักเป็นขั้นที่ 4
- `wash_screen.dart`: `StepStack` (เปิดจากหน้าคิวเห็นแถบ ✓ จองคิวแล้ว / รอคิวเสร็จ · สแกน QR ตรงไม่แสดงขั้น) · การ์ดหน้า `StepCard` (กำลังซัก = กรมท่า, ก่อนเริ่ม = ขาว) · `StepChip` · ปุ่มล่าง `BottomActionBar` · ลิงก์แจ้งปัญหาสูง 44 (เดิม 36)

### เฟส 7 — เก็บงาน
- ลบ `lib/ui_tokens.dart` (ย้าย `RoundIconButton` ไป `app_buttons.dart`, ที่เหลือใช้ `context.sak` / `AppColors`)
- skeleton ไม่วิ่งแสงเมื่อเปิด "ลดการเคลื่อนไหว"
- `Queue_Function.md` ข้อ 12 (โครงหน้าจอ + gallery)
- ⚠️ ยังไม่ได้รัน `flutter analyze` / `flutter test` / ทดสอบบนมือถือ — ดูเช็กลิสต์ในแผน

---

## 2026-11-30 — ดีไซน์ใหม่หน้าคิว + หน้าซักผ้า (Clean & Soft)

### แอป (UI อย่างเดียว ไม่กระทบข้อมูล)
- ใหม่ `lib/ui_tokens.dart` — สี/เงา/ปุ่มกลม/แถบ progress/ชิป/`Ticker` ที่ใช้ร่วมกัน
- `queue_screen.dart` เขียนใหม่: แถบบน (ย้อนกลับ · "คิว · ชื่อเครื่อง ▾" · ช่วยเหลือ) → "ขั้นที่ N จาก 4" + ขั้นที่ผ่านแล้วพร้อมเวลา → การ์ดกรมท่าขั้นปัจจุบัน (รอคิว: คิวของคุณ | ซักได้ประมาณ · ถึงคิว: ขอบเหลือง + นับถอยหลัง · พักเครื่อง · ว่าง · คิวเต็ม · ใช้ไม่ได้) → ผ้าในเครื่อง (น้ำหนัก/ความจุ) → ปุ่มล่างเฉพาะสิ่งที่ทำได้
- `wash_screen.dart`: การ์ดกรมท่า "เหลือเวลา" + ไทม์ไลน์ เริ่มซัก → กำลังซัก → แจ้งเตือนล่วงหน้า → ซักเสร็จ → เอาผ้าออกภายใน · ก่อนเริ่มแสดงไทม์ไลน์ "ถ้าเริ่มตอนนี้" · ปุ่ม "กลับหน้าแรก"/"เริ่มซักผ้า" + ลิงก์แจ้งปัญหา
- ลบ widget เก่าในหน้าคิว (`_QueueSwitcher`, `_CountdownRing`, `_StepTracker`, `_QueueStrip`, `_LiveClothesCard` ฯลฯ)

---

## 2026-11-29 — Phase 3 แจ้งเตือน + ตัวจำลอง ESP32 + ร่าง Security Rules

### ESP32 (`Sakphajao_ESP32.ino`) — ยังไม่ได้ทดสอบกับบอร์ด
- แจ้ง "อีกประมาณ X จะถึงคิว" ทุกคิวที่ ETA ≤ 10 นาที (สาธิต 30 วิ) ครั้งเดียว (`Queue_notified_ahead`) — ทำตอนกำลังซักด้วย
- แจ้ง "อีกประมาณ X จะซักเสร็จ" ครั้งเดียวต่อรอบ (เฉพาะรอบที่ยาวกว่าเวลาแจ้งล่วงหน้า)
- "ถึงคิวของคุณแล้ว! {ชื่อเครื่อง}"
- หมดเวลาคิว: อ่านเอกสารซ้ำก่อนลบ (เริ่มซักแล้ว/จองใหม่ → ไม่ลบ)
- เวลาเอาผ้าออก 5 นาที (สาธิต 30 วิ): เอาออกก่อน → เดินคิวทันที · ครบแล้วผ้ายังอยู่ → แจ้งเจ้าของผ้า + เจ้าของหอ + คิวถัดไป
- ค่าใหม่ `NOTIFY_AHEAD_SECONDS` · ฟังก์ชัน `projectStarts()` (สูตรเดียวกับแอป)

### แอป
- ไอคอนแจ้งเตือน `queue_soon` / `wash_soon` · ข้อความซักเสร็จบอกเวลาเอาผ้าออก
- ปุ่ม "ยกเลิกทั้งหมด" ในคิวของฉัน · แถบสลับเครื่องในหน้าคิว
- สแกน QR / กรอกรหัสเครื่องที่มีคิวอยู่ (และเราไม่ใช่คิวแรก) → ขึ้นข้อความทันที แล้วกลับหน้าหลัก (`lib/washer_access.dart`) · เดิมต้องกดเริ่มซักก่อนถึงจะแจ้ง

### เครื่องมือ
- ใหม่ `tools/esp32_simulator/sim.js` — จำลอง ESP32 ฝั่ง Firebase ทั้งหมด (คิว, ปิดรอบ, แจ้งเตือน + FCM, ผ้า, RTDB) ใช้ทดสอบตอนไม่มีบอร์ด · ห้ามรันพร้อม ESP32

### Security Rules (Phase 4) — ยังไม่ deploy
- ร่าง `firestore.rules.proposed` (สมมติ ADMIN/OWNER doc ID = Auth UID) · ข้อจำกัดเรื่องยอดเงินเขียนไว้ในไฟล์

### เอกสาร
- `Docs/Queue/Queue_Function.md`: สถานะ Phase 3–4 + เช็กลิสต์ "ทดสอบรวม Phase 1–3 (ด้วยตัวจำลอง)"
- `Firebase_Structure`: NOTIFICATION.type เพิ่ม `queue_soon`, `wash_soon`

---

## 2026-11-29 — `Washer_status` เปลี่ยนจากข้อความเป็นตัวเลข ⚠️

### ค่าใหม่

| ค่าเดิม (string) | ค่าใหม่ (number) | ความหมาย |
|---|---|---|
| `"ready"` | `0` | ว่าง พร้อมใช้งาน |
| `"busy"` | `1` | กำลังซัก |
| `"maintenance"` | `2` | ปิดปรับปรุง |
| `"offline"` | `3` | ขาดการเชื่อมต่อ |

### เหตุผล
- WebApp เขียนเป็น `'0'` / `'2'` อยู่แล้ว → แอปมือถือไม่รู้ว่าเครื่องปิดปรับปรุง ใช้ตัวเลขเป็นมาตรฐานเดียวกันทั้งระบบ
- รูปแบบเดียวกับ `Queue_status` (0–3)

### กติกาช่วงเปลี่ยนผ่าน
- **เขียน**: เป็น number เสมอ (แอป / ESP32)
- **อ่าน**: รับได้ทั้ง `1`, `"1"` และค่าเก่า `"busy"` → ข้อมูลเก่าและข้อมูลจาก WebApp ยังใช้ได้ระหว่างย้ายข้อมูล
- ค่าว่าง / ค่าที่ไม่รู้จัก → ถือเป็น `0` (ว่าง)

### ไฟล์ที่แก้

| ส่วน | ไฟล์ | เปลี่ยนอะไร |
|---|---|---|
| แอป | `lib/constants.dart` | เพิ่ม `washerReady/Busy/Maintenance/Offline`, `washerStatusOf()`, `washerBusyValues` |
| แอป | `lib/wash_screen.dart` | เริ่มซักเขียน `1` · `initialStatus` เปลี่ยนเป็น `int` |
| แอป | `lib/washer_service.dart` | ปิดรอบเขียน `0` |
| แอป | `lib/app_provider.dart` | query เครื่องที่กำลังซักใช้ `whereIn: washerBusyValues` |
| แอป | `lib/home_screens.dart`, `lib/history_screens.dart` | "กำลังดำเนินการ" query ด้วย `Current_User_ID` อย่างเดียวแล้วกรองสถานะในแอป (ไม่ต้องสร้าง composite index) |
| แอป | `lib/dormitory_detail_screen.dart`, `lib/queue_screen.dart`, `lib/scan_screen.dart`, `lib/manual_entry_screen.dart`, `lib/laundry_sensor_screen.dart`, `lib/clothes_inside_banner.dart`, `lib/dorm_booking_service.dart`, `lib/usage_limit.dart` | อ่านผ่าน `AppConstants.washerStatusOf()` |
| ESP32 | `Hardware Code/Sakphajao_ESP32/Sakphajao_ESP32.ino` | เพิ่ม `WASHER_READY..OFFLINE`, `washerStatusOf()` (อ่าน integer/double/string) · ปิดรอบเขียน `integerValue 0` |
| ข้อมูล | `Firebase_Structure` | `Washer_status: "number"` + ความหมาย 0–3 |
| เอกสาร | `Docs/System/SYSTEM_OVERVIEW.md` | ready/busy → 0/1 |
| สคริปต์ | `tools/firestore_migration/washer_status.js` (ใหม่) | แปลงข้อมูลจริง dry-run → `--apply` + สำรอง `backup-status-*.json` |
| สคริปต์ | `tools/firestore_migration/washer_count.js` | นับ maintenance ทั้ง `2`, `"2"`, `"maintenance"` |

### สิ่งที่ต้องทำต่อ
- [ ] รัน `node washer_status.js` → `node washer_status.js --apply` (ตอนเครื่องไม่ได้ซัก)
- [ ] `flutter analyze` + upload ESP32 ใหม่
- [ ] แจ้งทีม WebApp: เขียนเป็น number (ไม่ใช่ string) และอ่านให้รองรับทั้งสองแบบช่วงเปลี่ยนผ่าน · ปุ่มเปลี่ยนสถานะต้องกดไม่ได้เมื่อ `Washer_status = 1`
- [ ] หลังทุกฝ่ายเขียนเป็น number แล้ว → ลบการรองรับค่าเก่า (`"busy"` ฯลฯ) ได้ (ไม่บังคับ)

---

## 2026-11-29 — Phase 2: กติกาใช้ต่อเนื่อง 5 ชม. ให้ครบ
- หน้าคิว: สถานะ "☕ เครื่องกำลังพัก" + นับถอยหลัง · เวลาที่จะได้ซัก "ซักได้ประมาณ HH:MM น." รวมช่วงพัก · ช่องคิวแสดงเวลา/☕
- หน้าหอพัก: การ์ดเครื่อง "พักเครื่อง · ถึง HH:MM น." · การ์ดจอง "ซักได้เร็วสุด HH:MM"
- คิวของฉัน (หน้าแรก): เรียงตามเวลาที่จะได้ซัก
- ESP32: อ่าน `Run_streak_seconds`, `Last_cycle_end_at`, `Washer_duration` → ไม่เปิดคิวระหว่างพัก + แจ้งคิวแรกครั้งเดียว
- รายการทดสอบ T1–T10 อยู่ใน `Docs/Queue/Queue_Function.md` (Phase 2)

## 2026-11-29 — Load cell: ตรวจผ้าชิ้นเล็ก (ถุงเท้า 1 ข้าง) + อัปเดตเร็วขึ้น
- ESP32 อ่าน HX711 ใน FreeRTOS task แยก (~10 ครั้ง/วิ) · ค่าละเอียดเฉลี่ย 3 วิ · เกณฑ์มีผ้า 30 g ปรับได้ (`th <g>`)
- ชดเชยศูนย์ลอย · หักน้ำค้างหลังซัก (`wet`) · คำสั่ง `noise`, `scale`, `cal <kg>`
- `Clothes_detected` = "ตอนนี้มีผ้าอยู่ในเครื่อง" (อัปเดตตอนเครื่องว่างด้วย) · แอปแสดงแถบ/การ์ดสีเหลือง
- RTDB เพิ่ม `load_cell/threshold_g` · แอปแสดงน้ำหนัก < 1 kg เป็นกรัม
- เฟิร์มแวร์ใหญ่ขึ้น → ต้องตั้ง Partition Scheme = Huge APP

## 2026-11-28 — Phase 1: จองคิวที่หอ + กันจองพร้อมกัน ⚠️
- ยกเลิกจองรายเครื่อง → จองที่หอ ระบบเลือกเครื่องที่ได้ซักเร็วที่สุด (`lib/dorm_booking_service.dart`, `lib/dorm_booking_ui.dart`)
- คิวใช้ document ID = User ID · `USER.Active_queues` · transaction + retry
- โหมดสาธิต (`AppConstants.demoMode`, ESP32 `DEMO_MODE`): ถึงคิว 1 นาที · เอาผ้าออก 30 วิ
- ESP32: ล้าง `Active_queues` ตอนคิวหมดเวลา · ขา HX711 → DT 19 / SCK 18
- ข้อมูล Firebase: migrate / cleanup / fix (`tools/firestore_migration/`)

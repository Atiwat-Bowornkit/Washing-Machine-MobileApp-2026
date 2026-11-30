# แผนปรับ UI หน้าคิว · แบบ 4 "การ์ดซ้อนตามขั้นตอน" (Stepper card stack)

> สถานะ: **อนุมัติแล้ว** (2026-11-30) · เขียนโค้ดไปก่อนแล้วค่อยทดสอบรวม (ผู้ใช้ขอ) — ช่องที่ติ๊ก = เขียนโค้ดแล้ว ยังไม่ได้ทดสอบ
>
> **ผลการตัดสินใจ:** D1 ต่อจากงานที่ยังไม่ commit · **D2 เปลี่ยนเป็น navy ทั้งแอปตอนนี้** (เฟส 1 ขยายขอบเขต ดูด้านล่าง) · D3 ใช้ค่าจริงจาก `DormBookingService.preview()` (ข้อ 3.3) · D4 การ์ด 4 บทบาท · D5–D11 ใช้ข้อเสนอ
> อ้างอิงดีไซน์: `Docs/Queue/Queue_UI_5_Concepts.html` → แบบ 4 (`function c4`) มีสถานะ (2) กำลังซัก·ยังไม่จอง, (4) อยู่ในคิว, (7) ถึงคิวแล้ว
> ข้อกำหนด: เปลี่ยนเฉพาะ UI ห้ามแตะ logic คิว/การคำนวณเวลา · ปุ่มหลักอยู่ล่างจอ ≥ 44 px · WCAG AA · ไม่สื่อสถานะด้วยสีอย่างเดียว · ตอบ "คิวที่เท่าไหร่ / ซักได้กี่โมง" ได้ใน 2 วินาที

---

## 0. สถานะโค้ดตอนนี้ (สำคัญ อ่านก่อน)

ใน working tree มีงาน **ที่ยังไม่ commit** จากรอบก่อน (ดีไซน์ Clean & Soft ตามรูปร่างคร่าว ๆ ที่ส่งมา):

| ไฟล์ | สถานะ git | สรุป |
|---|---|---|
| `lib/queue_screen.dart` | แก้ (M) | เขียนใหม่แล้ว มีแถบขั้นที่ผ่าน (`_DoneStep`), การ์ดกรมท่า, ขอบการ์ดซ้อน (`peek`), ข้อความ "ถัดไป: …" — ใกล้แบบ 4 อยู่แล้วราว 60% |
| `lib/wash_screen.dart` | แก้ (M) | การ์ดกรมท่า "เหลือเวลา" + ไทม์ไลน์ (WashC) |
| `lib/ui_tokens.dart` | ใหม่ (??) | สี/เงา + `RoundIconButton`, `SoftProgressBar`, `StatusChip`, `Ticker` |
| `Docs/CHANGELOG.md` | แก้ (M) | บันทึก 2026-11-30 |

**ยังไม่ได้รัน `flutter analyze` กับชุดนี้** (เครื่องที่ต่อไว้ไม่มี Flutter SDK) แผนนี้เสนอให้ใช้ชุดนี้เป็นฐาน (ดูการตัดสินใจ D1) เพราะโครงสร้างตรงกับแบบ 4 มากกว่าเวอร์ชันใน `HEAD` (c777e81) ที่ยังเป็นวงแหวน + แถบ 4 ขั้น + แถวคิว 5 ช่อง

---

## 1. สำรวจของเดิม

### 1.1 `queue_screen.dart` ตอนนี้แบ่งเป็นอะไรบ้าง (working tree)

| ส่วน | บรรทัดโดยประมาณ | หน้าที่ |
|---|---|---|
| `QueueScreen` (StatefulWidget) | 31–55 | props: `washerId`, `washerName`, `dormitoryId`, `location`, `price`, `durationMinutes = 30` |
| `enum _Mode` | 56–66 | 9 ค่า: `unavailable, free, canJoin, full, waiting, next, myTurn, myTurnTimed, resting` |
| `_QueueScreenState` – stream/future | 68–92 | `_washerStream`, `_queueStream`, `_sensorStream`, `_capacity` (สร้างครั้งเดียวแบบ `late final`) |
| actions | 96–175 | `_openBooking` (→ `showDormBookingSheet`), `_confirmLeave` (AlertDialog → `QueueService.leave`), `_openWashScreen`, `_openSensorScreen`, `_showHowItWorks` |
| `build` | 180–328 | StreamBuilder ซ้อน 2 ชั้น (WASHER → QUEUE) **ตัดสินสถานะที่นี่**, ประกอบ ListView + bottom bar |
| `_nextHint` | 331–343 | ข้อความ "ถัดไป: …" |
| `_buildStageCard` | 347–690 | การ์ดหน้า (กรมท่า) แยก `switch (mode)` + helper `split()`, `bigCountdown()`, `note()`, `peek()` |
| `_buildBottomBar` | 696–818 | ปุ่มล่างตาม mode (`navy`, `soft`, `leaveOutlined`) |
| `_TopBar` | 823–932 | ย้อนกลับ · "คิว · ชื่อเครื่อง ▾" (สลับเครื่องผ่าน `DormBookingService.watchMyQueues`) · ช่วยเหลือ |
| `_DoneStep` | 936–968 | แถบขั้นที่ผ่าน ✓ + เวลา |
| `_ClothesCard` | 972–1097 | ผ้าในเครื่อง (RTDB) + ความจุ |
| `_HowItWorksSheet`, `_SheetFrame` | 1101–จบ | bottom sheet "คิวทำงานยังไง" |

เวอร์ชันใน `HEAD` (ที่ commit แล้ว) มี `_QueueSwitcher`, `_BigValue`, `_CountdownRing`, `_StepTracker`, `_QueueStrip`, `_LiveClothesCard`, `_buildHero`, `_stepOf` — ถูกลบไปใน working tree แล้ว

### 1.2 สถานะทั้ง 9 แบบถูกตัดสินที่ไหน

ทั้งหมดอยู่ใน `build()` ของ `queue_screen.dart` บรรทัด ~196–267 ลำดับเงื่อนไข **มีผลต่อผลลัพธ์** (ข้อบนชนะข้อล่าง):

| # (ตาม HTML) | ชื่อ | ค่าใน `_Mode` | เงื่อนไขจริงในโค้ด | ขั้น (`step`) |
|---|---|---|---|---|
| 9 | โหลดคิวไม่สำเร็จ | — (ไม่ใช่ mode) | `queueSnap.hasError` (บรรทัด 221) → `StateView.error` **ไม่มีปุ่มลองใหม่** · ถ้า WASHER stream error จะค้างที่ `AppLoadingView` | — |
| 8 | ปิดปรับปรุง / ขาดการเชื่อมต่อ | `unavailable` | `Washer_status == 2` หรือ `== 3` หรือ `now − Washer_last_seen ≥ 2 นาที` (`offlineThresholdMinutes`) | 1 |
| 6 | เครื่องพัก | `resting` | `restUntil != null` (คำนวณเฉพาะตอนไม่ busy/maint/offline) **และ** (ยังไม่จอง + คิวว่าง) หรือ (เราเป็นคิว 1 + ยังไม่ active) | 1 หรือ 2 |
| 7 | ถึงคิวแล้ว | `myTurnTimed` / `myTurn` | อยู่ในคิว + ตำแหน่ง 1 + เครื่องไม่ busy → `Queue_status == 1` และมี `Queue_expires_at` = `myTurnTimed` (นับถอยหลัง) ไม่งั้น `myTurn` (รอ ESP32 เปิดคิว) | 3 |
| 5 | คุณเป็นคิวถัดไป | `next` | อยู่ในคิว + ตำแหน่ง 1 + เครื่อง busy | 2 |
| 4 | อยู่ในคิว | `waiting` | อยู่ในคิว + ตำแหน่ง > 1 | 2 |
| 1 | เครื่องว่าง | `free` | ยังไม่จอง + คิวว่าง + ไม่ busy | 1 |
| 3 | คิวเต็ม | `full` | ยังไม่จอง + `docs.length ≥ 5` (`maxQueuePerWasher`) | 1 |
| 2 | กำลังซัก · ยังไม่จอง | `canJoin` | ที่เหลือทั้งหมด = ยังไม่จอง + (busy หรือมีคิว 1–4) — **รวมกรณี "เครื่องว่างแต่คิวแรกกำลังจะมาเริ่ม" ด้วย** | 1 |

`step = turn ? 3 : (booked ? 2 : 1)` (บรรทัด 267) · ขั้นที่ 4 "ซัก" ไม่เคยเกิดในหน้าคิว เพราะตอนเริ่มซักเอกสารคิวถูกลบ → ขั้น 4 อยู่ที่ `WashScreen`

### 1.3 ข้อมูลแต่ละสถานะมาจากไหน

| ข้อมูล | แหล่ง | ใช้ในสถานะ |
|---|---|---|
| `Washer_status`, `Washer_finish_time`, `Washer_last_seen`, `Clothes_detected` | `QueueService.washerRef(id).snapshots()` (Firestore `WASHER/{id}`) | ทุกสถานะ |
| `Run_streak_seconds`, `Last_cycle_end_at`, `Washer_duration` | WASHER doc → `UsageLimit.restingUntil()` / `UsageLimit.project()` (`lib/usage_limit.dart`) | 6, และเวลา ETA ของ 2/4/5 |
| รายการคิว (`Queue_User_ID`, `Queue_status`, `Queue_created_at`, `Queue_turn_started_at`, `Queue_expires_at`) | `QueueService.watchQueue(id)` → `sortQueue()` (กรองเฉพาะสถานะ 0/1 เรียงตาม `Queue_created_at`) | 1–7 |
| เวลาซักได้ (ETA) | `UsageLimit.project(w, docs.length + 1, now)[myIdx].start` (+ `restBefore`) | 2, 4, 5 |
| น้ำหนักผ้า / มีผ้า | `SensorService.watch(id)` (RTDB `washers/{id}`) + `Clothes_detected` สำรอง | การ์ดผ้า |
| ความจุ (kg) | `WASHER.Washer_Type_ID` → `WASHER_TYPE.Capacity_kg` (`_loadCapacity`) | การ์ดผ้า |
| คิวของฉันทุกเครื่อง | `DormBookingService.watchMyQueues(uid)` | แถบบน (สลับเครื่อง) |
| ค่าคงที่ (เวลาคิว 10 นาที/สาธิต 1 นาที, พัก, แจ้งล่วงหน้า, สูงสุด 5 คิว) | `AppConstants` (`demoMode`) | ข้อความทุกสถานะ |
| ยกเลิกคิว | `QueueService.leave()` (transaction) | dialog |
| จองคิว | `showDormBookingSheet()` → `DormBookingService.book()` (จองระดับหอ ระบบเลือกเครื่อง) | 1, 2, 3, 6 |

### 1.4 ไฟล์อื่นที่โจทย์ให้ดู

- `lib/main.dart` `_buildTheme()` — M3 + `colorScheme.fromSeed(primary: AppConstants.primaryColor)` = **Cyan #0891B2** ทั้งแอป, ปุ่ม radius 12, card radius 14 + เส้นขอบ → ไม่ตรงกับ token แบบ 4 (navy, radius 14/20, ไม่มีเส้นขอบ)
- `lib/constants.dart` — สี Cyan/Slate, spacing 20, radius 20/14/12, ค่าเวลา demo
- `lib/ui_kit.dart` — `AppLoader`, `AppLoadingView`, skeleton ต่าง ๆ, `StateView` (+ `StateView.error(onRetry:)` มีอยู่แล้วแต่หน้าคิวไม่ได้ส่ง `onRetry`)
- `lib/machine_status_card.dart` — ใช้ `enum MachineStatus` แบบ string (`available/washing/finished/maintenance`) **ไม่ตรงกับ `Washer_status` ตัวเลข** และถูกใช้แค่ใน `store_dashboard.dart` ซึ่งไม่มีหน้าไหน import → เป็นโค้ดค้าง ไม่อยู่ในเส้นทางผู้ใช้
- `lib/wash_screen.dart` — เปิดจาก 6 จุด (`queue_screen`, `scan_screen`, `manual_entry_screen`, `home_screens`, `history_screens`, `dormitory_detail_screen`)
- reduce motion: โปรเจกต์มีแบบอย่างแล้วใน `liquid_progress_bar.dart`, `laundry_weight_visualizer.dart`, `store_dashboard.dart` (`MediaQuery.disableAnimationsOf`)

---

## 2. หน้าและไฟล์ที่จะแก้ / สร้างใหม่

### 2.1 ตารางสรุป

| ไฟล์ | ใหม่/แก้ | เปลี่ยนอะไร | เฟส |
|---|---|---|---|
| `lib/app_tokens.dart` | ใหม่ | สี (light/dark), ตัวอักษร, ระยะห่าง, มุมโค้ง, เงา, motion + `SakTokens` (ThemeExtension) | 1 |
| `lib/main.dart` | แก้ | `_buildTheme` เพิ่ม `extensions: [SakTokens…]` อย่างเดียว ไม่แตะ colorScheme เดิม | 1 |
| `lib/ui_tokens.dart` | แก้ → ลบ | ระหว่างทางให้ `UiTokens` อ่านค่าจาก `app_tokens.dart` (แก้สีที่คอนทราสต์ไม่ผ่าน) · ย้าย widget ไป `step_stack.dart`/`app_buttons.dart` แล้วลบไฟล์ในเฟส 7 | 1, 7 |
| `lib/queue_view_state.dart` | ใหม่ | ย้ายโค้ดตัดสินสถานะ (บรรทัด 196–267) ออกมาเป็นฟังก์ชันบริสุทธิ์ **คัดลอกเงื่อนไขตรงตัว** เพื่อเขียน test และใช้กับหน้า gallery | 2 |
| `test/queue_view_state_test.dart` | ใหม่ | unit test ครบ 9 สถานะ + ลำดับความสำคัญ | 2 |
| `lib/dev/queue_gallery_main.dart` | ใหม่ | entrypoint แยก (`flutter run -t …`) แสดงทุกสถานะด้วยข้อมูลปลอม ไม่ต่อ Firebase ไม่แก้เมนูแอป | 2 |
| `lib/step_stack.dart` | ใหม่ | `StepStack`, `DoneStepTab`, `StepCard`, `PeekLayers`, `StatSplit`, `CountdownText`, `NoteRow`, `StepChip`, `StackSkeleton` | 3 |
| `lib/app_buttons.dart` | ใหม่ | `PrimaryButton`, `SoftButton`, `DangerButton`, `UrgentButton` (กระพริบ), `BottomActionBar` | 3 |
| `test/step_stack_test.dart` | ใหม่ | widget test ที่ 360×640, textScale 1.0/1.3, light/dark — ห้าม overflow | 3 |
| `lib/queue_screen.dart` | แก้ | ใช้ `QueueViewState` + `StepStack` ทุกสถานะ, dialog ยกเลิกคิวใหม่, skeleton, ลองใหม่ | 4, 5 |
| `lib/wash_screen.dart` | แก้ | เป็นขั้นที่ 4 "ซัก": แถบขั้นที่ผ่าน + `StepCard` กรมท่า (ไม่มี peek), ไทม์ไลน์เดิมเป็นรายละเอียดใต้การ์ด, ปุ่มด้วย `app_buttons` · constructor เพิ่ม optional `bookedAt`, `turnAt` (UI เท่านั้น) | 6 |
| `Docs/CHANGELOG.md`, `Docs/Queue/Queue_Function.md` | แก้ | บันทึกการเปลี่ยน UI + วิธีเปิด gallery | 7 |

### 2.2 แบบ 4 ควรใช้กับหน้าไหน

| หน้า | ใช้? | เหตุผล |
|---|---|---|
| หน้าคิว (`queue_screen.dart`) | ✅ เต็มรูปแบบ | ขั้น 1–3 |
| หน้าซัก (`wash_screen.dart`) | ✅ เป็นขั้นที่ 4 | การ์ดหน้า = "เหลือเวลา", ไม่มีขอบการ์ดถัดไป (ขั้นสุดท้าย), ถ้าเปิดมาจากหน้าคิวจะเห็นแถบ ✓ จองคิวแล้ว / รอคิวเสร็จ / ถึงคิว · ถ้าสแกน QR ตรง (เครื่องว่าง ไม่ผ่านคิว) แสดงแค่ "ขั้นที่ 4 จาก 4" ไม่มีแถบ ✓ |
| overlay "กำลังเริ่มเครื่อง" ใน wash_screen | ✅ ปรับสีตาม token | อยู่ระหว่างขั้น 3 → 4 |
| bottom sheet จองคิว (`dorm_booking_ui.dart`) | ❌ รอบนี้ | เป็นเส้นทางหลายเครื่อง ไม่ใช่ขั้นของเครื่องเดียว — ใช้ปุ่ม/ชิปใหม่ได้ภายหลัง |
| "คิวของฉัน" หน้าแรก (`MyQueuesSection`) | ❌ รอบนี้ | อาจใช้ `StepChip` บอกขั้นในรอบถัดไป |

### 2.3 หน้า/ไฟล์ที่ไม่ควรแตะ

- **logic/service**: `queue_service.dart`, `dorm_booking_service.dart`, `usage_limit.dart`, `washer_service.dart`, `sensor_service.dart`, `notification_service.dart`, `push_service.dart`, `washer_access.dart`
- เฟิร์มแวร์ ESP32, `tools/esp32_simulator`, `firestore.rules*`, `database.rules.json`
- `machine_status_card.dart`, `store_dashboard.dart` (ไม่อยู่ในเส้นทางผู้ใช้ + ใช้สถานะแบบ string — อย่าเอามาใช้ซ้ำ · มี test ของตัวเองใน `test/machine_status_card_test.dart`, `test/store_dashboard_test.dart` ต้องยังผ่าน)
- หน้าอื่น (home, dormitory_detail, profile, topup, history, settings, auth) — ต้องหน้าตาเหมือนเดิมหลังเฟส 1
- `_processPaymentAndStart`, `_onStartPressed`, `_showPaymentSheet` ใน wash_screen (ตรรกะจ่ายเงิน/เริ่มซัก) — แตะได้แค่สีปุ่ม

---

## 3. ออกแบบสถานะที่ HTML ยังไม่มี

### 3.1 หลักการ: "สำรับเดียว การ์ดหน้า 4 แบบ"

จุดอ่อนของแบบ 4 คือสถานะที่ไม่ได้อยู่ในเส้นทางหลัก ข้อเสนอคือ **ไม่เพิ่มขั้นใหม่และไม่ทำหน้าแยก** แต่ให้การ์ดหน้ามี 4 บทบาท ซึ่งแยกกันด้วย สี + หัวข้อ + ไอคอน (ไม่พึ่งสีอย่างเดียว):

| บทบาทการ์ดหน้า | หน้าตา | ใช้เมื่อ |
|---|---|---|
| **ตัวอย่าง** (preview) | การ์ดขาว + ชิป "จองคิว" | ยังไม่ผูกมัด (ขั้น 1): สถานะ 1, 2, 3, 6-ยังไม่จอง |
| **ผูกมัดแล้ว** (committed) | การ์ดกรมท่า | อยู่ในคิว/กำลังซัก (ขั้น 2, 4): สถานะ 4, 5, 6-จองแล้ว, ซัก |
| **ต้องทำเดี๋ยวนี้** (action) | การ์ดกรมท่า + วงเหลือง 4 px + หัวข้อใหญ่ + `role=status` | ขั้น 3: สถานะ 7 |
| **หยุดชั่วคราว** (paused) | การ์ดขาว ขอบประ 1.5 px + ไอคอนในวงกลม 48 px, **ซ่อนขอบการ์ดถัดไป** และป้าย "ขั้นที่ N จาก 4" เปลี่ยนเป็น "หยุดชั่วคราว" | เส้นทางเดินต่อไม่ได้: สถานะ 8, 9 |

กติกาเสริม:
1. แถบ ✓ ขั้นที่ผ่านแล้ว **แสดงตามความจริงเสมอ** แม้อยู่ในสถานะหยุดชั่วคราว (ผู้ใช้ไม่ควรรู้สึกว่าคิวหาย)
2. สถานะย่อยในขั้นเดียวกัน (เช่น 4 ↔ 5, 2 ↔ 3) = เปลี่ยนเนื้อหาในการ์ด ไม่เลื่อนการ์ด (ดูข้อ 6)
3. ทุกการ์ดหน้า (ยกเว้น 8/9) มี `StatSplit` บรรทัดแรก ซ้าย = "คิวที่", ขวา = "ซักได้กี่โมง" → กฎ 2 วินาที

### 3.2 รายละเอียดแต่ละสถานะ (อธิบายเลย์เอาต์ บนลงล่าง)

**(1) เครื่องว่าง · ยังไม่จอง** — ขั้นที่ 1 จาก 4
- การ์ดขาว (preview) · หัว: ชิปขั้น "จองคิว" ซ้าย, ชิปสถานะ "✓ ว่าง" ขวา
- `StatSplit`: ซ้าย "รอคิวอยู่" **0** "คน" | ขวา "ซักได้" **ตอนนี้** + บรรทัดย่อย "฿20 · 30 นาที"
- `NoteRow` (พื้น Soft): "หรือจองไว้ก่อน แล้วมาเริ่มซักภายใน 10 นาที" (ข้อความเดิม)
- ขอบการ์ดซ้อน 1 ชั้น (เพราะข้ามขั้น 2–3 ได้) + บรรทัดใต้สำรับ "ถัดไป: ซัก (ไม่ต้องรอคิว)"
- การ์ดผ้า (ถ้ามีผ้าค้าง ใช้แบบเตือน "ตอนนี้มีผ้าอยู่ในเครื่อง · 0.4 กก.")
- ล่าง: Primary "▶ เริ่มซักผ้าเลย" + Soft "จองไว้ก่อน (มาภายใน 10 นาที)"

**(3) คิวเต็ม** — ขั้นที่ 1 จาก 4
- การ์ดขาว · ชิปขั้น "จองคิว" + ชิป "👥 เต็ม 5/5" (พื้นเหลือง ตัวน้ำตาล + ไอคอน)
- `StatSplit`: ซ้าย "คิวเครื่องนี้" **5** "/ 5" | ขวา "เครื่องนี้ซักได้อีกครั้ง" **~18:40 น.** (จาก `UsageLimit.project` slot ที่ 6 ที่โค้ดคำนวณอยู่แล้ว)
- `NoteRow`: "เครื่องนี้รับได้สูงสุด 5 คิว กดจอง แล้วระบบจะหาเครื่องอื่นในหอที่ได้ซักเร็วที่สุดให้"
- ขอบการ์ดซ้อน 2 ชั้นแบบจาง (เส้นทางยังเดินได้ แต่ผ่านเครื่องอื่น)
- ล่าง: Primary "👥 จองคิว · ให้ระบบหาเครื่องให้" (→ `showDormBookingSheet` เดิม)
- ตัวเลือก (D3): เรียก `DormBookingService.preview()` (อ่านอย่างเดียว มีอยู่แล้ว) เพื่อโชว์ "เครื่อง 03 · ~15:20 น." แทนข้อความกลาง ๆ

**(5) คุณเป็นคิวถัดไป** — ขั้นที่ 2 จาก 4
- แถบ ✓ "จองคิวแล้ว 14:02 น."
- การ์ดกรมท่า · หัวข้อใหญ่ 22/700 "คุณเป็นคิวถัดไป!" (แทนป้ายเล็ก "รอคิว") + ชิป "⟳ เครื่องกำลังซัก"
- `StatSplit`: "คิวของคุณ" **1** | "ซักได้ประมาณ" **14:30 น.** + "เครื่องจะว่างประมาณ 14:25 น."
- แถบ progress = ความคืบหน้าของรอบที่กำลังซัก (จาก `Washer_finish_time`)
- `NoteRow` บนการ์ด: "พอเครื่องว่าง คุณมีเวลา 10 นาทีเริ่มซัก · เราจะแจ้งเตือน"
- ขอบการ์ดถัดไปชั้นแรก (= "ถึงคิว") มีเส้นเหลือง 2 px ด้านบน เป็นการบอกใบ้ (ตกแต่ง ไม่ใช่ตัวสื่อหลัก)
- ล่าง: Danger outline "ยกเลิกคิว"

**(6) เครื่องกำลังพัก** — 2 กรณี
- *6a ยังไม่จอง (ขั้น 1)*: การ์ดขาว · ชิป "☕ พักเครื่อง" · `StatSplit`: "พักอีก" **mm:ss** (นับถอยหลัง ใช้ `CountdownText` เพราะในโหมดสาธิตพักแค่ 1 นาที) | "ใช้ได้อีกครั้ง" **14:20 น.** · `NoteRow`: "ใช้งานต่อเนื่องครบ 5 ชม. แล้ว ต้องพักถึง 14:20 น." · ล่าง: Primary "จองไว้ก่อน (ซักได้ 14:20 น.)"
- *6b จองแล้วเป็นคิว 1 (ขั้น 2)*: แถบ ✓ จองคิวแล้ว · การ์ดกรมท่า ป้าย "รอคิว" + ชิป "☕ เครื่องพัก" · `StatSplit`: "คิวของคุณ" **1** | "ซักได้ประมาณ" **14:20 น.** · `NoteRow`: "คุณเป็นคิวแรก พักเสร็จเราจะแจ้งเตือน แล้วมีเวลา 10 นาทีเริ่มซัก" · ล่าง: "ยกเลิกคิว"
- (คิวที่ > 1 ตอนเครื่องพัก = สถานะ 4 ตามโค้ดเดิม + note "รวมเวลาพักเครื่องแล้ว")

**(8) ปิดปรับปรุง / ขาดการเชื่อมต่อ** — หยุดชั่วคราว
- ป้ายบน "หยุดชั่วคราว" · แถบ ✓ (ถ้าจองไว้)
- การ์ด paused: วงกลมไอคอน 🔧 (ปิดปรับปรุง, พื้นเทา) หรือ 📶✕ (ขาดการเชื่อมต่อ, พื้นแดงอ่อน) · หัวข้อ 22/700 "เครื่องปิดปรับปรุง" / "เครื่องขาดการเชื่อมต่อ" · ข้อความ "ตอนนี้ยังจองคิวเครื่องนี้ไม่ได้ ลองเครื่องอื่นในหอนี้"
- ถ้าจองไว้: บรรทัดเพิ่ม "คุณยังอยู่ในคิวที่ 2 ของเครื่องนี้" (ข้อเท็จจริงจาก `myPosition` ไม่เดา)
- ไม่มีขอบการ์ดซ้อน · ไม่มีการ์ดผ้า
- ล่าง: Primary "ดูเครื่องอื่นในหอ" (→ `DormitoryDetailScreen` ที่มีอยู่ ซึ่งต้องการ `dormName, dormId, lat, lng, imageUrl` → อ่านเอกสาร DORMITORY ก่อนเปิด แบบเดียวกับที่ `_openBooking` อ่านชื่อหออยู่แล้ว) · ถ้าจองไว้เพิ่ม Danger "ยกเลิกคิว"
- ตัวเลือก (D5): แสดงรายการ 2 เครื่องที่ดีที่สุดจาก `DormBookingService.preview()` แบบใน HTML แบบ 5

**(9) โหลดไม่สำเร็จ** — หยุดชั่วคราว (ไม่รู้ขั้น)
- ซ่อนป้ายขั้นและแถบ ✓ (ไม่มีข้อมูล)
- การ์ด paused: ไอคอน ☁✕ · "โหลดคิวไม่สำเร็จ" · "ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง" (ข้อความเดิม)
- ล่าง: Primary "⟳ ลองใหม่" → สร้าง stream ใหม่ (`setState` + เปลี่ยน `late final` เป็นตัวแปรที่สร้างใหม่ได้ — UI เท่านั้น)
- ครอบทั้ง error ของ QUEUE และ WASHER stream (ตอนนี้ WASHER error ค้างที่ loading)
- เพิ่ม **กำลังโหลด** = `StackSkeleton` (โครงสำรับสีเทา shimmer) แทน spinner กลางจอ

**dialog ยืนยันยกเลิกคิว**
- พื้นหลังมืด 50% · การ์ดขาว radius 20 กลางจอ (หรือ bottom sheet — D7) กว้างสุด 340
- หัวข้อ 22/700 "ยกเลิกคิว?" · เนื้อหา "คุณจะเสียคิวที่ 2 และต้องจองใหม่ถ้าต้องการใช้เครื่องนี้" (ข้อความเดิม)
- ปุ่มเรียงแนวตั้งเต็มความกว้าง สูง 52: บน Primary "อยู่ในคิวต่อ" (ทางปลอดภัยเป็นปุ่มเด่น) · ล่าง Danger "ยกเลิกคิว"
- หลังยืนยัน: การ์ดเลื่อน "ถอยหลัง" กลับขั้น 1 (ดูข้อ 6) + snackbar "ยกเลิกคิวแล้ว"

**สถานะเสริมที่โค้ดมีแต่ HTML ไม่ได้แยก**
- `myTurn` (ถึงคิวแต่ ESP32 ยังไม่เปิดนับเวลา): การ์ด action แบบไม่มีตัวนับ — "ไปที่เครื่อง แล้วกด "เริ่มซักผ้า" ได้เลย" ปุ่ม Urgent ไม่มีเวลาต่อท้าย
- `canJoin` ตอนเครื่องว่างแต่คิวแรกกำลังจะมาเริ่ม: เหมือน (2) แต่ชิป "⏳ รอคิวแรกมาเริ่ม" แทน "กำลังซัก"

### 3.3 ค่าจริงของ "ถ้าจอง ได้คิวที่ N / ซักได้กี่โมง" (D3)

ปุ่ม "จองคิว" เรียก `DormBookingService.book()` ซึ่งเลือกเครื่องด้วย `_pick()` (เครื่องที่ได้ซักเร็วสุดในหอ ข้ามเครื่องที่ปิดปรับปรุง/ออฟไลน์/คิวเต็ม/เราจองไว้แล้ว) **`DormBookingService.preview(dormId, uid, 1)` ใช้ `_pick()` ตัวเดียวกัน** จึงได้ค่าเดียวกับที่จะจองจริง ณ ตอนนั้น: `BookingSlot.washerName`, `position`, `start`, `startNow`, `restBefore` — ไม่ต้องแก้ service

วิธีใช้ในหน้าคิว (UI เท่านั้น):
- เรียก `preview()` เฉพาะเมื่อยังไม่ได้จอง (สถานะ 1, 2, 3, 6a) · เรียกใหม่เมื่อ stream WASHER/QUEUE ของเครื่องนี้เปลี่ยน (หน่วง ~1 วิ กันยิงถี่) และทุก 1 นาที
- แสดง: "ถ้าจองตอนนี้ ได้คิวที่ **2**" | "ซักได้ประมาณ **15:20 น.**" · ถ้าเครื่องที่ระบบเลือก ≠ เครื่องนี้ ต่อท้าย "ที่เครื่อง 03" (ข้อความ+ชื่อ ไม่ใช่สี)
- ระหว่างโหลด: ใช้ค่าคำนวณเดิมของเครื่องนี้ (`docs.length + 1`, `UsageLimit.project`) พร้อมคำว่า "ประมาณ" · ถ้า `slots` ว่าง (จองครบทุกเครื่องในหอแล้ว / ทุกเครื่องเต็ม) → "จองครบทุกเครื่องในหอแล้ว" หรือ "ทุกเครื่องคิวเต็ม"
- ข้อจำกัด: ถ้ามีคนจองตัดหน้าระหว่างดูกับกดจอง ค่าจะเปลี่ยน (sheet จองคิวแสดงผลจริงหลังจองอยู่แล้ว) · ค่าใช้จ่าย ~2×จำนวนเครื่องในหอ +1 reads ต่อครั้ง (หอ 6 เครื่อง ≈ 13 reads)
- ยังเป็นค่า "ประมาณ" เพราะ ETA สมมติว่าทุกคนเริ่มซักต่อกันทันที (`UsageLimit.project`)

---

## 4. โครงสร้าง component ใหม่

### 4.1 `lib/step_stack.dart`

| Widget | Props | หมายเหตุ / ใช้ซ้ำ |
|---|---|---|
| `StepStack` | `int current` (1–4), `int total = 4`, `List<DoneStepData> done`, `Widget front`, `int peeks` (0–2), `String? nextHint`, `bool paused = false`, `Object stepKey`, `Object contentKey` | ประกอบ ป้าย "ขั้นที่ N จาก 4" + แถบ ✓ + การ์ดหน้า + ขอบการ์ด + บรรทัดถัดไป · คุมแอนิเมชันเลื่อน (ดูข้อ 6) · ใช้ใน queue + wash |
| `DoneStepData` | `String label`, `DateTime? at` | data class |
| `DoneStepTab` | `String label`, `DateTime? at` | สูงขั้นต่ำ 52, radius 16, เงา, ✓ วงกลม Accent 24 · Semantics "เสร็จแล้ว: จองคิว 14:02 น." · queue + wash |
| `StepCard` | `StepCardTone tone` (`preview / committed / action / paused`), `Widget? title`, `Widget? chip`, `List<Widget> children` | padding 20, radius 20 · `action` = วงเหลือง + `Semantics(liveRegion)` ที่หัวข้อ · queue + wash |
| `PeekLayers` | `int count`, `bool hintNext = false` | ขอบ 14/12 px, inset 14/28, `ExcludeSemantics` |
| `StatSplit` | `String leftLabel`, `String leftValue`, `String? leftUnit`, `String rightLabel`, `String rightValue`, `String? rightSub`, `bool onDark` | เลข Display 64/700 tnum ใน `FittedBox(scaleDown)` · Semantics รวมเป็นประโยคเดียว "คิวที่ 2 ซักได้ประมาณ 15:20 น." · queue (+ wash ได้) |
| `CountdownText` | `DateTime until`, `TextStyle style`, `VoidCallback? onDone`, `String semanticsPrefix` | ต่อยอดจาก `Ticker` เดิม (จัดจังหวะตามวินาทีนาฬิกา) · ประกาศ screen reader ทุก 1 นาที/30 วิสุดท้าย ไม่ใช่ทุกวินาที · queue + wash |
| `NoteRow` | `IconData icon`, `String text`, `bool onDark` | บนพื้น Soft หรือบนการ์ดกรมท่า |
| `StepChip` | `StepChipKind kind` (`step, free, washing, rest, maint, offline, turn, full, waitingHead`), `String? label` | ทุกชิป **มีไอคอนบังคับ** + ข้อความ (ไม่สื่อด้วยสีอย่างเดียว) · ใช้ได้ทั่วแอปภายหลัง (dorm detail, คิวของฉัน) |
| `StackSkeleton` | — | ใช้ `SkeletonBox`/`Shimmer` จาก ui_kit |

### 4.2 `lib/app_buttons.dart`

| Widget | Props | หมายเหตุ |
|---|---|---|
| `PrimaryButton` | `label`, `icon`, `onPressed`, `busy` | สูง 52, radius 14, Primary (dark: พื้น #9DB7E0 ตัว #101725) |
| `SoftButton` | `label`, `onPressed` | สูง 52, พื้น Soft |
| `DangerButton` | `label`, `onPressed` | สูง 52, พื้นขาว ขอบ #FECACA ตัว #B91C1C |
| `UrgentButton` | `label`, `icon`, `onPressed`, `DateTime? until` | สูง 60, 17/600, วงกระพริบ (ข้อ 6), ต่อท้าย "· เหลือ mm:ss" |
| `BottomActionBar` | `List<Widget> children`, `Widget? note` | ติดล่างจอ + SafeArea + ไล่สีจางด้านบน (ตาม `.bottom` ใน HTML) · ปุ่มรองที่เป็นลิงก์ก็ต้องสูง ≥ 44 |

ใช้ซ้ำได้: `app_buttons.dart` ทั้งไฟล์ (ทุกหน้าในอนาคต), `StepChip`, `DoneStepTab`, `StepCard`, `CountdownText` · เฉพาะหน้าคิว: `StatSplit` แบบเต็ม, `PeekLayers`
คงไว้ในไฟล์หน้า: `_TopBar` (แถบบน + สลับเครื่อง), `_ClothesCard`, `_HowItWorksSheet`

---

## 5. ไฟล์ token กลาง (`lib/app_tokens.dart`)

### 5.1 เนื้อหา

- `AppColors` (light) / `AppColorsDark`:

| token | light | dark | ใช้กับ |
|---|---|---|---|
| primary | #101725 | การ์ด #1A2740 + ขอบ #334155 · ปุ่ม #9DB7E0 | การ์ดกรมท่า, ปุ่มหลัก |
| accent | #204A87 | #9DB7E0 | ไอคอน, ✓, progress บนพื้นขาว |
| soft | #E9EEF6 | rgba(255,255,255,.08) | ปุ่มรอง, NoteRow |
| onPrimary / onPrimaryMuted | #FFFFFF / #C9D5E8 | เหมือนกัน | ข้อความบนการ์ดกรมท่า |
| ink / text2 / text3 | #0F172A / #475569 / #64748B | #F1F5F9 / #CBD5E1 / #94A3B8 | ข้อความ (text3 ใช้บนพื้นขาวเท่านั้น) |
| background / surface / divider | #F5F7FA / #FFFFFF / #E8EDF3 | #0F172A / #1E293B / #334155 | |
| turnRing | #FCD34D | #FCD34D | วงการ์ด "ถึงคิว" |
| ชิป free / washing / rest+turn+full / maint / offline | #166534 on #DCFCE7 · #1D4ED8 on #DBEAFE · #92400E on #FEF3C7 · #475569 on #F1F5F9 · #B91C1C on #FEE2E2 | #BBF7D0 on #14532D · #BFDBFE on #1E3A8A · #FDE68A on #78350F · #CBD5E1 on #334155 · #FECACA on #7F1D1D | ตามค่าใน HTML (`.c-*`) |

- `AppText`: display 64/700 tnum (เฉพาะเลขคิว/นับถอยหลัง) · h1 28/700 · h2 22/700 · title 17/600 · body 15/400 · caption 13/500 · small 12/500 · ฟอนต์ `AppConstants.fontFamily`
- `AppSpace`: 4, 8, 12, 16, 20, 24, 32 (gutter หน้าจอ 20, บนจอ < 360 เป็น 16)
- `AppRadius`: button 14, tab 16, card 20, chip 999
- `AppShadow.card`: 0 1 2 rgba(15,23,42,.04) + 0 8 24 rgba(15,23,42,.06) · dark ไม่ใช้เงา ใช้ขอบ 1 px แทน
- `AppMotion`: short 200 ms, medium 320 ms, pulse 1.6 s, curve easeOutCubic · `AppMotion.of(context)` คืนค่า 0 เมื่อ reduce motion

### 5.2 ต่อเข้ากับ `_buildTheme` โดยไม่ทำให้หน้าอื่นพัง

1. สร้าง `class SakTokens extends ThemeExtension<SakTokens>` (มี `light`, `dark`, `copyWith`, `lerp`) + `extension on BuildContext { SakTokens get sak => Theme.of(this).extension<SakTokens>()!; }`
2. ใน `_buildTheme` เพิ่ม **บรรทัดเดียว** ใน `base.copyWith(...)`: `extensions: [isDark ? SakTokens.dark : SakTokens.light]`
3. **ไม่แก้** `colorScheme`, `elevatedButtonTheme`, `cardTheme` ฯลฯ → หน้าอื่นยังเป็น Cyan เหมือนเดิม 100%
4. หน้าคิว/หน้าซักใช้ปุ่มจาก `app_buttons.dart` ที่กำหนด style เอง จึงไม่พึ่ง theme เดิม
5. การเปลี่ยนทั้งแอปเป็น navy (`primaryColor`) แยกเป็นการตัดสินใจ D2 ทำทีหลังได้โดยแก้ `colorScheme` จุดเดียว

---

## 6. แอนิเมชัน

| เหตุการณ์ | พฤติกรรม | เวลา | reduce motion |
|---|---|---|---|
| **เปลี่ยนขั้นไปข้างหน้า** (1→2, 2→3) | การ์ดหน้าเดิมหด (scale 1→0.96) + จาง + เลื่อนขึ้น 16 px แล้ว "พับ" เป็นแถบ ✓ (`SizeTransition` ของแถบใหม่) · การ์ดใหม่โผล่จากตำแหน่งขอบการ์ดด้านล่าง (เลื่อนขึ้นจาก +24 px + จาง) | 320 ms easeOutCubic | ตัดภาพทันที |
| **ถอยขั้น** (ยกเลิกคิว / หมดเวลา → 1) | ทิศกลับ: การ์ดเลื่อนลงไปเป็นขอบ แถบ ✓ หดหาย | 320 ms | ตัดภาพทันที |
| **เปลี่ยนสถานะในขั้นเดียวกัน** (4↔5, 2↔3, 6→7) | crossfade เนื้อหาในการ์ด + `AnimatedSize` ความสูง (ไม่เลื่อนการ์ด) | 200 ms / 250 ms | ตัดภาพทันที |
| **นับถอยหลังขั้น "ถึงคิว"** | ตัวเลข mm:ss อัปเดตทุก 1 วิ (จัดตามวินาทีนาฬิกา ไม่ drift) · tabular จึงไม่กระตุก · แถบ progress ลดลงทีละวินาที · 60 วิสุดท้ายชิปเปลี่ยนเป็น "⚠ ใกล้หมดเวลา" (ข้อความ+ไอคอน) | — | ตัวเลขยังเดิน (เป็นข้อมูล ไม่ใช่ motion) แถบไม่ tween |
| **ปุ่มกระพริบ** (`UrgentButton`) | วงรอบปุ่ม spread 4→10 px, alpha .30→.10 (ตาม `@keyframes pulse` ใน HTML) ไม่กระพริบตัวอักษร · หยุดเมื่อกดค้าง/หน้าไม่อยู่บนสุด (`TickerMode`) | 1.6 s วนซ้ำ | วงนิ่ง 4 px |
| การ์ดสถานะ "หยุดชั่วคราว" | จางเข้า | 200 ms | ตัดภาพ |

วิธีเคารพ reduce motion: อ่าน `MediaQuery.disableAnimationsOf(context)` (Android "นำภาพเคลื่อนไหวออก", iOS "ลดการเคลื่อนไหว") ผ่าน `AppMotion.of(context)` จุดเดียว · flutter_animate ใช้ helper `maybeAnimate()` ที่คืน child เดิมเมื่อปิดภาพเคลื่อนไหว · ไม่มีแอนิเมชันกระพริบเร็วกว่า 3 ครั้ง/วินาที

---

## 7. ลำดับงานแบ่งเฟส

แต่ละเฟส: `flutter analyze` ต้อง "No issues found!" + รันแอปได้ + commit แยกบน `Atiwat_Bowornkit_Workspace` (คุณ push เอง)

**สูตรทดสอบ demoMode** (`AppConstants.demoMode = true`: เวลาคิว 1 นาที, เอาผ้าออก 30 วิ, แจ้งล่วงหน้า 30 วิ, ใช้ต่อเนื่อง 3 นาที, พัก 1 นาที) ใช้ร่วมกับ `node tools/esp32_simulator/sim.js` และตั้ง `Washer_duration = 1` ของเครื่องทดสอบ

| สถานะ | วิธีทำให้เกิด |
|---|---|
| 1 | เครื่องว่าง ไม่มีคิว |
| 2 | เริ่มซักเครื่องเอง แล้วเปิดหน้าคิวเครื่องเดิม |
| 5 | ระหว่างซัก จองคิว (ถ้าหอมีเครื่องเดียว ระบบจะเลือกเครื่องนี้ → คิว 1) |
| 7 | จาก 5 พิมพ์ `finish` → `off` → รอ 30 วิ → นับถอยหลัง 1 นาที · ปล่อยหมดเวลา → ถอยกลับขั้น 1 |
| 6 | ซักรอบละ 1 นาที 3 รอบติดกัน (ไม่ใช้ `finish`) รอบถัดไปจะพักเครื่อง 1 นาที |
| 8 ขาดการเชื่อมต่อ | sim `offline` รอ ~2 นาที → `online` |
| 8 ปิดปรับปรุง | ตั้ง `Washer_status = 2` ใน Firebase Console เอง แล้วคืนเป็น 0 |
| 4, 3, 9 | ต้องใช้หลายบัญชี/บังคับ error → ทดสอบใน gallery (เฟส 2) + widget test · ถ้ามีบัญชีที่ 2 ทดสอบ 4 ของจริงได้ |

### เฟส 0 — ตั้งฐาน
- [ ] รัน `flutter analyze` กับงานที่ยังไม่ commit (queue_screen, wash_screen, ui_tokens) แก้จนผ่าน
- [ ] เปิดหน้าคิว + หน้าซักบนมือถือ ไล่สถานะ 1, 2, 5, 7 ตามสูตรด้านบน
- [ ] commit เป็น baseline
- ทดสอบ: analyze ผ่าน · ไม่มี error สีแดงตอนเปิด 2 หน้า

### เฟส 1 — Token กลาง + เปลี่ยนเป็น navy ทั้งแอป (D2)
- [ ] สร้าง `lib/app_tokens.dart` + `SakTokens` (ข้อ 5)
- [ ] `_buildTheme`: `colorScheme.primary` light **#101725** / dark **#9DB7E0** (onPrimary dark = #101725), `secondary` #204A87, พื้นหลัง #F5F7FA, ปุ่ม radius 14 · การ์ด radius 20 แต่ **คงเส้นขอบไว้** ก่อน (การ์ดขาวบนพื้น #F5F7FA ไม่มีขอบจะแบนเกินไป ปรับรายหน้าภายหลัง) + `extensions:`
- [ ] `AppConstants`: เพิ่ม `primaryOf(context)` / `accentOf(context)` (light/dark) · เปลี่ยนค่า `primaryColor` เป็น #101725 และ `accentColor` เป็น #204A87
- [ ] แทนที่ `AppConstants.primaryColor` ที่ใช้ตรง ๆ **97 จุดใน 21 ไฟล์** ด้วย `primaryOf(context)` (กันสี navy หายในโหมดมืด) — งานกลไก เปลี่ยนเฉพาะสี ต้องเอา `const` ออกบางจุด
- [ ] Splash: `splashLight` #EEF8FB → #F5F7FA + `android/app/src/main/res/values/colors.xml` ให้ตรงกัน (ยกเว้นไอคอนแอป)
- [ ] `UiTokens` อ่านค่าจาก token ใหม่ + แก้สีที่ไม่ผ่าน AA (ภาคผนวก A)
- ไม่แตะ: `successColor`, `warningColor`, `errorColor`, `offlineColor`, สีสถานะเครื่องใน `machine_status_card.dart`
- ทดสอบ: เปิดทุกหน้าทั้ง light และ dark — ล็อกอิน/สมัคร, splash, หน้าแรก + คิวของฉัน, รายชื่อหอ, แผนที่, หน้าหอ, sheet จองคิว, หน้าคิว, หน้าซัก + sheet จ่ายเงิน, เซนเซอร์ผ้า, แจ้งเตือน, ประวัติ, เติมเงิน, โปรไฟล์, แก้โปรไฟล์, ตั้งค่า, ช่วยเหลือ, drawer, navbar → ต้องไม่มีข้อความ/ไอคอนที่มองไม่เห็น ปุ่มกดได้ครบ · ตรวจ dark mode ว่าไม่มี navy บนพื้นมืด

### เฟส 2 — แยกสถานะ + gallery (ไม่มีการเปลี่ยนหน้าตา)
- [ ] ย้ายโค้ดตัดสินสถานะไป `lib/queue_view_state.dart` แบบคัดลอกเงื่อนไขตรงตัว (input: WASHER map, รายการคิว, uid, now → output: mode, step, position, eta, restUntil, restAhead, expiresAt, …)
- [ ] `test/queue_view_state_test.dart` ครบ 9 สถานะ + เคสลำดับ (เช่น maintenance ชนะ resting, offline จาก `Washer_last_seen`)
- [ ] `lib/dev/queue_gallery_main.dart` (`flutter run -t lib/dev/queue_gallery_main.dart`) แสดงทุกสถานะด้วยข้อมูลปลอม
- ทดสอบ: `flutter test` ผ่าน · เปิดหน้าคิวจริงแล้วผลเหมือนก่อนแยก (สถานะ 1, 2, 5, 7)

### เฟส 3 — Component ใหม่ (ยังไม่ใช้ในหน้าจริง)
- [ ] `lib/step_stack.dart`, `lib/app_buttons.dart` (ข้อ 4)
- [ ] `test/step_stack_test.dart`: 360×640 และ 390×844, textScale 1.0 / 1.3, light/dark → ไม่มี overflow, ปุ่มสูง ≥ 44, Semantics ของ `StatSplit` ถูกต้อง
- [ ] gallery แสดง component ทุกแบบ
- ทดสอบ: `flutter test` · ดู gallery บนมือถือจริง

### เฟส 4 — หน้าคิว: เส้นทางหลัก (2, 4, 7)
- [ ] `queue_screen.dart` ใช้ `QueueViewState` + `StepStack` สำหรับ `canJoin`, `waiting`, `myTurn`, `myTurnTimed` (สถานะอื่นยังใช้การ์ดเดิมชั่วคราว)
- [ ] การ์ด (2) เป็นแบบ preview สีขาวตาม HTML · (7) วงเหลือง + `CountdownText` + `UrgentButton`
- [ ] แอนิเมชันเลื่อนขั้นไปหน้า/ถอยหลัง
- [ ] ปุ่ม "ยกเลิกคิว" ในขั้น 3 สูง ≥ 44 (ตอนนี้ 40)
- ทดสอบ: สูตร 2 → 5 → 7 → หมดเวลา → ขั้น 1 · ทดสอบ 2 วินาที (ข้อ 8.5)

### เฟส 5 — หน้าคิว: สถานะนอกเส้นทาง (1, 3, 5, 6, 8, 9) + dialog
- [ ] การ์ด 4 บทบาทครบ (ข้อ 3) + แถบ ✓ ในสถานะหยุดชั่วคราว
- [ ] dialog ยกเลิกคิวแบบใหม่ + แอนิเมชันถอยขั้น
- [ ] `StackSkeleton` ตอนโหลด · ปุ่ม "ลองใหม่" สร้าง stream ใหม่ · จัดการ error ของ WASHER stream
- [ ] ลบ helper เดิมที่ไม่ใช้แล้ว (`split`, `bigCountdown`, `peek` ใน `_buildStageCard`)
- ทดสอบ: สูตร 1, 5, 6, 8 (ทั้ง 2 แบบ) บนมือถือจริง · 3, 4, 9 ใน gallery · dialog: กด "อยู่ในคิวต่อ" ต้องไม่เกิดอะไร

### เฟส 6 — หน้าซักเป็นขั้นที่ 4
- [ ] `WashScreen` เพิ่ม optional `bookedAt`, `turnAt` · `QueueScreen._openWashScreen` ส่งค่าให้
- [ ] โครง `StepStack(current: 4, peeks: 0)` + การ์ดกรมท่า "เหลือเวลา" + ไทม์ไลน์เดิมเป็นการ์ดรายละเอียด
- [ ] ก่อนจ่ายเงิน (เครื่องว่าง เปิดจาก QR): การ์ด preview "ใช้เวลาซัก" · ปุ่ม `PrimaryButton` "เริ่มซักผ้า · ฿20"
- [ ] overlay กำลังเริ่มเครื่องใช้ token ใหม่ · ลิงก์ "แจ้งปัญหา" สูง ≥ 44 (ตอนนี้ 36)
- ทดสอบ: เส้นทาง คิว → ถึงคิว → เริ่มซัก (เห็นแถบ ✓ 3 แถบ) · เส้นทาง สแกน QR เครื่องว่าง → ซัก (ไม่มีแถบ ✓) · จ่ายเงินและตัดยอดถูกเหมือนเดิม

### เฟส 7 — เก็บงาน: motion, a11y, จอเล็ก, dark mode, เอกสาร
- [ ] `AppMotion` ครอบทุกแอนิเมชัน · Android "นำภาพเคลื่อนไหวออก" แล้วไม่มีอะไรเลื่อน/กระพริบ
- [ ] TalkBack: อ่านลำดับ ป้ายขั้น → แถบ ✓ → "คิวที่ 2 ซักได้ประมาณ 15:20 น." → ปุ่ม · นับถอยหลังไม่ประกาศทุกวินาที
- [ ] จอ 360×640 + ขนาดตัวอักษรระบบ 130% ทุกสถานะ (ข้อ 8.1–8.2)
- [ ] dark mode ทุกสถานะ (ข้อ 8.3) · ตรวจคอนทราสต์ตามภาคผนวก A
- [ ] ลบ `ui_tokens.dart` เมื่อไม่มีใครใช้ · อัปเดต `CHANGELOG.md`, `Queue_Function.md`
- ทดสอบ: เช็กลิสต์ด้านบนครบ + `flutter analyze` + `flutter test`

---

## 8. ความเสี่ยงและเรื่องที่ต้องตัดสินใจ

### 8.1 ข้อความไทยยาวทำให้การ์ดสูงเกิน
- จุดเสี่ยง: (7) "ไปที่เครื่องซักผ้า 01 แล้วกด "เริ่มซักผ้า" · ไม่เริ่มภายใน 15:30 น. คิวจะส่งต่อ" (2–3 บรรทัด), (6) note พักเครื่อง, ชื่อเครื่องยาว
- ข้อเสนอ: การ์ดหน้ามี **ข้อความเกิน StatSplit ได้ไม่เกิน 2 บรรทัด** (`maxLines: 2`) ส่วนที่ยาวกว่าย้ายไปบรรทัด "ถัดไป" ใต้สำรับหรือ help sheet · ชื่อเครื่องใน `NoteRow` ตัดด้วย ellipsis · ตัวเลข Display อยู่ใน `FittedBox(scaleDown)`

### 8.2 จอเล็ก 360 px (สูง 640)
- ประมาณความสูงสถานะ 7: แถบบน 68 + ป้าย 24 + แถบ ✓ ×2 120 + การ์ด ~260 + ขอบ 26 + การ์ดผ้า 80 + ปุ่มล่าง ~150 ≈ **730 > 640**
- ข้อเสนอ: เนื้อหาเลื่อนได้ (ปุ่มล่างติดจอเสมอ) · เมื่อความสูงจอ < 700 ให้ **รวมแถบ ✓ เป็นแถบเดียว** "✓ จองคิว 14:02 · รอคิว 15:20" และซ่อนการ์ดผ้าในขั้น 3 ถ้าไม่มีผ้าค้าง · gutter 16 เมื่อกว้าง < 360 · ต้องให้การ์ดหน้าพ้นขอบล่างเสมอ (กฎ 2 วินาที)

### 8.3 Dark mode
- การ์ดกรมท่า #101725 บนพื้น dark #0F172A คอนทราสต์ 1.0 = การ์ดหายไป → ใช้การ์ด #1A2740 + ขอบ #334155
- Accent #204A87 บน #1E293B = 1.67 (ไม่ผ่าน) → dark ใช้ #9DB7E0 (7.16)
- ปุ่มหลัก navy บนพื้นมืดมองไม่เห็น → dark ใช้พื้น #9DB7E0 ตัว #101725 (8.78)
- แอปมีสวิตช์ dark mode ของตัวเอง (`AppProvider.isDarkMode`) — ต้องทดสอบทั้ง 2 โหมดทุกเฟส

### 8.4 ต้องเปลี่ยน logic ใน `queue_service` ไหม
**ไม่จำเป็น** ทุกข้อมูลที่แบบ 4 ต้องการมีครบแล้ว (ข้อ 1.3) งานที่ใกล้เคียงซึ่งยังถือเป็น UI:
- แยกโค้ดตัดสินสถานะไป `queue_view_state.dart` แบบคัดลอกตรง (เฟส 2) มี test ยืนยันว่าไม่เปลี่ยน
- สร้าง stream ใหม่ตอนกด "ลองใหม่"
- ส่ง `bookedAt` / `turnAt` ให้ WashScreen ผ่าน constructor

**ข้อเสนอแยก (ไม่อยู่ในแผน ต้องอนุมัติต่างหาก):**
- S1 ใช้ `DormBookingService.isBusy/isOffline` แทนโค้ดที่เขียนซ้ำในหน้าคิว (เงื่อนไขเหมือนกันทุกตัว แต่เป็นการแก้จุดที่ logic อยู่)
- S2 เรียก `DormBookingService.preview()` (มีอยู่แล้ว อ่านอย่างเดียว) ในสถานะ 3/8 — อ่าน Firestore เพิ่ม ~2×จำนวนเครื่องในหอ ต่อการเปิดหน้า
- S3 เครื่องที่ไม่มีเอกสาร WASHER ตอนนี้ถูกตีความเป็น "ว่าง" (`w = {}` → status 0) → เสนอให้เป็นสถานะ 9 "ไม่พบเครื่อง"

### 8.5 การทดสอบ "2 วินาที"
แคปหน้าจอสถานะ 2, 4, 5, 6, 7 ให้คน 3 คนดูคนละ 2 วินาที แล้วถาม "คิวที่เท่าไหร่ / ซักได้กี่โมง" ต้องตอบถูกทุกคน (สถานะ 7 คำตอบคือ "ถึงคิวแล้ว / เหลือ mm:ss")

### 8.6 เรื่องที่ขอให้ตัดสินใจ

| # | เรื่อง | ตัวเลือก | ข้อเสนอ |
|---|---|---|---|
| D1 | ฐานโค้ด | ก) ต่อจากงานที่ยังไม่ commit (Clean & Soft) · ข) ย้อนกลับไป HEAD แล้วเริ่มใหม่ | **ก** มีแถบ ✓/ขอบการ์ด/Ticker แล้ว |
| D2 | สี navy ทั้งแอป | ก) ThemeExtension เฉพาะหน้าคิว/ซักก่อน · ข) เปลี่ยน `colorScheme.primary` ทั้งแอปตอนนี้ | **เลือก ข** (ดูเฟส 1) |
| D3 | สถานะ 2 "ถ้าจอง ได้คิวที่ N" | การจองเป็นระดับหอ ระบบอาจเลือกเครื่องอื่น · ก) เขียน "ถ้าจองเครื่องนี้" + หมายเหตุ · ข) ใช้ `preview()` (S2) | **เลือก ข ค่าจริง** (ข้อ 3.3) ทำในเฟส 4 |
| D4 | สถานะนอกเส้นทาง | ก) การ์ด 4 บทบาทในสำรับเดียว (ข้อ 3) · ข) หน้าแยกตามที่ HTML บอกเป็นจุดอ่อน | **ก** |
| D5 | ทางเลือกตอนปิดปรับปรุง | ก) ปุ่มไปหน้าหอ · ข) รายการเครื่องในการ์ด (S2) | **ก** |
| D6 | ปุ่มเล็ก "ยกเลิกคิว" ในขั้น "ถึงคิว" | HTML ไม่มี · ก) คงไว้ (สูง 44) · ข) ย้ายไปเมนู/ลบ | **ก** ผู้ใช้ที่ไม่มาจะได้ปล่อยคิวเร็ว |
| D7 | dialog ยกเลิกคิว | ก) dialog กลางจอแบบ HTML · ข) bottom sheet | **ก** |
| D8 | จอเตี้ย < 700 | ก) รวมแถบ ✓ เป็นแถบเดียว · ข) ให้เลื่อนอย่างเดียว | **ก** |
| D9 | หน้าซักเปิดจาก QR | ก) "ขั้นที่ 4 จาก 4" ไม่มีแถบ ✓ · ข) ไม่แสดงป้ายขั้นเลย | **ข** ผู้ใช้ที่ไม่ได้จองคิวไม่ต้องเห็นขั้น |
| D10 | ลูกศร ▾ สลับเครื่องที่ชื่อหน้า | ก) แสดงเมื่อมี ≥ 2 คิว (เหมือนตอนนี้) · ข) แสดงเสมอแบบ HTML | **ก** |
| D11 | ตัวเลข tabular | ต้องเช็กว่าฟอนต์ IBM Plex Sans Thai ที่ bundle มี `tnum` ถ้าไม่มี ใช้กล่องกว้างคงที่ต่อหลัก | ตรวจในเฟส 3 |

---

## ภาคผนวก A · คอนทราสต์ (คำนวณตามสูตร WCAG)

| ข้อความ / พื้น | อัตรา | ผล |
|---|---|---|
| #FFFFFF / #101725 | 17.9 | ✅ |
| #C9D5E8 / #101725 | 12.1 | ✅ |
| #204A87 / #FFFFFF | 8.8 | ✅ |
| #101725 / #E9EEF6 (ปุ่ม Soft) | 15.4 | ✅ |
| #475569 / #F5F7FA | 7.1 | ✅ |
| **#64748B / #F5F7FA** | **4.43** | ❌ ใช้ text3 ได้บนพื้นขาวเท่านั้น → ป้าย "ขั้นที่ N จาก 4" และ "ถัดไป: …" (ตอนนี้ใช้ `mutedOf` = #64748B บนพื้นเทา) ต้องเปลี่ยนเป็น #475569 |
| #64748B / #FFFFFF | 4.76 | ✅ |
| ชิป #166534/#DCFCE7 · #1D4ED8/#DBEAFE · #92400E/#FEF3C7 · #475569/#F1F5F9 · #B91C1C/#FEE2E2 | 6.5 · 5.5 · 6.4 · 6.9 · 5.3 | ✅ |
| **ชิปพักเครื่องตอนนี้ #8D6E63/#EFE4DF** (`UiTokens.rest`) | **3.71** | ❌ เปลี่ยนเป็น #92400E/#FEF3C7 |
| ชิปถึงคิวตอนนี้ #8A5A00/#FBEFC5 | 5.15 | ✅ (แต่ปรับให้ตรง HTML) |
| dark: #94A3B8 / #1E293B · #9DB7E0 / #1E293B · #C9D5E8 / #1A2740 | 5.7 · 7.2 · 10.1 | ✅ |
| **dark: #204A87 / #1E293B** | **1.67** | ❌ dark ใช้ #9DB7E0 |
| วงเหลือง #FCD34D (ตกแต่ง คู่กับหัวข้อ+ชิป) | — | ไม่ใช่ตัวสื่อเดียว ✅ |

## ภาคผนวก B · ข้อความใหม่ที่ต้องเพิ่ม (นอกนั้นใช้ของเดิมในโค้ด)

มาจาก HTML: "ถ้าจอง ได้คิวที่", "คิวเครื่องนี้ {n} / 5 · รอบนี้เสร็จ {HH:MM} น.", "คุณเป็นคิวถัดไป!", "เครื่องจะว่างประมาณ {HH:MM} น.", "เครื่องปิดปรับปรุง", "เครื่องขาดการเชื่อมต่อ", "ตอนนี้ยังจองคิวเครื่องนี้ไม่ได้ ลองเครื่องอื่นในหอนี้", "จองคิว · ให้ระบบหาเครื่องให้", "อยู่ในคิวต่อ"
ใหม่จากแผนนี้: "หยุดชั่วคราว", "ถัดไป: ซัก (ไม่ต้องรอคิว)", "คุณยังอยู่ในคิวที่ {n} ของเครื่องนี้", "ดูเครื่องอื่นในหอ", "ใกล้หมดเวลา", "รอคิวแรกมาเริ่ม"

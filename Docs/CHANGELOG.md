# บันทึกการเปลี่ยนแปลง (Changelog)

รายการใหม่อยู่บนสุด · ⚠️ = กระทบข้อมูลใน Firebase หรือทีม WebApp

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

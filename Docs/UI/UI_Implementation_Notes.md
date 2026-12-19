# บันทึกการทำ UI Hero A (16 ธ.ค. 2026)

ทำตาม `CLAUDE_UI_TASK.md` Phase 0–5 · commit บน branch `Atiwat_Bowornkit_Workspace`

## ต้องทำต่อ (ผู้ใช้)
1. `flutter pub get` (เพิ่ม `flutter_svg`) แล้ว `flutter analyze` — โค้ดชุดนี้ยังไม่เคยคอมไพล์ (เครื่องที่เขียนไม่มี Flutter SDK) ตรวจได้แค่วงเล็บ/import ด้วยสคริปต์
2. เปิด `flutter run -t lib/dev/hero_kit_gallery_main.dart` ดู component ทั้งหมด (light/dark)
3. เปิด `flutter run -t lib/dev/queue_gallery_main.dart` ดู 9 สถานะคิว
4. Supabase: สร้าง bucket `reports` (public read) + policy ให้ผู้ใช้ที่ล็อกอิน insert ได้ — ไม่มี bucket = ส่งรายงานได้แต่ไม่มีรูป (แอปแจ้ง "แนบรูปไม่สำเร็จ")
5. แจ้งทีมเว็บ: REPORT มี `Report_image` · USER มี `Saved_dorm_ids`

## ไฟล์ใหม่
| ไฟล์ | เนื้อหา |
|---|---|
| `lib/sak_art.dart` | `SakArt.*` ภาพวาด SVG + `Mascot` + `CornerBadge` |
| `lib/hero_kit.dart` | `HeroPage` `HeroHeader` `HeroTopBar` `HeroIconButton` `HeroTextButton` `HeroChip` `WarmPill` `StatusPill` `StepBar4` `OverlapCard` `SoftCard` `CardTitle` `FieldLabel` `BottomCta` `OutlineCtaButton` `StatGrid` `CountdownBig` `HeroRing` `HighlightBanner` `InfoLine` `thaiTime()` |
| `lib/dorm_status.dart` | `DormAvailability` (ว่าง n/total + เวลาเร็วสุด) · `MyUsage` (สถิติเดือนนี้) · `SavedDormsService` |
| `lib/my_queues_screen.dart` | หน้ารายการคิวของฉัน (ห่อ `MyQueuesSection` เดิม) |
| `lib/dev/hero_kit_gallery_main.dart` | หน้า demo |
| `assets/svg/*` | คัดลอกจาก mockups/svg (ลบ `<text>` ใน coin/ticket/tag_code แล้วซ้อนตัวอักษรด้วย Flutter · เปลี่ยน #101725 → #13304F ในมาสคอต) |

## จุดที่ต่างจาก mockup / เอกสาร (พร้อมเหตุผล)
| หน้า | ต่างอย่างไร | เหตุผล |
|---|---|---|
| ทั้งแอป | `onPrimaryMuted` F0F6FF · `text3` 566E88 | ค่าในเอกสารไม่ผ่าน WCAG AA |
| 01 | เวอร์ชันมาจาก `AppConstants.appVersion` | ห้ามเพิ่ม package_info_plus — ต้องแก้มือเมื่อขึ้นเวอร์ชัน |
| 01 | แสดงข้อความสถานะการโหลดเดิมเหนือเวอร์ชัน | ห้ามลบ state เดิม |
| 03 | รหัสผ่าน "อย่างน้อย 6 ตัวอักษร" (mockup เขียน 8) | กติกาเดิมของ Firebase/แอป = 6 ไม่เปลี่ยน logic |
| 03, 24 | ลิงก์ข้อกำหนด/นโยบาย ขึ้น "กำลังจัดทำ" | ยังไม่มีเนื้อหา |
| 04 | หลังส่ง หัวข้อเปลี่ยนเป็น "ส่งลิงก์แล้ว!" + ปุ่มส่งซ้ำ 60 วิ | รวมหน้าส่งแล้วเดิมเข้าหน้าเดียว |
| 05 | การ์ด "กำลังซักอยู่" ยังแสดงเหนือกริด 2×2 เมื่อมีรอบที่ทำงาน | ห้ามลบ state เดิม |
| 05 | การ์ดแจ้งปัญหา → เลือกเครื่องได้ทุกหอ | ไม่มีบริบทหอในหน้าแรก |
| 10 | ไอคอนตึกใช้ภาพวาด (ไม่ใช่ไอคอนเส้นในกล่อง) · ดาวแสดงอย่างเดียว (บันทึก/เลิกบันทึกที่หน้า 11) | กฎข้อ 7 |
| 10 | ปิดปรับปรุงทั้งหอแสดง "ปิดปรับปรุง" ไม่มีเวลา | ไม่มีข้อมูลเวลาสิ้นสุด |
| 11 | หัวรูปหอเลื่อนไปกับเนื้อหา (ไม่ pin แบบ SliverAppBar เดิม) | ให้การ์ดจองคิวทับขอบรูปได้ 52 px |
| 13 | ไม่มีการ์ดน้ำหนักผ้า (load cell) แล้ว เหลือบรรทัด "ยังมีผ้าของรอบก่อน" | ตัดหน้า 17 / ไม่แสดงตัวเลข |
| 14 | กด "ชำระเงินและเริ่มซัก" เริ่มทันที (เลิกใช้ sheet ยืนยันเดิม) | ปุ่มบอกราคา + ยอดคงเหลือหลังหักแล้ว ตาม mockup |
| 14 | เวลา "เริ่มซักภายใน" = เวลาถึงคิว + 10 นาที (คำนวณ) · เปิดจาก QR ไม่มีนับถอยหลัง แสดงเวลาซักแทน | WashScreen ไม่ได้รับ Queue_expires_at |
| 16 | หน้าซักเสร็จแสดงหลังนับถอยหลังจบในหน้านี้ · สถานะผ้าจาก `WASHER.Clothes_detected` | ใช้ข้อมูล load cell เดิม |
| 18 | ไม่มีปุ่มสลับกล้องหน้า/หลัง | mockup มีแค่ไฟฉาย |
| 21 | เวลาหมดอายุ QR = `created_at` + 10 นาที (แสดงผลอย่างเดียว) · หมดเวลา → ปุ่ม "สร้าง QR ใหม่" (ยกเลิกรายการเดิม) | TOPUP_HISTORY ไม่มีฟิลด์หมดอายุ |
| 21 | "บันทึก QR ลงเครื่อง" = เปิดรูป QR ในเบราว์เซอร์ | ห้ามเพิ่ม package บันทึกรูป |
| 21 | QR ยังเป็นรูปจำลองจาก promptpay.io/0812345678 | เดิม |
| 24 | ไม่มีสวิตช์ "แจ้งเตือนเมื่อใกล้ถึงคิว" · ไอคอนไม่อยู่ในกล่องสี | ไม่มีการตั้งค่านี้ในแอป · กฎข้อ 7 |
| 25 | ป้ายเลขเครื่องอ่าน `Washer_number` / เลขท้าย `Washer_name` (1 read ต่อเครื่อง) · type `wash` แยกเริ่ม/เสร็จจากหัวข้อ | NOTIFICATION ไม่มีเลขเครื่อง/ชนิดแยก |
| 26 | การ์ดติดต่อ 3 ใบ (มี LINE) ไอคอนไม่อยู่ในกล่อง | คงช่องทางเดิม · กฎข้อ 7 |
| 27 | ชิปเติมหัวข้อลงช่องข้อความ (แก้เองได้) | คงฟิลด์ `Report_name` เดิม |
| 29 | ใช้ภาพเหรียญแทนไอคอนกระเป๋าในกล่อง | กฎข้อ 7 |

---

# รอบ 2 · mockup อัปเดต 19 ธ.ค. 2026

เปลี่ยนจากรอบแรก: style guide · หน้า 05, 10, 11, 14 · หน้าใหม่ 14b · หน้า 25 · ชุดไอคอน duotone `icon_*.svg` 19 ไฟล์

## การตัดสินใจของผู้ใช้ (19 ธ.ค.)
| # | เรื่อง | ตัดสิน |
|---|---|---|
| 1 | ป้าย "เต็ม" | สีเหลือง (`StatusTone.warn` · highlight/onHighlight) **ทุกหน้า** ตาม style guide — ภาพหน้า 05 ที่เป็นเทาไม่ใช้ |
| 2 | ดาวบันทึกหอในหน้า 10 | **ใส่** (ภาพหน้า 10 ไม่มี แต่ผู้ใช้สั่งเพิ่ม) |
| 3 | รหัสผ่านขั้นต่ำ | **6 ตัวอักษร** ตามโค้ดเดิม (ภาพหน้า 03 เขียน 8 — ไม่ใช้) |
| 4 | เวลาซักใน demoMode (< 1 นาที) | `BigDuration` แสดงเป็น "วินาที" แทน "นาที" |
| 5 | ข้อเสนออื่นในแผน Phase 0 (StatusPill ไม่มีจุด, คง onPrimaryMuted F0F6FF / text3 566E88, `_fromQueue` จาก `turnAt`, สี SakIcon ใน dark mode ฯลฯ) | อนุมัติตามที่เสนอ |

## ความคืบหน้า
- Phase 1 · `c3c24c4` token สีไอคอน duotone (`DuoIconVariant`, `SakTokens.duoIcon`) · analyze ผ่าน · test 71/72 (ตัวที่ไม่ผ่าน = `widget_test.dart` ตัวอย่างนับเลขของ Flutter ที่พังมาตั้งแต่สร้างโปรเจกต์)
- Phase 2 · ไอคอน duotone 19 ไฟล์ใน `assets/svg/icon_*.svg` (คัดลอกจาก mockup ไม่แก้) · `SakIcon(SakIconName, size, variant)` + `SakIcon.scanOnPrimary()` ใน `lib/sak_art.dart` แทนสีด้วย `ColorMapper` ของ flutter_svg · test ใหม่ `test/sak_icon_test.dart` · ตรวจภาพจริงครบ 4 variant × light/dark แล้ว (dark inactive: จุดใช้ `darkBorder` ไม่งั้น ฿ บนเหรียญหาย)
- Phase 3 · `hero_kit.dart`: `BigDuration` (นาที 72/700 warm · < 1 นาทีแสดงวินาที) · `HeroNote` (tone highlight / glass) · `StatusPill` ไม่มีจุด padding 4/12 12/700 · `navbar.dart` ใช้ `SakIcon` (active/inactive) + `SakIcon.scanOnPrimary` · gallery เพิ่ม SakIcon/BigDuration/HeroNote/ป้ายเต็ม · test ใหม่ `test/hero_kit_round2_test.dart` · ตรวจภาพจริง light/dark แล้ว

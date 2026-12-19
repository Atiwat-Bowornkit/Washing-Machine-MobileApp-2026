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
- Phase 4 ชุด B (05 · 10 · 11):
  - 05 `home_screens.dart`: กระดิ่ง + ปุ่มลัด 4 ใบใช้ `SakIcon` (bell · ticket · dormstar · keypad · report) · การ์ดหอ: ดาว toggle มุมขวาบน (`SaveStarButton` 44×44 · Semantics toggled) · เอาลูกศร > ออก · ป้ายใช้ `DormAvailPill` (ว่าง เขียว · **เต็ม เหลือง** · ปิด เทา) · หอไม่มีรูป = `SakIcon` building บนพื้น soft
  - 10 `all_dormitories_screen.dart`: เอาแถบจุดสถานะเครื่อง (`WasherSlotBar`) ออก · ใต้ตัวเลข n/total เป็นป้ายมีพื้นสี · ไอคอนหอ `SakIcon` building · **เพิ่มดาวบันทึกหอ** (ผู้ใช้สั่ง — ภาพไม่มี) วางระหว่างชื่อกับตัวเลข
  - 11 `dormitory_detail_screen.dart`: สถานะเครื่องเป็น `StatusPill` (พร้อมใช้งาน · กำลังทำงาน · พักเครื่องถึง HH:MM น. · มีผ้าอยู่ในเครื่อง · ปิดปรับปรุง · ขาดการเชื่อมต่อ) ตามด้วย "ตำแหน่ง · kg" · ดาวบนหัวเมื่อบันทึกแล้ว = ดาวเหลือง duotone
  - ต่างจาก mockup: ดาว "ยังไม่บันทึก" ใช้เส้น `text3` (#566E88) แทน #8CA0B8 ให้ผ่าน 3:1 · ป้าย "ว่าง n/total" ในการ์ดจองคิวหน้า 11 ไม่มีจุดนำหน้า (ยึด style guide) · `DuoIconVariant.outline` เพิ่มใหม่สำหรับดาว
- Phase 4 ชุด C (14 · 14b) `wash_screen.dart` `_buildReady`:
  - แยก 14/14b ด้วย `_fromQueue` (= มี `turnAt`) — ไม่แก้ constructor/จุดที่เรียก
  - 14: Hero 418 · StepBar4(2) · ชิป "ถึงคิวแล้ว · <ชื่อเครื่อง>" (จุดเหลือง) · `BigDuration` · `HeroNote` highlight "เริ่มก่อน HH:MM น. …" (เวลาจาก `queueTurn`; เลยเวลาแล้วเปลี่ยนเป็น "หมดเวลาเริ่มซักแล้ว …" — การส่งคิวต่อยังเป็น logic เดิม)
  - 14b: Hero 366 · ไม่มี StepBar4 · ชิป "พร้อมใช้งาน · ไม่มีคิว" (จุดเขียว) · `HeroNote` glass "ไม่ต้องจองคิว …"
  - เอานับถอยหลัง mm:ss ตัวใหญ่ออก · StatGrid 3 ช่อง ราคา/ความจุ/ตำแหน่ง (เลิกแสดงยี่ห้อ → ไม่อ่าน WASHER_BRAND แล้ว) · การ์ด "ถ้าเริ่มตอนนี้" · บรรทัดล่าง "ยอดเงิน ฿x · คงเหลือหลังหัก ฿y"
  - หน้า 13 · 15 · 16 · 18 · 28 · 29 ภาพไม่เปลี่ยนจากรอบแรก → ไม่แก้
- Phase 4 ชุด E (25) `notification_list_screen.dart`: ไอคอนรายการเป็น `SakIcon` 34 ไม่มีกล่อง/ป้าย — ถึงคิว washer · `wash_soon` timer · `topup` coin · ซักเสร็จ shirt · เริ่มซัก washer · `queue`/`queue_soon` ticket · `clothes_left` washer · อื่น ๆ bell · อ่านแล้ว = variant read · เลิกใช้ `_WasherNumberArt` (ไม่อ่าน WASHER เพื่อหาเลขเครื่องแล้ว)
- หน้า 05 เพิ่มเติม: การ์ด "กำลังซัก" ใช้ `SakIcon` washer แทนไอคอนเส้นในกล่อง · ปุ่ม "+ เติมเงิน" ใช้ `SakIcon` plus (บังคับสี light เพราะปุ่มพื้นขาวเสมอ — `SakIcon.brightness`)
- ชุด A (01–04) · D (20–22) ภาพไม่เปลี่ยน → ไม่แก้
- Phase 5 · ตรวจรวม (20 ธ.ค.): `flutter analyze` ไม่มี issue · `flutter test` 79 ผ่าน / 1 ไม่ผ่าน (`widget_test.dart` ตัวอย่างนับเลขของ Flutter — พังตั้งแต่สร้างโปรเจกต์) · ไฟล์หน้าที่แก้รอบ 2 ไม่มี `Color(0x…)` ใหม่ และข้อความไทยผ่าน `translate()` ครบ · ไล่ `QueueView` 10 สถานะ (free · canJoin · full · waiting · next · resting · myTurn · myTurnTimed · ปิดปรับปรุง · offline) light + dark ไม่มี exception layout ตรง style guide · หน้า 05/10/14/14b วาดตรวจด้วยฟอนต์จริงแล้ว
- ยังต้องตรวจบนเครื่องจริง: หน้าที่ต่อ Firebase ทั้งหน้า (05 · 10 · 11 · 14/14b · 25) light/dark · กดดาวบันทึกหอ (ต้องให้ rules อนุญาตแก้ `USER.Saved_dorm_ids` ของตัวเอง)

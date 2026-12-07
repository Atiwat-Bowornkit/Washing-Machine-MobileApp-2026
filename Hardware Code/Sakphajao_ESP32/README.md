# ESP32 — Sakphajao Washer Controller

เฟิร์มแวร์: `Hardware Code/Sakphajao_ESP32/Sakphajao_ESP32.ino` (แทน `ESP32 Code` และ `esp32/Sakphajao_Washer` เดิม)
รวม: รีเลย์สั่งเครื่อง · ACS712 · YF-S201 · Load cell + HX711 · Realtime Database · SENSOR_HISTORY · USAGE_HISTORY · ระบบคิว · แจ้งเตือน (Firestore + FCM)

การอ่านค่ากระแสไฟและน้ำใช้วิธีเดียวกับ `Hardware Code/Tests/ExampleCode/ExampleCode.ino`
- กระแส: สุ่ม `analogRead` 1 วินาที → RMS → `× VREF/4095 × 1.5 ÷ 0.066` ต่ำกว่า 0.3 A = 0 · กำลังไฟ `P = 220 × I`
- น้ำ: interrupt นับพัลส์ (debounce 2 ms, ต้องต่อเนื่อง 5 พัลส์) → `L/min = Hz ÷ 7.5`
- เพิ่ม: พลังงาน `energy_Wh` สะสมต่อนาที (SENSOR_HISTORY) และต่อรอบซัก (USAGE_HISTORY)

## 1. ต่อสาย

| อุปกรณ์ | ขา ESP32 | หมายเหตุ |
|---|---|---|
| รีเลย์ Power | GPIO33 | เหมือนเดิม |
| รีเลย์ Start | GPIO32 | เหมือนเดิม |
| รีเลย์ ปรับรอบซัก | GPIO25 | ใหม่ · กด 3 ครั้งตอนเริ่มซัก (โหมดเร็วสุด) |
| รีเลย์ ปรับรอบปั่น | GPIO26 | ใหม่ · กด 3 ครั้งตอนเริ่มซัก |
| ACS712-30A OUT | GPIO34 | ผ่านตัวแบ่งแรงดัน (DIVIDER_RATIO = 1.5) |
| YF-S201 สัญญาณ (เหลือง) | GPIO27 | สัญญาณ 5V → ต้องลดเหลือ ≤ 3.3V (เช่น 10k/20k) · แดง 5V · ดำ GND |
| HX711 DT | GPIO19 | Load cell 50kg ×4 (full bridge 4 สาย) ต่อขนานเข้า HX711 ตัวเดียว · VCC 3V |
| HX711 SCK | GPIO18 | ห้ามใช้ GPIO22 (ขา LED บนบอร์ด → ค่าเพี้ยน 4194303 / −7340033) |

> **เครื่องซักผ้าที่ใช้: Hitachi SF-100HJ ฝาบน 10 กก.** วางบนโหลดเซลล์ 50kg × 4 (รับรวม 200 กก.) · ตัวเครื่อง + แท่นอ่านได้ ≈ 50.6 กก. + ผ้าแห้ง ≤ 10 กก. + น้ำระหว่างซัก ยังอยู่ในช่วงที่รับได้ · หลังวาง/ย้ายเครื่องให้พิมพ์ `setup`
> Load cell 50kg แบบ 4 สาย 4 ตัว (แดง E+ · ดำ E− · เขียว A+ · ขาว A−) ต่อขนานเข้า HX711 ตัวเดียวโดยตรง (ไม่ผ่าน shield) แล้วอ่านเป็นน้ำหนักรวม

## 2. ติดตั้ง Library (Arduino IDE → Library Manager)

- **Firebase Arduino Client Library for ESP8266 and ESP32** (Mobizt, `Firebase_ESP_Client`) v4.4.x
- **HX711 Arduino Library** (Bogdan Necula)
- Board: **ESP32 Dev Module** (ใช้กับ LOLIN32 Lite ได้)
- **Tools → Partition Scheme → "Huge APP (3MB No OTA/1MB SPIFFS)"** ⚠️ ต้องตั้ง — โค้ดใหญ่ ~1.33 MB เกินค่าเริ่มต้น 1.25 MB
  (ถ้าไม่ตั้งจะขึ้น `Sketch too big` / `text section exceeds available space in board`)

## 3. ตั้งค่า Firebase (ทำครั้งเดียว)

1. **โปรเจกต์ต้องตรงกับแอป** — ใช้ `washing-machine-web` (แอป Android อ่านจาก `android/app/google-services.json`)
2. **สร้าง Realtime Database** (Build → Realtime Database → Create) แล้วนำ URL ไปใส่ทั้ง
   - `secrets.h` → `FIREBASE_DATABASE_URL`
   - `lib/constants.dart` → `AppConstants.rtdbUrl`
3. **Service account** (Project settings → Service accounts → Generate new private key) นำ `client_email` และ `private_key` ใส่ใน `secrets.h`
   ใช้สำหรับส่ง FCM HTTP v1 (Spark/Free plan ใช้ได้ ไม่ต้องมี Cloud Functions) และให้ ESP32 อ่าน/เขียนแบบ admin
4. คัดลอก `secrets.h.example` → `secrets.h` แล้วใส่ WiFi / WASHER_DOC_ID (ไฟล์นี้ถูก gitignore ไว้)

### Realtime Database rules
```json
{
  "rules": {
    "washers": { ".read": "auth != null", ".write": false }
  }
}
```

### Firestore rules (เพิ่มส่วนคิว — ปรับให้เข้ากับ rules เดิม)
```
match /WASHER/{washerId} {
  // แอปต้องอัปเดต Queue_count ได้ตอนจอง/ยกเลิกคิว และ Current_Usage_ID ตอนเริ่มซัก
  allow read, update: if request.auth != null;

  match /QUEUE/{queueId} {
    allow read: if request.auth != null;
    allow create: if request.auth != null && request.resource.data.Queue_User_ID == request.auth.uid;
    allow delete: if request.auth != null && resource.data.Queue_User_ID == request.auth.uid;
    allow update: if request.auth != null;   // เรียง Queue_position ใหม่
  }
  match /SENSOR_HISTORY/{docId} {
    allow read: if request.auth != null;      // Dashboard Admin/Owner
    allow write: if false;                    // ESP32 เขียนด้วย service account
  }
}
```

## 4. Calibrate

- **ปิด Load cell ชั่วคราว**: ตั้ง `USE_LOADCELL = false` ที่หัวไฟล์ `.ino` — ระบบจะไม่อ่าน HX711 และถือว่าไม่มีผ้าเสมอ (ค่าเริ่มต้นตอนนี้ `true`)

- **Load cell**: tare = ตั้งศูนย์ตอน *เครื่องซักผ้าว่าง* (น้ำหนักที่ได้ = น้ำหนักผ้าอย่างเดียว)
  - **วางเครื่องซักผ้าบนโหลดเซลล์แล้ว (หรือย้ายเครื่อง) → พิมพ์ `setup` ใน Serial** ระบบพาทำ 3 ขั้น: ถังว่าง `ok` (tare รวมน้ำหนักเครื่อง) → ใส่ของรู้น้ำหนัก พิมพ์ kg เช่น `6` (คาลิเบรต + แก้ทิศสายกลับอัตโนมัติ · ไม่รู้น้ำหนักพิมพ์ `any`) → เอาของออก `ok` (วัด noise แล้วตั้งเกณฑ์มีผ้าให้) · `cancel` = ยกเลิก
  - บูตครั้งแรกระบบ tare ให้เอง แล้วจำไว้ใน flash · tare ใหม่: พิมพ์ `tare` ใน Serial หรือตั้ง `Washer_command = 3` ใน Firestore
  - คาลิเบรต: tare ตอนว่าง → วางของที่รู้น้ำหนักในถัง → พิมพ์ `cal 5` (5 = kg) ค่าจะถูกบันทึกใน flash
  - ค่าเริ่มต้น `LOADCELL_FACTOR_DEFAULT = 21191` ค่าดิบ/kg (ถ้าบอร์ดเคยคาลิเบรตด้วย `LoadCell_Kg` จะใช้ค่านั้นให้เอง)
  - กรองค่า: ตัดค่าเสียจากการสื่อสาร · ค่ากลาง 7 ค่า · เฉลี่ยให้นิ่ง (เปลี่ยน > 1 kg ตามทันที)
  - ชดเชยศูนย์ลอย: เครื่องว่าง + ไม่มีผ้า + นิ่ง 30 วิ → ตั้งศูนย์ใหม่อัตโนมัติ (แก้อาการค้าง −1.5 kg หลังยกของหนัก)
  - `scale` ใน Serial = ดูค่าดิบ / offset / factor / น้ำหนัก
- **มีผ้า/ไม่มีผ้า (ตรวจได้ถึงถุงเท้า 1 ข้าง)**: ค่าเริ่มต้น มีผ้าเมื่อ ≥ 30 g · ไม่มีผ้าเมื่อ ≤ 15 g
  - ค่าละเอียด = เฉลี่ย ~3 วินาที ตัดสินเฉพาะตอนค่านิ่ง · ผ้า ≥ 0.5 kg ตัดสินทันที · แอปเห็นภายใน ~4–6 วินาที
  - ตั้งค่าครั้งแรก (ทำตามลำดับ):
    1. ถังแห้งและว่าง → `tare`
    2. `noise` (วัด 10 วินาที) → พิมพ์ `th <ค่าที่แนะนำ>` เช่น `th 30`
    3. ซักรอบเปล่า (ไม่ใส่ผ้า) → จบรอบแล้วพิมพ์ `wet` **ภายใน 30 วินาที** = จำน้ำค้างในถังเปียก ระบบจะหักค่านี้ตอนตรวจผ้าหลังซัก
    4. ทดสอบ: วางถุงเท้า 1 ข้าง → ต้องเห็น `👕 Clothes DETECTED`
  - แอปอ่านเกณฑ์จริงจาก RTDB `load_cell/threshold_g` (ไม่ต้องแก้แอปเมื่อเปลี่ยน `th`)
  - ข้อจำกัด: load cell 4×50 kg รับน้ำหนักทั้งเครื่อง (~35 kg) ของ 30 g = 0.015% ของพิกัด — ทำได้เมื่อค่าศูนย์นิ่ง
    ศูนย์ที่ค่อยๆ ลอยระบบแก้เองทุก 30 วิ · น้ำค้างหลังซักแต่ละรอบไม่เท่ากันเป๊ะ → ถ้าต่างกันมากกว่าเกณฑ์ อาจแจ้งผิด
- **ACS712**: ค่าต่ำกว่า `CURRENT_ZERO_A` (0.3 A) = 0 · เครื่องถือว่าทำงานเมื่อ > `RUNNING_CURRENT_A` (0.5 A) · ถ้าค่าคลาดเคลื่อนเทียบกับ clamp meter แล้วปรับ `SENSITIVITY` / `DIVIDER_RATIO`
- **YF-S201**: `HZ_PER_LPM = 7.5` — ถ้าปริมาณน้ำคลาดเคลื่อน ให้เทียบกับถังตวงแล้วปรับค่านี้
- **ทดสอบผ่าน Serial Monitor (115200, Newline)**: `status` ดูค่าเซนเซอร์/สถานะ · `setup` ตั้งค่าหลังวางเครื่องบนโหลดเซลล์ · `scale` ค่า load cell · `tare` ตั้งศูนย์ · `cal <kg>` คาลิเบรต · `noise` วัด noise · `th <g>` เกณฑ์มีผ้า · `wet [g]` น้ำค้างหลังซัก · `start` / `stop` ทดสอบรีเลย์ (start = Power → ปรับรอบซัก ×3 → ปรับรอบปั่น ×3 → Start) · `mode` กดตั้งโหมดอย่างเดียว · `r1`–`r4` กดรีเลย์ทีละตัว (Power / Start / รอบซัก / รอบปั่น)

## 5. การทำงาน

| ทุก | งาน |
|---|---|
| 1 วินาที | อ่านเซนเซอร์ → เขียนทับ RTDB `washers/{id}` (current / water_flow / load_cell) |
| 3 วินาที | อ่าน WASHER: คำสั่ง (1=เริ่ม, 2=หยุด, 3=tare), สถานะ, คิว |
| 30 วินาที | heartbeat `Washer_last_seen` |
| 1 นาที | `SENSOR_HISTORY` ขณะซัก/มีผ้าค้าง (ตอนเครื่องว่างทุก 15 นาที เพื่อประหยัดโควตา) |
| จบรอบซัก | เขียน `total_water_L, avg/peak_current_A, weight_before/after_kg` ลง `USAGE_HISTORY/{Current_Usage_ID}` |

**คิว** (ดูรายละเอียดใน `Firebase_Structure`)
0. จองเครื่องล่วงหน้าตอนเครื่องว่าง → แอปสร้างคิวเป็น `active` พร้อม `Queue_expires_at` (+10 นาที) ESP32 แค่ตรวจหมดเวลาเหมือนคิวปกติ
1. ซักเสร็จ → มีผ้าค้าง → `Clothes_detected = true` + แจ้งเตือนเจ้าของผ้า / เจ้าของหอ (OWNER_SHIP) / คิวถัดไป
2. เอาผ้าออก → คิวแรกเป็น `active` + นับ 10 นาที + แจ้งเตือน "ถึงคิวแล้ว"
3. ไม่เริ่มซักใน 10 นาที → ลบคิว แจ้งเตือน แล้วคิวถัดไปขึ้นแทน
4. ผ้าค้างไม่ล็อคเครื่อง — คิวแรกเริ่มซักได้เสมอ
5. ผ้าค้างเกิน 15 นาที (`CLOTHES_WAIT_TIMEOUT_MS`) จะเริ่มนับ 10 นาทีให้คิวแรกอยู่ดี กันคิวค้างตลอดไป (ตั้ง 0 เพื่อปิด)
6. ถ้าแอปไม่ได้เปิดตอนครบเวลาซัก ESP32 จะจบรอบให้เอง (หลังเลยเวลา 10 วินาที)

## 6. โควตา Firestore (Free plan ต่อเครื่อง/วันโดยประมาณ)

- Reads: poll ทุก 3 วิ ≈ 28,800 (+ คิวเฉพาะตอนมีคิว) — free tier 50,000/วัน รวมทุกเครื่อง
  ถ้ามีหลายเครื่อง ให้เพิ่ม `POLL_INTERVAL_MS` เป็น 5000–10000
- Writes: heartbeat ≈ 2,880 + SENSOR_HISTORY ≤ 1,440 — free tier 20,000/วัน
- RTDB (ทุก 1 วินาที) ไม่นับโควตา Firestore

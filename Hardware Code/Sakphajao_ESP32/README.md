# ESP32 — Sakphajao Washer Controller

เฟิร์มแวร์: `Hardware Code/Sakphajao_ESP32/Sakphajao_ESP32.ino` (แทน `ESP32 Code` และ `esp32/Sakphajao_Washer` เดิม)
รวม: รีเลย์สั่งเครื่อง · ACS712 · YF-S201 · Load cell + HX711 · Realtime Database · SENSOR_HISTORY · USAGE_HISTORY · ระบบคิว · แจ้งเตือน (Firestore + FCM)

การอ่านค่ากระแสไฟและน้ำใช้วิธีเดียวกับ `Hardware Code/ExampleCode.ino`
- กระแส: สุ่ม `analogRead` 1 วินาที → RMS → `× VREF/4095 × 1.5 ÷ 0.066` ต่ำกว่า 0.3 A = 0 · กำลังไฟ `P = 220 × I`
- น้ำ: interrupt นับพัลส์ (debounce 2 ms, ต้องต่อเนื่อง 5 พัลส์) → `L/min = Hz ÷ 7.5`
- เพิ่ม: พลังงาน `energy_Wh` สะสมต่อนาที (SENSOR_HISTORY) และต่อรอบซัก (USAGE_HISTORY)

## 1. ต่อสาย

| อุปกรณ์ | ขา ESP32 | หมายเหตุ |
|---|---|---|
| รีเลย์ Power | GPIO33 | เหมือนเดิม |
| รีเลย์ Start | GPIO32 | เหมือนเดิม |
| ACS712-30A OUT | GPIO34 | ผ่านตัวแบ่งแรงดัน (DIVIDER_RATIO = 1.5) |
| YF-S201 สัญญาณ (เหลือง) | GPIO27 | สัญญาณ 5V → ต้องลดเหลือ ≤ 3.3V (เช่น 10k/20k) · แดง 5V · ดำ GND |
| HX711 DT | GPIO16 | Load cell 50kg ×4 ต่อเป็น full bridge เข้า HX711 ตัวเดียว (combinator board) |
| HX711 SCK | GPIO17 | |

> Load cell 50kg แบบ 3 สาย 4 ตัว ต่อเข้า HX711 ตัวเดียวเป็น Wheatstone bridge เต็มวง แล้วอ่านเป็นน้ำหนักรวม

## 2. ติดตั้ง Library (Arduino IDE → Library Manager)

- **Firebase Arduino Client Library for ESP8266 and ESP32** (Mobizt, `Firebase_ESP_Client`) v4.4.x
- **HX711 Arduino Library** (Bogdan Necula)
- Board: ESP32 (Espressif) — เลือก Partition Scheme แบบ *Huge APP* / *Minimal SPIFFS* ถ้าโค้ดใหญ่เกิน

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

- **ยังไม่ได้ติด Load cell?** ตั้ง `USE_LOADCELL = false` (ค่าเริ่มต้น) ที่หัวไฟล์ `.ino` — ระบบจะไม่อ่าน HX711 และถือว่าไม่มีผ้าเสมอ (คิวทำงานต่อทันทีหลังซักเสร็จ) ติดตั้งแล้วค่อยเปลี่ยนเป็น `true`

- **Load cell**: บูตครั้งแรกต้อง *ไม่มีผ้าในเครื่อง* (ระบบ tare แล้วจำค่าไว้ใน flash) — tare ใหม่ได้โดยตั้ง `Washer_command = 3` ใน Firestore
  ปรับ `LOADCELL_CALIBRATION` ด้วยของที่รู้น้ำหนัก: `ค่า = ค่าดิบที่อ่านได้ / น้ำหนักจริง(กรัม)`
- **มีผ้า/ไม่มีผ้า**: มีผ้าเมื่อ ≥ 0.30 kg, ไม่มีผ้าเมื่อ ≤ 0.20 kg (ต้องนิ่ง 5 วินาที) — ปรับที่ `CLOTHES_ON_KG` / `CLOTHES_OFF_KG`
  (ถ้าเปลี่ยน ให้แก้ `AppConstants.loadCellEmptyThresholdGrams` ในแอปให้ตรงกัน)
- **ACS712**: ค่าต่ำกว่า `CURRENT_ZERO_A` (0.3 A) = 0 · เครื่องถือว่าทำงานเมื่อ > `RUNNING_CURRENT_A` (0.5 A) · ถ้าค่าคลาดเคลื่อนเทียบกับ clamp meter แล้วปรับ `SENSITIVITY` / `DIVIDER_RATIO`
- **YF-S201**: `HZ_PER_LPM = 7.5` — ถ้าปริมาณน้ำคลาดเคลื่อน ให้เทียบกับถังตวงแล้วปรับค่านี้
- **ทดสอบผ่าน Serial Monitor (115200)**: `status` ดูค่าเซนเซอร์/สถานะ · `tare` ตั้งศูนย์ load cell · `start` / `stop` ทดสอบรีเลย์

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

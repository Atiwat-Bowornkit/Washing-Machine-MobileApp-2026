<p align="center">
  <img src="Docs/readme/banner.svg" alt="Sakphajao — ซักผ้าจ้าว ระบบเครื่องซักผ้าอัจฉริยะสำหรับหอพัก" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Dart_≥_3.11-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart">
  <img src="https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black" alt="Firebase">
  <img src="https://img.shields.io/badge/ESP32-E7352C?style=for-the-badge&logo=espressif&logoColor=white" alt="ESP32">
  <img src="https://img.shields.io/badge/Arduino-00878F?style=for-the-badge&logo=arduino&logoColor=white" alt="Arduino">
  <img src="https://img.shields.io/badge/Supabase-3FCF8E?style=for-the-badge&logo=supabase&logoColor=white" alt="Supabase">
  <img src="https://img.shields.io/badge/Android-34A853?style=for-the-badge&logo=android&logoColor=white" alt="Android">
</p>

<p align="center">
  <a href="#-การทำงาน">การทำงาน</a> ·
  <a href="#-ภาพรวมระบบ">ภาพรวมระบบ</a> ·
  <a href="#-ฮาร์ดแวร์">ฮาร์ดแวร์</a> ·
  <a href="#-เริ่มต้นใช้งาน">เริ่มต้นใช้งาน</a> ·
  <a href="#-เอกสาร">เอกสาร</a>
</p>

ผู้ใช้หอพักดูสถานะเครื่อง จองคิว จ่ายเงิน และสั่งซักผ้าผ่านแอปมือถือ · ESP32 ที่ติดกับเครื่องซักผ้าอ่านเซนเซอร์ (กระแสไฟ น้ำ น้ำหนัก) และกดปุ่มเครื่องผ่านรีเลย์ · ข้อมูลทั้งหมดอยู่บน Firebase

> [!NOTE]
> โครงงานส่งอาจารย์ · สาธิตกับเครื่องซักผ้าฝาบน 1 เครื่อง · แอปรองรับ **Android** · การเติมเงินเป็นแบบจำลอง

## ✨ การทำงาน

<p align="center">
  <img src="Docs/readme/how-it-works.svg" alt="จองคิว → สแกน QR ที่เครื่อง → จ่ายเงิน เครื่องเริ่มซัก → รับแจ้งเตือน" width="100%">
</p>

## 🧭 ภาพรวมระบบ

```mermaid
flowchart TB
    App["📱 แอปมือถือ (Flutter)<br/>ผู้ใช้หอพัก"]
    Web["🖥️ WebApp<br/>เจ้าของหอ / แอดมิน · ทีมอื่นพัฒนา"]
    SB[("🖼️ Supabase Storage<br/>รูปโปรไฟล์")]

    subgraph FB["🔥 Firebase · washing-machine-web (Spark)"]
        direction LR
        Auth["Authentication"]
        FS[("Cloud Firestore<br/>ข้อมูลหลัก")]
        RTDB[("Realtime DB<br/>เซนเซอร์สด")]
        FCM["Cloud Messaging<br/>แจ้งเตือน"]
        Auth ~~~ FS ~~~ RTDB ~~~ FCM
    end

    ESP["🔌 ESP32 (LOLIN32 Lite)<br/>คิว · ปิดรอบ · ส่ง push"]
    WM["🧺 เครื่องซักผ้า<br/>+ แท่นชั่ง load cell"]

    App <-- "ล็อกอิน · คิว · จ่ายเงิน · push" --> FB
    App -- "อัปโหลดรูป" --> SB
    Web <-- "อ่าน + จัดการ" --> FB
    ESP <-- "สถานะ · เซนเซอร์ · FCM" --> FB
    ESP -- "รีเลย์ Power · Start · ซัก · ปั่น" --> WM
    WM -. "กระแส · น้ำ · น้ำหนัก" .-> ESP
```

> แผน Spark ไม่มี Cloud Functions — งานฝั่งเซิร์ฟเวอร์ (หมดเวลาคิว ปิดรอบ ส่ง push) จึงทำที่ ESP32 และแอป

## 📱 ความสามารถหลัก

<table>
<tr>
<td width="50%" valign="top">

### แอปมือถือ

- 🔐 ล็อกอินด้วย Email / Google
- 🗺️ รายการหอพัก แผนที่ และสถานะเครื่องแบบเรียลไทม์
- 📷 สแกน QR หรือพิมพ์รหัสเครื่อง เพื่อจ่ายเงินและเริ่มซัก
- 🕒 จองคิวระดับหอพัก
- 📊 ค่าเซนเซอร์สด (กระแส น้ำ น้ำหนัก)
- 🧾 ประวัติการซักและการเติมเงิน
- 🔔 แจ้งเตือนในแอปและ push (เช่น ถึงคิว / ผ้าค้างในเครื่อง)
- 🛠️ แจ้งปัญหาเครื่อง

</td>
<td width="50%" valign="top">

### ESP32

- 🔘 กดปุ่ม Power / Start / ปรับรอบซัก / ปรับรอบปั่น ของเครื่องซักผ้าผ่านรีเลย์
- ⚡ วัดกระแสไฟ — ACS712-30A
- 💧 วัดการไหลของน้ำ — YF-S201
- ⚖️ ชั่งน้ำหนักผ้า — load cell 50 kg × 4 + HX711
- 📡 ส่งค่าสดขึ้น Realtime Database
- 🗂️ บันทึก `SENSOR_HISTORY` / `USAGE_HISTORY`
- ⏱️ จัดการคิว ปิดรอบ และส่ง FCM เอง

</td>
</tr>
</table>

## 🔌 ฮาร์ดแวร์

<p align="center">
  <img src="Docs/readme/circuit.png" alt="แผนภาพวงจร Sakphayao v3" width="85%">
  <br><sub>แผนภาพวงจร (ไฟล์ต้นฉบับสำหรับแก้ใน draw.io: <a href="Sakphayao_v3_Diagram.drawio"><code>Sakphayao_v3_Diagram.drawio</code></a>)</sub>
</p>

<details>
<summary><b>การต่อขา ESP32</b></summary>

| อุปกรณ์ | ขา ESP32 | หมายเหตุ |
|---|---|---|
| รีเลย์ Power | GPIO 33 | VCC รีเลย์ใช้ 5V |
| รีเลย์ Start | GPIO 32 | |
| รีเลย์ปรับรอบซัก (Wash) | GPIO 25 | |
| รีเลย์ปรับรอบปั่น (Spin) | GPIO 26 | |
| ACS712 OUT | GPIO 34 | ผ่านวงจรแบ่งแรงดัน 20k/10k |
| YF-S201 สัญญาณ | GPIO 27 | ผ่านวงจรแบ่งแรงดัน 20k/10k |
| HX711 DT | GPIO 19 | VCC 3V |
| HX711 SCK | GPIO 18 | ห้ามใช้ GPIO 22 (ขา LED บนบอร์ด) |

รายละเอียดเพิ่มเติมใน [`Docs/System/SYSTEM_OVERVIEW.md`](Docs/System/SYSTEM_OVERVIEW.md#3-ฮาร์ดแวร์)

</details>

<details>
<summary><b>การยึด load cell บนแท่นชั่ง</b></summary>
<br>
<p align="center">
  <img src="Hardware Code/Docs/LoadCell_Platform/LoadCell_Mounting.png" alt="การยึด load cell" width="80%">
</p>

แบบเต็ม: [`LoadCell_Platform_Design.pdf`](Hardware%20Code/Docs/LoadCell_Platform/LoadCell_Platform_Design.pdf)

</details>

## 🧰 เทคโนโลยี

| ส่วน | ใช้ |
|---|---|
| แอป | Flutter (Dart SDK ≥ 3.11) · Provider · Google Maps · mobile_scanner |
| Backend | Firebase `washing-machine-web` — Auth, Cloud Firestore, Realtime Database, Cloud Messaging |
| เก็บรูปโปรไฟล์ | Supabase Storage |
| ฮาร์ดแวร์ | ESP32 LOLIN32 Lite · Arduino IDE · `Firebase_ESP_Client` · HX711 library |
| สคริปต์ข้อมูล | Node.js 18+ (firebase-admin) |

<details>
<summary><b>📂 โครงสร้างโปรเจกต์</b></summary>

```
├─ lib/                         โค้ดแอป Flutter
├─ test/                        widget tests
├─ assets/                      ฟอนต์ IBM Plex Sans Thai · โลโก้
├─ android/ ios/ web/ ...       โปรเจกต์ของแต่ละแพลตฟอร์ม
├─ Hardware Code/
│  ├─ Sakphajao_ESP32/          ⭐ เฟิร์มแวร์หลักของ ESP32
│  ├─ Tests/                    โค้ดทดสอบบอร์ด เซนเซอร์ และ load cell
│  └─ Docs/LoadCell_Platform/   แบบแท่นชั่ง
├─ tools/firestore_migration/   สคริปต์ตรวจ/ย้ายข้อมูล Firestore
├─ supabase/                    config + edge function
├─ Docs/                        เอกสารระบบ (เริ่มที่ Docs/README.md)
│  └─ readme/                   รูปที่ใช้ใน README นี้
├─ Firebase_Structure           ⭐ โครงสร้างข้อมูล Firestore / RTDB
├─ Sakphayao_v3_Diagram.drawio  ⭐ แผนภาพวงจร (เปิดแก้ใน draw.io)
├─ Circuit_v3.drawio.png        แผนภาพวงจรฉบับก่อน
├─ firestore.rules, database.rules.json, firebase.json
└─ pubspec.yaml
```

</details>

## 🚀 เริ่มต้นใช้งาน

**ต้องมี:** Flutter SDK (Dart ≥ 3.11) · Android Studio / Android SDK · มือถือ Android หรือ emulator

**1. Clone และติดตั้ง dependency**

```bash
git clone https://github.com/Atiwat-Bowornkit/Washing-Machine-MobileApp-2026.git
cd Washing-Machine-MobileApp-2026
flutter pub get
```

**2. สร้างไฟล์ `.env` ที่รากโปรเจกต์**

```env
SUPABASE_URL=
SUPABASE_ANON_KEY=
STRIPE_PUBLISHABLE_KEY=
```

> [!IMPORTANT]
> `.env` ไม่อยู่ใน git แต่ `pubspec.yaml` ต้องใช้ — ถ้าไม่มีไฟล์นี้จะ build ไม่ผ่าน · ขอค่าจากเจ้าของโปรเจกต์ (`STRIPE_PUBLISHABLE_KEY` เว้นว่างได้)

**3. รันแอป**

```bash
flutter run      # รันบนมือถือ / emulator
flutter test     # รันเทสต์
```

Firebase ตั้งค่าไว้แล้วผ่าน `android/app/google-services.json` และ `lib/firebase_options.dart` (เฉพาะ Android — แพลตฟอร์มอื่นยังชี้โปรเจกต์เก่า)

### ESP32

ดูวิธีต่อสาย ติดตั้ง library และตั้งค่า Firebase ได้ที่ [`Hardware Code/Sakphajao_ESP32/README.md`](Hardware%20Code/Sakphajao_ESP32/README.md) — สรุปสั้น ๆ:

1. คัดลอก `secrets.h.example` → `secrets.h` แล้วใส่ WiFi, URL ของ Realtime Database, service account และ `WASHER_DOC_ID`
2. Arduino IDE → Board **ESP32 Dev Module** · **Partition Scheme: Huge APP** (โค้ดใหญ่เกินค่าเริ่มต้น)
3. อัปโหลด `Sakphajao_ESP32.ino`

## 🔥 Firebase

- **โครงสร้างข้อมูล:** [`Firebase_Structure`](Firebase_Structure) — อัปเดตไฟล์นี้ทุกครั้งที่เปลี่ยนฟิลด์
- **Deploy rules:** `firebase deploy --only firestore:rules,database`
- **ย้าย/ตรวจข้อมูล:** [`tools/firestore_migration/README.md`](tools/firestore_migration/README.md) — รัน dry-run ก่อนเสมอ แล้วค่อย `--apply`

| `Washer_status` | ความหมาย |
|:---:|---|
| `0` | 🟢 ว่าง |
| `1` | 🔵 กำลังซัก |
| `2` | ⚪ ปิดปรับปรุง |
| `3` | 🔴 ขาดการเชื่อมต่อ |

> [!WARNING]
> ทีม WebApp ใช้ Firebase โปรเจกต์เดียวกัน — ก่อนเปลี่ยนหรือลบฟิลด์ใด ๆ ต้องแจ้งทีม WebApp และบันทึกใน [`Docs/CHANGELOG.md`](Docs/CHANGELOG.md)

## 📚 เอกสาร

| เอกสาร | เนื้อหา |
|---|---|
| [`Docs/System/SYSTEM_OVERVIEW.md`](Docs/System/SYSTEM_OVERVIEW.md) | ⭐ ภาพรวมระบบ ฮาร์ดแวร์ ขาต่อ สถานะงาน และงานค้าง |
| [`Docs/Queue/Queue_Function.md`](Docs/Queue/Queue_Function.md) | ระบบคิวและแผนงานแต่ละ Phase |
| [`Docs/Queue/Queue_Concurrency_Plan.md`](Docs/Queue/Queue_Concurrency_Plan.md) | แผนกันการจองคิวพร้อมกัน |
| [`Docs/CHANGELOG.md`](Docs/CHANGELOG.md) | บันทึกการเปลี่ยนแปลง |
| [`Docs/WebApp/Sakphajao_WebApp_Handoff.pdf`](Docs/WebApp/Sakphajao_WebApp_Handoff.pdf) | เอกสารส่งต่อให้ทีม WebApp |

## 🔒 ไฟล์ลับ (ห้าม commit)

ไฟล์เหล่านี้อยู่ใน `.gitignore` แล้ว — ห้าม commit หรือแชร์

- `.env`
- `Hardware Code/Sakphajao_ESP32/secrets.h` (WiFi + private key)
- `tools/firestore_migration/serviceAccountKey.json`

`secrets.h.example` ต้องเป็นแม่แบบเปล่าเสมอ

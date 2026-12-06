# อัปเดตข้อมูล Firestore ให้ตรงกับ Firebase_Structure

ต้องรันบนเครื่องของคุณเอง (ต้องมี Node.js 18+ และอินเทอร์เน็ต)

## ขั้นตอน

1. Firebase Console → ⚙️ Project settings → **Service accounts** → **Generate new private key**
   บันทึกไฟล์เป็น `tools/firestore_migration/serviceAccountKey.json` (ถูก gitignore ไว้ ห้าม commit)
   ตรวจว่าเป็นโปรเจกต์ `washing-machine-web` (โปรเจกต์เดียวกับแอป)
2. เปิด terminal ในโฟลเดอร์นี้
   ```
   cd tools/firestore_migration
   npm install
   ```
3. **ดูก่อน (dry-run)** — ไม่เขียนอะไรลงฐานข้อมูล แสดงรายการที่จะเปลี่ยนทั้งหมด
   ```
   node migrate.js
   ```
4. ถ้ารายการถูกต้อง **เขียนจริง**
   ```
   node migrate.js --apply
   ```
   ก่อนเขียนจะสำรองข้อมูลเดิมของทุกเอกสารที่ถูกแก้/ลบไว้ที่ `backup-<เวลา>.json`

รันซ้ำได้ปลอดภัย — เอกสารที่อัปเดตแล้วจะไม่ถูกแก้อีก

## สิ่งที่แก้

| คอลเลกชัน | ข้อมูลเก่า | ข้อมูลใหม่ |
|---|---|---|
| DORMITORY | `Dormitory_lat`, `Dormitory_lng` (หรือ GeoPoint) | `Dormitory_location: {lat, lng}` |
| DORMITORY | `Dromitory_name` (สะกดผิด) | `Dormitory_name` |
| WASHER | `Washer_maxload` | `Washer_Type_ID` → WASHER_TYPE.`Capacity_kg` (สร้าง type ใหม่ถ้ายังไม่มีความจุนั้น) |
| WASHER | `Washer_brand` | `Washer_Brand_ID` → WASHER_BRAND.`Brand_name` (สร้าง brand ใหม่ถ้ายังไม่มี) |
| WASHER | `Load_cell_weight`, `Load_cell_updated_at`, `Load_cell_empty_threshold` | ลบ (ย้ายไป Realtime Database แล้ว) |
| WASHER | — | เติม `Queue_count` (นับจากคิวจริง), `Clothes_detected: false` |
| WASHER/QUEUE | `User_ID`, `Created_at`, `User_name`, `Washer_name`, ... | `Queue_User_ID`, `Queue_created_at`, `Queue_position`, `Queue_ID` |
| WASHER/QUEUE | คิวสถานะ cancelled / completed | ลบ (เก็บเฉพาะ waiting / active) |
| USAGE_HISTORY | `UsageHistory_timestamp` | `created_at` |
| USAGE_HISTORY | `Washer_name` | `Washer_ID` (จับคู่จากชื่อเครื่อง ถ้าชื่อไม่ซ้ำ) |
| TOPUP_HISTORY | `Topup_timestamp` | `created_at` |
| REPORT | `Report_timestamp` | `created_at` |
| USER/OWNER → NOTIFICATION | `timestamp` | `created_at` |
| ทุกคอลเลกชัน | ไม่มีฟิลด์รหัส | เติม `Xxx_ID` = document id |

ฟิลด์อื่นที่ไม่อยู่ใน Firebase_Structure จะถูก **รายงาน** ท้ายผลลัพธ์เท่านั้น ไม่ลบ — ตรวจดูเองว่ายังใช้อยู่หรือไม่

## ตั้งยี่ห้อ/ความจุเครื่องให้ตรงเครื่องจริง (`washer_model.js`)

```bash
node washer_model.js            # dry-run: เครื่องที่ 1 (9RQXPbPJWmp9GGpsFQUw) → Hitachi · ฝาบน 10 กก.
node washer_model.js --apply    # เขียนจริง
node washer_model.js --washer <ID> --brand <ยี่ห้อ> --type "<ชื่อประเภท>" --capacity <kg> [--apply]
```

สร้าง WASHER_BRAND / WASHER_TYPE ใหม่ถ้ายังไม่มีชื่อนั้น (ไม่แก้ของเดิมที่เครื่องอื่นใช้อยู่) แล้วแก้เฉพาะ `Washer_Brand_ID` / `Washer_Type_ID` ของเครื่องที่ระบุ

## ย้อนกลับ

ไฟล์ `backup-*.json` เก็บข้อมูลเดิมของทุกเอกสารที่ถูกแก้ (key = path ของเอกสาร) ใช้กู้คืนรายเอกสารได้
WASHER_TYPE / WASHER_BRAND ที่สร้างใหม่จะแสดงในผล dry-run ด้วยเครื่องหมาย ➕

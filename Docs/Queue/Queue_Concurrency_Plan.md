# แผนป้องกันการจองคิวพร้อมกัน (Queue Concurrency Plan)

เอกสารนี้ระบุสิ่งที่ต้องทำเพื่อกันปัญหาเมื่อมีผู้ใช้จองคิวพร้อมกันหลายคน พร้อมแผนการทำงานและรายการทดสอบ
ใช้คู่กับ `Queue_Function.md` (ระบบคิว) และ `Firebase_Structure` (โครงสร้างข้อมูล)

**สัญลักษณ์:** ✅ มีแล้ว · 🟡 มีบางส่วน/ควรปรับ · ⬜ ยังไม่ได้ทำ · 💡 ทางเลือก ทำเมื่อจำเป็น

---

## 1. ปัญหาที่ต้องป้องกัน

| # | ปัญหา | ตัวอย่าง | ป้องกันด้วยชั้น |
|---|---|---|---|
| P1 | คิวเกิน 5 | มี 4 คิว แล้ว 3 คนกดพร้อมกัน ได้คิวรวม 7 | L1, L4 |
| P2 | คนเดียวได้หลายคิวในเครื่องเดียว | กดรัว / เปิดแอป 2 เครื่อง | L2, L4 |
| P3 | จองข้ามเครื่อง | จองเครื่อง 1 แล้วไปจองเครื่อง 2 อีก | L3, L4 |
| P4 | ลำดับคิวไม่ยุติธรรม | นาฬิกามือถือไม่ตรงกัน | ✅ serverTimestamp |
| P5 | ตัวนับ `Queue_count` เพี้ยน | ตัวนับ 3 แต่คิวจริง 4 | L1, L5 |
| P6 | จองไม่สำเร็จเพราะชนกัน | คนกดพร้อมกันมาก | ข้อความแจ้งผล (M1) |
| P7 | แอปถูกดัดแปลง / เรียกฐานข้อมูลตรง | สร้างคิวที่ 6 หรือคิวในชื่อคนอื่น | L4 |
| P8 | ปั่นคิว | จอง-ยกเลิกซ้ำๆ | 💡 M2 |
| P9 | ESP32 กับแอปแก้คิวพร้อมกัน | ยกเลิกวินาทีเดียวกับที่คิวหมดเวลา | L5 |

---

## 2. ชั้นการป้องกันที่เลือกใช้

| ชั้น | วิธี | สถานะ | ทำใน Phase |
|---|---|---|---|
| L1 | Transaction + ตัวนับ `Queue_count` | ✅ | — (ตรวจซ้ำใน Phase 1) |
| L2 | ใช้ User ID เป็นรหัสเอกสารคิว | ⬜ **ช่องโหว่ปัจจุบัน** | Phase 1 |
| L3 | ล็อก 1 คน 1 คิว (`USER.Active_queue`) | ⬜ | Phase 3 |
| L4 | Firestore Security Rules | ⬜ **rules ตอนนี้เป็น `if true`** | Phase 5 (ก่อนใช้จริง) |
| L5 | ESP32 ซ่อมตัวนับ + ลบคิวแบบมีเงื่อนไข | 🟡 | Phase 2 |
| M1 | ข้อความแจ้งผลเมื่อจองชนกัน | 🟡 | Phase 1 |
| M2 | จำกัดการจองซ้ำหลังยกเลิก | 💡 | เมื่อพบปัญหาจริง |

**ไม่ใช้:** Cloud Functions (ต้อง Blaze plan), ให้ ESP32 จัดคิวคนเดียว, sharded counter, slot ล่วงหน้า, ย้ายไป RTDB, ล็อกในแอปอย่างเดียว

---

## 3. สิ่งที่ต้องทำในแต่ละชั้น

### L1 — Transaction + ตัวนับ ✅

มีอยู่แล้วใน `QueueService.join()` / `leave()`

- [ ] ตรวจว่า **ทุกจุด** ที่สร้าง/ลบคิวในแอปแก้ `Queue_count` ใน transaction เดียวกัน
  - `queue_service.dart` → `join`, `leave`
  - `wash_screen.dart` → ตอนเริ่มซัก (ลบคิวตัวเอง + ลด `Queue_count`)
- [ ] ห้ามใช้ `FieldValue.increment()` นอก transaction กับ `Queue_count`

### L2 — User ID เป็นรหัสเอกสารคิว ⬜

**ปัญหาตอนนี้:** เช็ก "จองแล้วหรือยัง" ด้วย query **นอก** transaction แล้วสร้างคิวด้วยรหัสสุ่ม

**สิ่งที่ต้องทำ:**

- [ ] เปลี่ยนที่อยู่คิวเป็น `WASHER/{washerId}/QUEUE/{uid}`
- [ ] ใน `join()` อ่านเอกสาร `QUEUE/{uid}` **ภายใน** transaction ถ้ามีอยู่แล้ว ให้ return ผลว่า "จองอยู่แล้ว" ไม่สร้างซ้ำ
- [ ] ลบ query เช็กซ้ำที่อยู่นอก transaction ออก
- [ ] `leave()` และการลบคิวตอนเริ่มซัก ใช้ `QUEUE/{uid}` ตรงๆ แทนการค้นหา
- [ ] ปรับ ESP32 ให้ไม่ขึ้นกับรูปแบบรหัสเอกสาร (อ่าน `User_ID` จากฟิลด์ หรือใช้รหัสเอกสารเป็น uid)
- [ ] เพิ่มขั้นตอนใน `tools/firestore_migration/migrate.js`: ย้ายคิวเดิมที่ใช้รหัสสุ่มไปเป็นรหัส = uid (ถ้าเจอซ้ำ เก็บอันที่ `Queue_created_at` เก่าสุด แล้วแก้ `Queue_count`)
- [ ] อัปเดต `Firebase_Structure`: ระบุว่า QUEUE document ID = User ID

**โครงโค้ด (แนวทาง):**

```dart
await db.runTransaction((tx) async {
  final washerRef = db.collection(colWasher).doc(washerId);
  final myRef = washerRef.collection(colQueue).doc(uid);

  final washer = await tx.get(washerRef);
  final mine = await tx.get(myRef);
  if (mine.exists) throw const AlreadyQueuedException();

  final count = (washer.data()?['Queue_count'] ?? 0) as int;
  if (count >= maxQueuePerWasher) throw const QueueFullException();

  tx.set(myRef, {
    'User_ID': uid,
    'Queue_status': startNow ? queueActive : queueWaiting,
    'Queue_created_at': FieldValue.serverTimestamp(),
  });
  tx.update(washerRef, {'Queue_count': count + 1});
});
```

### L3 — ล็อก 1 คน 1 คิว ⬜ (ทำพร้อมการจองคิวระดับหอ)

**ฟิลด์ใหม่ใน `USER`:**

```
"Active_queue": {            // null เมื่อไม่มีคิว
  "Washer_ID": "string",
  "Dorm_ID": "string",
  "Created_at": "timestamp"
}
```

**สิ่งที่ต้องทำ:**

- [ ] `join()` อ่าน `USER/{uid}` ใน transaction เดียวกัน
  - ถ้า `Active_queue` ชี้ไปเครื่องอื่น และคิวนั้นยังอยู่จริง → ปฏิเสธ "คุณมีคิวที่เครื่อง X อยู่แล้ว"
  - ถ้าชี้ไปคิวที่ไม่มีแล้ว (ข้อมูลค้าง) → ถือว่าว่าง เขียนทับได้
- [ ] เขียน `Active_queue` พร้อมกับการสร้างคิว
- [ ] ล้าง `Active_queue` เมื่อ: ยกเลิกคิว / เริ่มซัก / คิวหมดเวลา (ESP32 ลบ)
- [ ] ESP32: ตอนลบคิวที่หมดเวลา ล้าง `USER/{uid}.Active_queue` ด้วย (ล้างเฉพาะถ้ายังชี้มาที่เครื่องนี้)
- [ ] หน้าแรก: การ์ด "คิวของฉัน" อ่านจาก `Active_queue`
- [ ] อัปเดต `Firebase_Structure` และ `migrate.js` (ใส่ `Active_queue: null` ให้ผู้ใช้เดิม)

### L4 — Firestore Security Rules ⬜ (ก่อนเปิดใช้จริง)

**ตอนนี้:** `allow read, write: if true` ทุกคนเขียนอะไรก็ได้

**สิ่งที่ต้องทำ:**

- [ ] รวบรวมทุกการเขียนที่แอปทำ (collection / ฟิลด์ / เงื่อนไข) เป็นตาราง
- [ ] เขียน rules สำหรับ `QUEUE`:
  - สร้างได้เฉพาะรหัสเอกสาร = `request.auth.uid`
  - `Queue_status` ตอนสร้างต้องเป็น 0 (หรือ 1 ได้เฉพาะเมื่อเครื่องว่างและไม่มีคิว)
  - `Queue_created_at == request.time` (บังคับใช้เวลาเซิร์ฟเวอร์)
  - ต้องมาพร้อม `Queue_count` +1 และไม่เกิน 5 (ตรวจด้วย `getAfter()`)
  - ลบได้เฉพาะคิวของตัวเอง และต้องมาพร้อม `Queue_count` −1
  - ห้ามแก้ไข (update) คิวจากแอป
- [ ] เขียน rules สำหรับ `WASHER`: ผู้ใช้แก้ได้เฉพาะฟิลด์ที่จำเป็น (`Queue_count`, ฟิลด์ตอนเริ่มซัก/หยุดซัก) ห้ามแก้ข้อมูลเครื่อง
- [ ] เขียน rules สำหรับ `USER`: แก้ได้เฉพาะเอกสารตัวเอง
- [ ] เขียน rules ส่วนที่เหลือ (DORMITORY, OWNER, USAGE_HISTORY, TOPUP ฯลฯ) ตามสิทธิ์จริง
- [ ] ทดสอบด้วย Rules Playground ใน Firebase Console หรือ Emulator ก่อน publish
- [ ] Publish แล้วทดสอบแอปทุก flow อีกรอบ

**ร่าง rules ส่วน QUEUE (ต้องตรวจชื่อฟิลด์กับของจริงก่อนใช้):**

```
match /WASHER/{washerId}/QUEUE/{uid} {
  function washerPath() {
    return /databases/$(database)/documents/WASHER/$(washerId);
  }
  allow read: if request.auth != null;

  allow create: if request.auth != null
    && request.auth.uid == uid
    && request.resource.data.User_ID == uid
    && request.resource.data.Queue_status in [0, 1]
    && request.resource.data.Queue_created_at == request.time
    && getAfter(washerPath()).data.Queue_count
         == get(washerPath()).data.Queue_count + 1
    && getAfter(washerPath()).data.Queue_count <= 5;

  allow delete: if request.auth != null
    && request.auth.uid == uid
    && getAfter(washerPath()).data.Queue_count
         == get(washerPath()).data.Queue_count - 1;

  allow update: if false;
}
```

> ESP32 ใช้ service account จึงไม่ติด rules ทำงานได้ตามเดิม

### L5 — ESP32 ซ่อมข้อมูล + ลบแบบมีเงื่อนไข 🟡

มีแล้ว: นับคิวจริงแล้วแก้ `Queue_count` และเรียงลำดับใหม่

**สิ่งที่ต้องทำ:**

- [ ] ตอนลบคิวที่หมดเวลา ใช้ Firestore precondition `currentDocument.updateTime` = เวลาที่อ่านมา ถ้าเอกสารถูกแก้ระหว่างนั้น (เช่น ผู้ใช้เพิ่งกดเริ่มซัก) ให้ข้ามรอบนี้
- [ ] ถ้าการลบล้มเพราะ precondition ไม่ต้อง retry ทันที รอรอบอ่านคิวถัดไป
- [ ] ล้าง `USER.Active_queue` เมื่อลบคิวหมดเวลา (หลังทำ L3)
- [ ] รองรับรหัสเอกสาร = uid (หลังทำ L2)
- [ ] Log ใน Serial เมื่อพบ `Queue_count` ไม่ตรงกับคิวจริง เพื่อใช้ตรวจว่ามีช่องโหว่หลุดหรือไม่

### M1 — ข้อความแจ้งผลที่ชัดขึ้น 🟡

- [ ] แยก exception: `QueueFullException`, `AlreadyQueuedException`, `QueuedElsewhereException`, `MachineRestingException`, และกรณี transaction ล้มหลัง retry ครบ
- [ ] ข้อความ:
  - คิวเต็ม → "คิวเครื่องนี้เต็มแล้ว (5/5)"
  - จองแล้ว → "คุณอยู่ในคิวเครื่องนี้แล้ว" แล้วพาไปหน้าคิว
  - คิวอื่นค้าง → "คุณมีคิวที่เครื่อง X อยู่แล้ว" + ปุ่มไปดูคิว
  - ชนกัน → "มีคนจองพร้อมกันหลายคน กรุณาลองอีกครั้ง"
  - ไม่มีเน็ต → "เชื่อมต่อไม่ได้ ตรวจสอบอินเทอร์เน็ต"
- [ ] หลังจองไม่สำเร็จ แสดงจำนวนคิวล่าสุดบนหน้าจอ (stream อัปเดตเอง)

### M2 — จำกัดการจองซ้ำหลังยกเลิก 💡

ทำเมื่อพบการปั่นคิวจริงเท่านั้น

- [ ] ฟิลด์ `USER.Last_queue_cancel_at` (timestamp) เขียนตอนยกเลิก
- [ ] แอป: ปิดปุ่มจองพร้อมนับถอยหลัง 2 นาที
- [ ] Rules: `request.time > resource.data.Last_queue_cancel_at + duration.value(2, 'm')`

---

## 4. แผนการทำงาน

เรียงตาม Phase ใน `Queue_Function.md` ข้อ 11

### Phase 1 — ปิดช่องโหว่จองซ้ำ (ทำพร้อมงานกฎ 5 ชม.)

| งาน | ไฟล์ |
|---|---|
| L2: รหัสคิว = uid, เช็กซ้ำใน transaction | `lib/queue_service.dart`, `lib/wash_screen.dart` |
| L1: ตรวจทุกจุดที่แก้ `Queue_count` | `lib/queue_service.dart`, `lib/wash_screen.dart`, `lib/washer_service.dart` |
| M1: แยก exception + ข้อความ | `lib/queue_service.dart`, `lib/queue_screen.dart`, `lib/dormitory_detail_screen.dart` |
| migration คิวเดิม → รหัส uid | `tools/firestore_migration/migrate.js` |
| เอกสาร | `Firebase_Structure`, `Queue_Function.md` |

**ทดสอบ:**
- [ ] กดจองรัว 10 ครั้งในเครื่องเดียว → ได้ 1 คิว
- [ ] จองพร้อมกันจาก 2 เครื่องด้วยบัญชีเดียว → ได้ 1 คิว
- [ ] มี 4 คิว แล้ว 3 บัญชีจองพร้อมกัน → สำเร็จ 1 อีก 2 ได้ข้อความ "คิวเต็ม"
- [ ] ปิดเน็ตแล้วกดจอง → ข้อความไม่มีเน็ต ไม่เกิดคิวค้าง
- [ ] `Queue_count` ตรงกับจำนวนคิวจริงหลังทุกการทดสอบ

### Phase 2 — ESP32 ฝั่งคิว

| งาน | ไฟล์ |
|---|---|
| L5: ลบคิวหมดเวลาแบบมี precondition | `Hardware Code/Sakphajao_ESP32/Sakphajao_ESP32.ino` |
| รองรับรหัสคิว = uid | `Sakphajao_ESP32.ino` |
| Log เมื่อตัวนับไม่ตรง | `Sakphajao_ESP32.ino` |

**ทดสอบ:**
- [ ] ผู้ใช้กดเริ่มซักในวินาทีที่คิวหมดเวลา → ซักได้ คิวไม่ถูกลบซ้ำ ตัวนับไม่ติดลบ
- [ ] ผู้ใช้กดยกเลิกพร้อมกับ ESP32 ลบคิว → ตัวนับลดแค่ 1
- [ ] แก้ `Queue_count` ใน Console ให้ผิด → ESP32 แก้กลับภายในไม่กี่วินาที

### Phase 3 — จองคิวระดับหอ + ล็อก 1 คน 1 คิว

| งาน | ไฟล์ |
|---|---|
| L3: `USER.Active_queue` ใน transaction | `lib/queue_service.dart` |
| ล้าง `Active_queue` ตอนยกเลิก / เริ่มซัก | `lib/queue_service.dart`, `lib/wash_screen.dart` |
| ESP32 ล้าง `Active_queue` เมื่อคิวหมดเวลา | `Sakphajao_ESP32.ino` |
| การ์ด "คิวของฉัน" | หน้าแรก / `lib/app_provider.dart` |
| เอกสาร + migration | `Firebase_Structure`, `migrate.js` |

**ทดสอบ:**
- [ ] จองเครื่อง 1 แล้วจองเครื่อง 2 → ถูกปฏิเสธ พร้อมบอกว่ามีคิวที่เครื่อง 1
- [ ] จองเครื่อง 1 และ 2 พร้อมกันจาก 2 อุปกรณ์ → ได้แค่ 1 คิว
- [ ] คิวหมดเวลา → `Active_queue` ถูกล้าง จองใหม่ได้
- [ ] `Active_queue` ค้างชี้ไปคิวที่ไม่มีแล้ว → จองใหม่ได้

### Phase 4 — ทดสอบโหลด

- [ ] สคริปต์ Node (Admin SDK หรือหลายบัญชีทดสอบ) ยิงจองพร้อมกัน 20 คำขอในเครื่องเดียว
  - คาดหวัง: สำเร็จไม่เกิน 5, ไม่มีคิวซ้ำ, `Queue_count` = จำนวนคิวจริง
- [ ] ยิง 20 คำขอกระจาย 4 เครื่องในหอเดียว → แต่ละคนได้คิวไม่เกิน 1
- [ ] จดผลไว้ในเอกสารนี้

> ระวัง: Admin SDK ข้าม rules ใช้ทดสอบ L1–L3 ได้ แต่ทดสอบ L4 ต้องใช้บัญชีผู้ใช้จริงหรือ Emulator

### Phase 5 — Security Rules (ขั้นสุดท้ายก่อนใช้จริง)

- [ ] ทำตาราง "ใครเขียนอะไร" ครบทุก collection
- [ ] เขียน rules ตามข้อ L4
- [ ] ทดสอบใน Rules Playground / Emulator:
  - [ ] สร้างคิวในชื่อคนอื่น → ถูกปฏิเสธ
  - [ ] สร้างคิวที่ 6 → ถูกปฏิเสธ
  - [ ] สร้างคิวโดยไม่บวก `Queue_count` → ถูกปฏิเสธ
  - [ ] ตั้ง `Queue_status = 1` ให้ตัวเองขณะมีคนรอ → ถูกปฏิเสธ
  - [ ] ลบคิวคนอื่น → ถูกปฏิเสธ
  - [ ] flow ปกติทุกอย่างของแอปยังทำงาน
- [ ] Publish rules
- [ ] ทดสอบแอปทุกหน้าหลัง publish (login, เติมเงิน, จอง, ซัก, ยกเลิก, ประวัติ)

### ทางเลือก (เมื่อจำเป็น)

- 💡 M2 จำกัดการจองซ้ำหลังยกเลิก — เมื่อพบการปั่นคิว
- 💡 แยก `Queue_count` ไปเอกสาร `WASHER/{id}/META/queue` — เมื่อพบ transaction ล้มบ่อยเพราะ heartbeat ของ ESP32

---

## 5. ความเสี่ยงและข้อควรระวัง

| เรื่อง | ผลกระทบ | วิธีรับมือ |
|---|---|---|
| ย้ายรหัสคิวเป็น uid ขณะมีคิวค้าง | คิวเดิมหาไม่เจอ | รัน migration ตอนไม่มีคนใช้ หรือให้แอปอ่านได้ทั้งสองแบบช่วงเปลี่ยนผ่าน |
| แอปเวอร์ชันเก่ายังใช้รหัสสุ่ม | เกิดคิวซ้ำ | publish rules (L4) หลังทุกเครื่องอัปเดตแอป rules จะบังคับรหัส = uid |
| Rules เขียนผิด | แอปใช้งานไม่ได้ | ทดสอบใน Playground/Emulator ก่อน และเก็บ rules เดิมไว้ย้อนกลับ |
| ESP32 ออฟไลน์ | คิวหมดเวลาไม่ถูกลบ ตัวนับไม่ถูกซ่อม | แอปมี watcher ของตัวเองอยู่แล้ว + L1 ยังกันคิวเกิน |
| ESP32 ใช้ service account | ข้าม rules ได้ | เก็บ `secrets.h` ให้ปลอดภัย ห้าม commit |

---

## 6. สรุปลำดับงาน

1. **Phase 1:** L2 + M1 + ตรวจ L1 — ปิดช่องโหว่จองซ้ำ (แก้แอปอย่างเดียว)
2. **Phase 2:** L5 — ESP32 ลบคิวแบบมีเงื่อนไข
3. **Phase 3:** L3 — ล็อก 1 คน 1 คิว พร้อมจองคิวระดับหอ
4. **Phase 4:** ทดสอบโหลด
5. **Phase 5:** L4 — Security Rules ก่อนเปิดใช้จริง
6. **ทางเลือก:** M2, แยกตัวนับ — เมื่อพบปัญหาจริง

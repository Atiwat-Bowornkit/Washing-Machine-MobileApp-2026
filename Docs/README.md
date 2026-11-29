# เอกสารโปรเจกต์ Sakphajao

| หมวด | ไฟล์ | เนื้อหา |
|---|---|---|
| System | [`System/SYSTEM_OVERVIEW.md`](System/SYSTEM_OVERVIEW.md) | ⭐ ภาพรวมระบบ ฮาร์ดแวร์ Firebase โครงสร้างโฟลเดอร์ งานค้าง — เริ่มอ่านที่นี่ |
| Queue | [`Queue/Queue_Function.md`](Queue/Queue_Function.md) | ระบบคิวเครื่องซักผ้า + แผนงานแต่ละ Phase |
| Queue | [`Queue/Queue_Concurrency_Plan.md`](Queue/Queue_Concurrency_Plan.md) | แผนกันการจองคิวพร้อมกัน (L1–L5, M1) + รายการทดสอบ |
| ทั่วไป | [`CHANGELOG.md`](CHANGELOG.md) | บันทึกการเปลี่ยนแปลง (ใหม่อยู่บนสุด) |
| Testing | [`Testing/TEST_PLAN.md`](Testing/TEST_PLAN.md) | ⭐ แผนทดสอบที่เหลือ (Phase 2, ESP32 จริง, Security Rules, ก่อนใช้จริง) |

เอกสารที่อยู่ที่อื่น (ไม่ได้ย้าย เพราะมีโค้ด/สคริปต์อ้างถึงตำแหน่งเดิม)

- `Firebase_Structure` (รากโปรเจกต์) — โครงสร้างข้อมูล Firestore/RTDB · สคริปต์ใน `tools/firestore_migration/` อ่านไฟล์นี้
- `Circuit_v3.drawio.png` (รากโปรเจกต์) — วงจร
- `Hardware Code/README.md`, `Hardware Code/Sakphajao_ESP32/README.md` — เฟิร์มแวร์และโค้ดทดสอบ
- `tools/firestore_migration/README.md` — วิธีใช้สคริปต์ย้ายข้อมูล

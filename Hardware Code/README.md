# Hardware Code

```
Hardware Code/
├─ Sakphajao_ESP32/          ⭐ เฟิร์มแวร์หลัก (+ secrets.h, secrets.h.example, README.md)
├─ Tests/                    โค้ดทดสอบ (เปิดแต่ละโฟลเดอร์ใน Arduino IDE ได้เลย)
│  ├─ Board_Test/            ทดสอบบอร์ด ESP32 (LED, reset reason, WiFi)
│  ├─ ExampleCode/           ต้นแบบอ่าน ACS712 (กระแส) + YF-S201 (น้ำ)
│  └─ LoadCell/
│     ├─ LoadCell_Simple/    อ่านค่าดิบแบบง่ายที่สุด
│     ├─ LoadCell_Raw/       ค่าดิบ + noise ใช้ตรวจสาย/ช่อง HX711
│     ├─ LoadCell_Filtered/  ค่าดิบแบบกรองค่าเสีย (median)
│     ├─ LoadCell_Kg/        อ่านน้ำหนัก kg + คาลิเบรต (ต้นแบบเฟิร์มแวร์หลัก)
│     └─ LoadCell_Test/      น้ำหนักรวม + แยกน้ำหนักเครื่องเปล่า
└─ Docs/
   └─ LoadCell_Platform/     แบบแท่นชั่ง (PDF) + รูปการยึด load cell (PNG/SVG)
```

> Arduino IDE ต้องให้ไฟล์ `.ino` อยู่ในโฟลเดอร์ชื่อเดียวกัน — อย่าย้ายไฟล์ `.ino` ออกจากโฟลเดอร์ของมัน

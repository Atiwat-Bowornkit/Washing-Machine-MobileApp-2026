# Project Progress: SakPhaJaw (Smart Dashboard)

## 📋 ข้อมูลโครงการ
แอปพลิเคชันจัดการเครื่องซักผ้าอัจฉริยะ (Smart Washer Dashboard) ที่เชื่อมต่อระหว่างผู้ใช้งานและเครื่องซักผ้าผ่านระบบ Cloud

## ✅ ฟังก์ชันที่เสร็จสมบูรณ์แล้ว
- **Authentication System**:
    - [x] Login/Register ด้วย Email ผ่าน Firebase Auth
    - [x] บันทึกข้อมูลผู้ใช้ (User_ID, Name, Email, Balance) ลง Firestore
- **Core Features**:
    - [x] หน้า Home แสดงยอดเงิน Real-time และรายการหอพัก
    - [x] ระบบคำนวณระยะทางและ Location Service (Geolocator)
    - [x] แผนที่แสดงจุดหอพัก (Google Maps) และการนำทาง
    - [x] การเลือกเครื่องซักผ้าและตรวจสอบสถานะแบบ Real-time
    - [x] ระบบสแกน QR Code (Mobile Scanner) และกรอกรหัสเครื่องเอง
- **Transaction & Logic**:
    - [x] ระบบ Wallet จำลองพร้อมการเติมเงิน (Top-up)
    - [x] ระบบจ่ายเงินผ่าน Firestore Transaction เพื่อความปลอดภัย
    - [x] ตัวนับเวลาถอยหลังการซัก (Timer) และระบบ Auto-cleanup เมื่อเสร็จ
    - [x] บันทึกประวัติการใช้งาน (Usage History) และประวัติการเติมเงิน
- **Profile & Storage**:
    - [x] แก้ไขข้อมูลส่วนตัว (ชื่อ, เบอร์โทร)
    - [x] อัปโหลดรูปโปรไฟล์ไปยัง Supabase Storage
- **Authentication System**:
    - [x] Login/Register ด้วย Email ผ่าน Firebase Auth
    - [x] บันทึกข้อมูลผู้ใช้ (User_ID, Name, Email, Balance) ลง Firestore
    - [x] Login ด้วย Google และ Facebook (ผ่าน Firebase Auth)
- **Core Features**:
    - [x] หน้า Home แสดงยอดเงิน Real-time และรายการหอพัก
...
## 🚀 แผนการพัฒนาในอนาคต (To-Do)
- [ ] **Real Payment Gateway**: เชื่อมต่อระบบชำระเงินจริง (เช่น PromptPay API, Stripe)
- [ ] **Usage Analytics**: ระบบสรุปสถิติการใช้งานรายเดือน (กราฟ/ยอดรวม)
- [ ] **Loyalty & Rewards**: ระบบคะแนนสะสม และโปรโมชั่น (ซักครบ 10 ครั้งฟรี 1)
- [ ] **Biometric Security**: เพิ่มการสแกนลายนิ้วมือ/ใบหน้า ก่อนการชำระเงิน
- [ ] **Machine Rating**: ระบบรีวิวและให้คะแนนความพึงพอใจหลังซักเสร็จ
- [ ] **Queue System**: ระบบจองคิว หรือแจ้งเตือนเมื่อเครื่องในหอพักนั้นว่าง
- [ ] **Hardware Integration**: เชื่อมต่อคำสั่ง `Washer_command` กับบอร์ด Relay/IoT ของจริง
- [ ] **Owner Mode**: ระบบจัดการสำหรับเจ้าของหอพัก (Dashboard สรุปรายได้, จัดการเครื่อง, จัดการรายการแจ้งปัญหา)
- [ ] **UI Enhancements**: เพิ่ม Animation, และ Dark Mode

## 📝 บันทึกกิจกรรม (Activity Log)
- **27 เมษายน 2026**:
    - [x] ตรวจสอบและวิเคราะห์โครงสร้างโค้ดทั้งหมดในโฟลเดอร์ `lib`
    - [x] สร้างไฟล์ `GEMINI.md` เพื่อใช้ติดตามความคืบหน้าของโปรเจกต์
    - [x] ตั้งค่าระบบบันทึกกิจกรรมอัตโนมัติเพื่อให้เก็บข้อมูลทุกครั้งที่คุยกัน
    - [x] เพิ่มระบบแจ้งปัญหาเครื่องซักผ้า (Report Issue):
        - สร้างหน้า `ReportIssueScreen`
        - เพิ่มคอลเลกชัน `REPORT` ใน Firestore
        - เพิ่มปุ่มแจ้งปัญหาในหน้า `WashScreen` และอัปเดตการส่งข้อมูล `dormitoryId` จากหน้าต่างๆ
    - [x] ปรับปรุงหน้า `ManualEntryScreen`:
        - เปลี่ยนรูปแบบ Input จาก TextField ปกติ เป็นสไตล์ PIN/OTP Input 6 หลัก
    - [x] ปรับปรุง UI หน้า `WashScreen`:
        - เปลี่ยนปุ่มรายงานปัญหาจาก Icon Only เป็นปุ่มที่มีข้อความ "รายงานปัญหา" เพื่อความชัดเจน
    - [x] เพิ่มการ Login ด้วย Google และ Facebook:
        - เพิ่ม dependencies: `google_sign_in`, `flutter_facebook_auth`, `font_awesome_flutter`
        - อัปเดต `lib/auth_screens.dart` เพิ่มปุ่มและ Logic การ Login
        - เพิ่มระบบตรวจสอบและสร้างข้อมูลผู้ใช้ใน Firestore อัตโนมัติเมื่อ Login ครั้งแรก
    - [x] อัปเดตแผนการพัฒนาในอนาคต (To-Do) ตามข้อเสนอแนะเพิ่มเติม


---
*บันทึกโดย Gemini CLI*


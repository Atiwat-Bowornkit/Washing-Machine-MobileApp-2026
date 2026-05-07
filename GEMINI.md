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
- **1 พฤษภาคม 2026**:
    - [x] พัฒนาและปรับปรุงโค้ด ESP32 (Hardware Integration):
        - แก้ไขลำดับการทำงาน: เมื่อเริ่มซัก ให้กดปุ่ม Power (ขา 33) แล้วตามด้วย Start (ขา 32)
        - แก้ไขลำดับการหยุด: เมื่อซักเสร็จ ให้กดปุ่ม Stop (ขา 32) แล้วตามด้วย Power (ขา 33) เพื่อปิดเครื่อง
        - เพิ่มระบบ Auto-stop ภายในบอร์ด: เมื่อทำงานครบ 20 วินาที บอร์ดจะสั่งหยุดและปิดเครื่องเองเพื่อความปลอดภัย
        - แก้ไขปัญหาการเชื่อมต่อ (Error -127): เพิ่มระบบ Firebase Anonymous Authentication
        - เพิ่มระบบ Serial Debugging เพื่อตรวจสอบสถานะการทำงานผ่าน Serial Monitor
    - [x] ปรับปรุงแอปพลิเคชันมือถือ (Flutter):
        - ปรับเวลาการซักพื้นฐานจาก 10 วินาที เป็น **20 วินาที** ทั่วทั้งระบบ
        - อัปเดตการส่งคำสั่ง `Washer_command: 2` เมื่อนับเวลาถอยหลังเสร็จสิ้น
        - ปรับปรุง Logic การคำนวณเวลาที่เหลือและการแจ้งเตือน (Notification) ให้รองรับ 20 วินาที
    - [x] เพิ่มฟังก์ชันหน้า Profile และ Settings ให้ใช้งานได้จริง:
        - สร้างหน้า `TopupHistoryScreen` แสดงประวัติการเติมเงินจาก Firestore
        - สร้างหน้า `HelpCenterScreen` พร้อมระบบ FAQ และการติดต่อเจ้าหน้าที่ผ่านโทรศัพท์/Line/Email
        - พัฒนาระบบ `AppProvider` (State Management) ด้วยแพ็กเกจ `provider` และ `shared_preferences`
        - **ระบบแจ้งเตือน:** สามารถเปิด-ปิดได้จากหน้าตั้งค่า โดยแอปจะตรวจสอบก่อนส่งการแจ้งเตือนจริง
        - **ระบบภาษา:** รองรับการสลับภาษา ไทย/อังกฤษ เบื้องต้นในหน้าตั้งค่าและแจ้งเตือน
        - **โหมดมืด (Dark Mode):** พัฒนาระบบ Theme สลับโหมดมืด/สว่างได้แบบ Real-time และบันทึกค่าลงในเครื่อง

---
- **7 พฤษภาคม 2026**:
      61 +     - [x] ปรับปรุง UI หน้า `HomeScreen`:
      62 +         - เปลี่ยนรูปแบบการแสดงรายการหอพักจาก ListTile เป็น Card ที่มีรูปภาพขนาดใหญ่ด้านบน
      63 +         - เพิ่มการแสดงรูปภาพหอพัก (`Dormitory_image_url`) อย่างชัดเจน
      64 +         - ปรับปรุงสไตล์ Card ให้ทันสมัยขึ้น พร้อมแสดงระยะทางและไอคอนนำทาง

*บันทึกโดย Gemini CLI*

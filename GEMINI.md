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
- **7 พฤษภาคม 2026**:
    - [x] ปรับปรุงการนำทางในหน้า `HomeScreen`:
        - ทำให้ไอคอนโปรไฟล์ (Avatar) และชื่อผู้ใช้ใน Header สามารถกดเพื่อไปยังหน้า `ProfileScreen` ได้โดยตรง
    - [x] ปรับปรุง UI/UX ครั้งใหญ่ (Overhaul) ให้ดูทันสมัยระดับมืออาชีพ (Pro-Max) อ้างอิงสไตล์ Oterri/Trendy Wash:
        - เปลี่ยนโทนสีหลักเป็น **Fresh Cyan (#0891B2)** และ **Clean Green (#22C55E)** เพื่อความรู้สึกสะอาดและทันสมัย
        - อัปเดต `lib/constants.dart` เพิ่มระบบสี Professional Clean Theme และ Standard Spacing
        - ปรับปรุง `lib/main.dart` ให้รองรับ Dynamic Theme (Light/Dark) พร้อม OLED Dark Mode
        - **HomeScreen**: Wallet Card สไตล์ Glassmorphism, Dormitory Cards ดีไซน์ใหม่พร้อม Hero Animation
        - **DormitoryDetailScreen**: SliverAppBar พร้อมรูปภาพพื้นหลังขนาดใหญ่และสถานะเครื่องซักผ้าที่ชัดเจน
        - **WashScreen**: ดีไซน์ใหม่เน้นความพรีเมียม Timer วงกลมขนาดใหญ่พร้อม Gradient และ Glassmorphism Badge
        - **HistoryScreen**: ปรับปรุงการแสดงผลเครื่องที่กำลังทำงาน (Active) และประวัติย้อนหลังด้วย Card ดีไซน์ใหม่
        - **ProfileScreen**: ปรับปรุงส่วนหัวโปรไฟล์ (Sliver Header) และเมนูการตั้งค่าแบบกลุ่ม (Grouped Menu Cards)
        - **Navbar**: ปรับปรุงเป็นสไตล์ Floating look พร้อม Animated transitions และปุ่ม Scan ที่โดดเด่น
        - แก้ไข Error: เปลี่ยน `CardTheme` เป็น `CardThemeData` เพื่อให้โปรเจกต์ Build ผ่านได้ปกติ
    - [x] แก้ไข Error ในหน้า `HomeScreen`:
        - เพิ่ม Import `wash_screen.dart` และ `history_screens.dart` ที่หายไปหลังจากทำการ Overhaul UI เพื่อให้เรียกใช้ `WashScreen` และ `LiveCountdownText` ได้ถูกต้อง

*บันทึกโดย Gemini CLI*

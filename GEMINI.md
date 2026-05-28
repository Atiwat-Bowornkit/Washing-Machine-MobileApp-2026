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
- **28 พฤษภาคม 2026**:
    - [x] **Dormitory Detail Progress Fix**: แก้ไขปัญหาหลอดเวลาซักไม่ขยับในหน้า `DormitoryDetailScreen` โดยการปรับจูน `BusyWasherProgress` ให้คำนวณสัดส่วนเวลาใหม่ทุกวินาทีให้สอดคล้องกับตัวเลข
    - [x] **WashScreen Restoration (Polished Version)**: กู้คืนการปรับปรุงความสวยงามของ `WashScreen` (เงาฟุ้ง, มุมโค้งพรีเมียม, ชื่อหอพักใน AppBar) โดยยังคงรักษาเค้าโครงเดิมไว้ตามความต้องการของผู้ใช้
    - [x] **Bug Fix: WashScreen Syntax**: แก้ไขปัญหาโค้ดซ้ำซ้อน (Duplicate method) จากการกู้คืนโค้ดในรอบก่อนหน้า
    - [x] **Original Layout Visual Polish**: ปรับปรุงความสวยงามของ `WashScreen` โดยเพิ่มเงาและปรับขนาดองค์ประกอบให้ดูพรีเมียมขึ้นในเค้าโครงเดิม
    - [x] **WashScreen Revert & Logic Preservation**:
        - ย้อนกลับไปใช้เค้าโครงเดิม (หลอดตรง + การ์ดสีเทา) ตามความต้องการล่าสุด โดยยังคงฟังก์ชันการทำงานใหม่ๆ (Dynamic Duration จาก Firestore, Localization) ไว้ทั้งหมด
        - นำตรรกะการดึงชื่อหอพัก (Dormitory Name) มาแสดงใน AppBar ออกเพื่อให้ตรงตาม Layout เดิมเป๊ะๆ
    - [x] **WashScreen Layout Revert**: ย้อนกลับไปใช้เค้าโครงเดิม (Linear Progress Bar + Grey Status Card) ตามความต้องการของผู้ใช้ แต่ยังคงฟังก์ชันการทำงานล่าสุดไว้ (Dynamic Duration, Localization)
    - [x] **Bug Fix: Pro-Max Compilation Errors**:
        - แก้ไข Error `Type 'Timer' not found` โดยการเพิ่ม Import `dart:async` ใน `DormitoryDetailScreen`
        - แก้ไข Error `Member not found: 'slate'` โดยการเปลี่ยนสีจาก `Colors.slate` (ซึ่งไม่มีใน Flutter standard) เป็น `Colors.blueGrey` ใน `WashScreen`
        - แก้ไข Error `The method 'DateFormat' isn't defined` โดยการเพิ่ม Import `package:intl/intl.dart` ใน `WashScreen`
    - [x] **Pro-Max UI & Real-time Enhancements**:
        - **WashScreen**: อัปเกรดดีไซน์เป็นระดับ Pro-Max ด้วย Circular Progress Indicator ขนาดใหญ่, ระบบสี High-contrast, และ Layout แบบพรีเมียม (SliverAppBar + Bouncing Physics)
        - **DormitoryDetailScreen**: เพิ่มระบบแสดงผล Real-time สำหรับเครื่องที่กำลังทำงาน โดยเพิ่มหลอดสถานะ (Progress Bar) และตัวเลขเวลานับถอยหลัง (Live Countdown) ลงในการ์ดเครื่องซักผ้าแต่ละเครื่องโดยตรง
        - สร้าง Widget ใหม่ `BusyWasherTimer` และ `BusyWasherProgress` เพื่อการอัปเดตเวลาที่แม่นยำและประหยัดทรัพยากร
    - [x] **Hot Reload & Run Troubleshooting**:
        - แก้ไขปัญหา Hot Reload ไม่ทำงานเนื่องจาก Compilation Errors ใน `WashScreen`
        - แก้ไขปัญหา `ProviderNotFoundException` และ Firebase Error ในระบบ Smoke Test
        - ให้คำแนะนำการรันแอปบนเครื่องจริง (Physical Device) และการแยกแยะระหว่างการรันเทส (Test) กับการรันแอปจริง (Main App)
    - [x] **WashScreen UI Overhaul**:
        - ปรับปรุงหน้า `WashScreen` ใหม่ทั้งหมดตาม Design Mockup ใน `image.png`
        - เปลี่ยนจาก Timer วงกลมเป็น Linear Progress Bar ภายใน Status Card สีเทา
        - เพิ่มการแสดงข้อมูลแบรนด์เครื่องซักผ้า (`Washer_brand`) และน้ำหนักบรรจุสูงสุด (`Washer_maxload`)
        - เพิ่มส่วนสรุปรายการ (Summary Section) แสดงรายละเอียดค่าบริการ
        - ปรับปรุงส่วนท้ายด้วยปุ่ม "กลับไปยังหน้าแรก" (Cyan) และ "รายงานปัญหา" (Red Outlined) ขนาดใหญ่
        - อัปเดตการดึงข้อมูลจาก Firestore ให้รองรับฟิลด์ใหม่ๆ ที่เพิ่มเข้ามา

- **27 พฤษภาคม 2026**:
    - [x] **UI/UX Enhancements**:
        - **DormitoryDetailScreen**: เพิ่มปุ่มแจ้งปัญหา (Report Button) ที่มุมขวาบนของส่วนหัวหอพัก เพื่อให้ผู้ใช้สามารถแจ้งปัญหาทั่วไปในหอพักนั้นๆ ได้ทันที โดยไม่ต้องเลือกเครื่องซักผ้าก่อน
        - **WashScreen**: นำปุ่มรายงานปัญหาออกจากหน้า Dashboard การซักผ้า เพื่อลดความซับซ้อนของ UI และย้ายไปเน้นที่หน้าหอพักแทน
        - ปรับปรุง `ReportIssueScreen` ให้รองรับการรับข้อมูลแบบ General/Dormitory Level

- **21 พฤษภาคม 2026**:
    - [x] **Security & Config**:
        - ย้าย Credentials ของ Supabase (URL/Anon Key) ไปไว้ในไฟล์ `.env` โดยใช้ `flutter_dotenv` เพื่อความปลอดภัย
        - อัปเดต `.gitignore` เพื่อป้องกันการรั่วไหลของไฟล์ความลับ
    - [x] **Logic Enhancements**:
        - เปลี่ยนระบบ Timer ใน `WashScreen` ให้เป็น Dynamic โดยดึงจากฟิลด์ `Washer_duration` ใน Firestore แทนค่าคงที่
        - ปรับปรุงการอ่านข้อมูลตัวเลขจาก Firestore ให้รองรับทั้ง `int64` และ `double` อย่างถูกต้องแม่นยำ
        - เพิ่มแพ็กเกจ `intl` เพื่อจัดการรูปแบบวันที่และเวลาให้เป็นสากลและอ่านง่าย
    - [x] **New Features & UI/UX (Pro-Max Refinement)**:
        - **AllDormitoriesScreen**: เพิ่มหน้าแสดงรายการหอพักทั้งหมดพร้อมระบบ Search และการเรียงตามระยะทาง
        - **Map Improvements**: 
            - เปลี่ยนหมุดแผนที่ให้เป็นป้ายชื่อหอพัก (Custom Label Pins) ที่วาดผ่าน Canvas
            - เพิ่ม Modal Bottom Sheet แสดงข้อมูลหอพักเบื้องต้นเมื่อกดที่หมุด
        - **History Details**: เพิ่มแผ่นพับรายละเอียดประวัติการใช้งานสไตล์ "ตั๋วใบเสร็จ" (Ticket Detail Look)
        - **Active Machines UI**: ปรับโฉมการ์ดเครื่องที่กำลังทำงานให้สวยงามสไตล์ Otteri ด้วยพรีเมียม Gradient และไอคอนเคลื่อนไหว
        - **Bug Fix**: แก้ไขปัญหา UI Overflow (Bottom overflowed) ในหน้า Home และประวัติ โดยการขยายความสูงและปรับ Layout ให้ยืดหยุ่น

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

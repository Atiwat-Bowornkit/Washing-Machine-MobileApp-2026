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
    - [x] **Authentication Cleanup**:
        - นำระบบ Login ด้วย Facebook ออกจากหน้าจอเข้าสู่ระบบ เพื่อลดความซับซ้อนและเน้นการใช้งานผ่าน Email และ Google เป็นหลัก
    - [x] **Security & Logic Improvements (Dormitory Detail)**:
        - เพิ่มระบบป้องกันการเข้าถึงเครื่องซักผ้า: หากเครื่องซักผ้ามีสถานะ "กำลังทำงาน" โดยผู้ใช้อื่น ผู้ใช้อื่นจะไม่สามารถกดเข้าไปดูในหน้า `WashScreen` ได้ และจะมีการแสดงข้อความแจ้งเตือนแทน เพื่อความเป็นส่วนตัวและความปลอดภัยของข้อมูลการใช้งาน
    - [x] **Data Display Enhancements (Home & Dormitory Detail Screen)**:
        - เพิ่มการแสดงผล **Dormitory_address** ในรายการหอพักหน้า Home
        - เพิ่มการแสดงผล **Washer_location** (ชั้น/ตำแหน่ง) และ **Washer_maxload** (ขนาดความจุ) ทั้งในหน้า Home (การ์ดเครื่องที่กำลังทำงาน) และหน้า **DormitoryDetailScreen** (รายการเครื่องซักผ้าทั้งหมดในหอพัก) เพื่อให้ข้อมูลที่ครบถ้วนสม่ำเสมอกันทุกหน้า
    - [x] **Typography Upgrade**:
        - ติดตั้งแพ็กเกจ `google_fonts` และเปลี่ยนฟอนต์หลักของแอปเป็น **"Kanit"** ทั้งใน Light และ Dark Mode เพื่อความสวยงาม ทันสมัย และอ่านง่ายสำหรับภาษาไทย
    - [x] **Logic & UX Improvements (Wash Screen)**:
        - เพิ่มระบบตรวจสอบยอดเงินก่อนเริ่มซัก หากเงินไม่พอจะแสดง Popup แจ้งเตือนสไตล์พรีเมียมพร้อมปุ่มนำทางไปหน้าเติมเงิน (`TopupScreen`)
        - ปรับโฉมหน้าต่างยืนยันการชำระเงิน (Payment Confirmation) ให้แสดงรายละเอียดแบบสรุป (Receipt Look) ได้แก่ ชื่อเครื่อง, ตำแหน่ง, ระยะเวลาการซัก และยอดรวมที่ต้องจ่าย เพื่อความชัดเจนก่อนกดยืนยัน
    - [x] **UI/UX Refinement (Animation Overhaul)**:
        - ติดตั้งแพ็กเกจ `flutter_animate` เพื่อยกระดับความลื่นไหลของ UI
        - เพิ่ม **Entrance Animations**: ส่วนหัว (Header) สไลด์ลงจากบน และบัตรวอลเล็ต (Wallet Card) สไลด์ขึ้นจากล่างพร้อม Fade-in
        - เพิ่ม **Staggered Animations**: รายการหอพักจะค่อยๆ สไลด์จากขวาเข้ามาทีละรายการ (Sequential delay) ทำให้แอปดูมีชีวิตชีวา
        - เพิ่ม **Active State Animation**: การ์ดเครื่องที่กำลังทำงาน (In Progress) จะมีเอฟเฟกต์ **Shimmer** วิ่งผ่านตลอดเวลาเพื่อเน้นย้ำสถานะการทำงานแบบ Real-time
    - [x] **UI/UX Refinement (Profile Screen)**:
        - ปรับปรุงโครงสร้างเมนูในหน้า Profile โดยแยก "แก้ไขข้อมูล", "ประวัติ", "การตั้งค่า" และ "ศูนย์ช่วยเหลือ" ออกเป็นก้อน (Card) อิสระและลบเส้นคั่น (Divider) ออกเพื่อความทันสมัย
        - ทำให้ส่วนยอดเงินคงเหลือ (Wallet Card) สามารถกดเพื่อนำทางไปยังหน้าเติมเงิน (`TopupScreen`) ได้ทันที
        - แก้ไขตำแหน่งและสัดส่วนของปุ่มในหน้าต่างยืนยันออกจากระบบ (Sign Out Dialog) โดยใช้ `FittedBox` และปรับ Padding ให้สมดุล
    - [x] **UX & Accessibility Improvements**:
        - **Dark Mode Support**: แก้ไขปัญหาตัวอักษรสีดำในหน้าเติมเงิน (ยอดเงินปัจจุบัน และ Dialog สำเร็จ) ให้เปลี่ยนสีตาม Theme อัตโนมัติทำให้อ่านง่ายในโหมดมืด
        - **Form Usability**: ปรับปรุงหน้าแก้ไขโปรไฟล์ให้ย้าย Cursor ไปไว้ท้ายสุดอัตโนมัติ และเปลี่ยนคำว่า "ไม่ระบุเบอร์โทรศัพท์" จากค่าเริ่มต้นเป็น `hintText` เพื่อให้ผู้ใช้กรอกข้อมูลใหม่ได้ทันทีโดยไม่ต้องลบของเก่า
- **24 พฤษภาคม 2026**:
    - [x] **ESP32 Integration**:
        - ปรับปรุงโค้ด ESP32 ให้สัมพันธ์กับ Flutter โดยเปลี่ยนสถานะจาก `in_use` เป็น `busy`
        - เพิ่มระบบ Acknowledge Command (รีเซ็ต Command เป็น 0 หลังรับทราบ) และรองรับคำสั่งหยุดเครื่อง (Command 2)
    - [x] **Time & Progress Logic**:
        - แก้ไขปัญหาเวลานับถอยหลังไม่ตรงกัน โดยใช้การ Sync เวลาสิ้นสุด (`Washer_finish_time`) จาก Firestore
        - พัฒนา Widget `LiveWashingProgress` คำนวณความคืบหน้าแบบ Real-time (อัปเดตทุก 100ms) ทำให้หลอดวิ่งได้อย่างลื่นไหล
        - รองรับการคำนวณ Progress ตามระยะเวลาจริงจากฟิลด์ `Washer_duration`
    - [x] **UI/UX (Vibrant Blue Edition)**:
        - ปรับโฉมการ์ด "กำลังดำเนินการ" เป็น **สีฟ้าสดใส (#0EA5E9)** พร้อมเงาที่มีมิติ
        - ปรับลำดับความสำคัญของข้อมูล: แสดง **ชื่อหอพัก** ไว้บนสุด และชื่อเครื่องอยู่ด้านล่าง
        - อัปเดต Ticket Detail ในหน้า History ให้ดึงชื่อหอพักจริงจากคอลเลกชัน `DORMITORY` (ฟิลด์ `Dromitory_name`)
    - [x] **Stability & Fixes**:
        - แก้ไข Syntax Error ครั้งใหญ่ในหน้า `home_screens.dart` และจัดระเบียบโครงสร้าง Widget ใหม่
        - ปรับปรุงการอ่านข้อมูลตัวเลขให้รองรับหลาย Type ป้องกันแอปแครช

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

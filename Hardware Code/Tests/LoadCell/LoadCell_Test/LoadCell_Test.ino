/*
 * LoadCell_Test — อ่านน้ำหนักรวม (รวมน้ำหนักเครื่องซักผ้า) จาก Load Cell 4 ตัว ผ่าน HX711
 * บอร์ด: LOLIN32 Lite (ESP32)
 *
 * การต่อสาย HX711 → ESP32
 *   VCC → 3V   |  GND → GND (GND ร่วมกับทุกอุปกรณ์)
 *   DT  → GPIO 19
 *   SCK → GPIO 18   (ไม่ใช้ขา 22 เพราะมี LED บนบอร์ด ทำให้อ่านค่าผิดพลาด)
 *
 * ไลบรารี: "HX711 Arduino Library" by Bogdan Necula
 * Serial Monitor: 115200 baud, line ending = "Newline"
 *
 * ---------------- ค่าที่แสดง ----------------
 *   รวม  = น้ำหนักทั้งหมดบนแท่น (เครื่องซักผ้า + ผ้า + น้ำ)
 *   เครื่อง = น้ำหนักเครื่องเปล่าที่บันทึกไว้ (คำสั่ง w)
 *   ผ้า   = รวม − เครื่อง   (ถูกต้องเฉพาะตอนเครื่องไม่มีน้ำ)
 *
 * ---------------- ตั้งค่าครั้งแรก ----------------
 * 1) ตั้งศูนย์ (เลือกวิธีใดวิธีหนึ่ง)
 *    ก. ยกเครื่องซักผ้าออกจากแท่น → พิมพ์ z → วางเครื่องกลับ           (แม่นที่สุด)
 *    ข. ยกเครื่องออกไม่ได้ → ทำข้อ 2 ก่อน แล้วพิมพ์ k <น้ำหนักเครื่องตามสเปก กรัม>
 *       เช่น k 65000  (ระบบคำนวณจุดศูนย์ย้อนกลับให้)
 * 2) คาลิเบรต (ทำได้ทั้งที่เครื่องวางอยู่)
 *    พิมพ์ b (จำค่าตอนนี้) → วางของที่รู้น้ำหนัก เช่น ถังน้ำ 10 kg → พิมพ์ c 10000
 * 3) เครื่องว่าง ไม่มีผ้า ไม่มีน้ำ → พิมพ์ w (บันทึกน้ำหนักเครื่องเปล่า)
 *
 * ---------------- คำสั่งทั้งหมด ----------------
 *   z          ตั้งศูนย์ (แท่นต้องว่าง ไม่มีเครื่องซักผ้า)
 *   b          จำค่าปัจจุบันเป็นจุดอ้างอิงสำหรับคาลิเบรต
 *   c <กรัม>    คาลิเบรต: น้ำหนักที่เพิ่มขึ้นจากจุด b
 *   k <กรัม>    บอกน้ำหนักรวมที่อยู่บนแท่นตอนนี้ (ใช้แทน z เมื่อยกเครื่องออกไม่ได้)
 *   w          บันทึกน้ำหนักรวมตอนนี้เป็น "เครื่องเปล่า"
 *   f <factor> ตั้ง calibration factor เอง
 *   r          แสดงค่าดิบ   |  p  หยุด/เริ่มพิมพ์  |  s  แสดงค่าที่บันทึก
 *   x          ล้างค่าที่บันทึกทั้งหมด (เริ่มตั้งค่าใหม่)
 *
 * ค่าทั้งหมดบันทึกในหน่วยความจำ ESP32 (ปิดเครื่องแล้วไม่หาย)
 */

#include <HX711.h>
#include <Preferences.h>

// ---------- ตั้งค่า ----------
const int   PIN_DT  = 19;
const int   PIN_SCK = 18;
const float CLOTHES_THRESHOLD_G = 300.0;   // ผ้า ≥ ค่านี้ = มีผ้า (ตรงกับแอป)
const int   SAMPLES = 10;
const unsigned long PRINT_INTERVAL_MS = 1000;

HX711 scale;
Preferences prefs;

float calFactor    = 0;     // 0 = ยังไม่คาลิเบรต
long  zeroOffset   = 0;     // ค่าดิบเมื่อแท่นว่าง
bool  hasZero      = false;
float washerWeight = -1;    // กรัม, -1 = ยังไม่บันทึก
long  baselineRaw  = 0;
bool  hasBaseline  = false;
bool  autoPrint    = true;
unsigned long lastPrint = 0;

// ---------- ฟังก์ชันช่วย ----------
bool waitReady(unsigned long timeoutMs = 1000) {
  unsigned long start = millis();
  while (!scale.is_ready()) {
    if (millis() - start > timeoutMs) return false;
    delay(5);
  }
  return true;
}

bool readRaw(long &out, int times = SAMPLES) {
  if (!waitReady()) { Serial.println(F("❌ HX711 ไม่ตอบสนอง ตรวจสายไฟ")); return false; }
  out = scale.read_average(times);
  return true;
}

float rawToGrams(long raw) { return (raw - zeroOffset) / calFactor; }

void saveSettings() {
  prefs.putFloat("factor", calFactor);
  prefs.putLong("zero", zeroOffset);
  prefs.putBool("hasZero", hasZero);
  prefs.putFloat("washer", washerWeight);
}

void printSettings() {
  Serial.println(F("------------ ค่าที่บันทึกไว้ ------------"));
  if (calFactor != 0) Serial.printf("calibration factor : %.4f\n", calFactor);
  else                Serial.println(F("calibration factor : ยังไม่คาลิเบรต (b → c <กรัม>)"));
  if (hasZero) Serial.printf("จุดศูนย์ (raw)      : %ld\n", zeroOffset);
  else         Serial.println(F("จุดศูนย์            : ยังไม่ตั้ง (z หรือ k <กรัม>)"));
  if (washerWeight >= 0) Serial.printf("น้ำหนักเครื่องเปล่า  : %.2f kg\n", washerWeight / 1000.0);
  else                   Serial.println(F("น้ำหนักเครื่องเปล่า  : ยังไม่บันทึก (w)"));
  Serial.println(F("----------------------------------------"));
}

// ---------- คำสั่ง ----------
void cmdZero() {
  long raw;
  Serial.println(F("กำลังตั้งศูนย์... แท่นต้องว่าง (ไม่มีเครื่องซักผ้า)"));
  if (!readRaw(raw, 30)) return;
  zeroOffset = raw;
  hasZero = true;
  saveSettings();
  Serial.printf("✅ ตั้งศูนย์แล้ว (raw = %ld)\n", zeroOffset);
}

void cmdBaseline() {
  if (!readRaw(baselineRaw, 30)) return;
  hasBaseline = true;
  Serial.printf("✅ จำค่าแล้ว (raw = %ld) → วางของที่รู้น้ำหนัก แล้วพิมพ์ c <กรัม>\n", baselineRaw);
}

void cmdCalibrate(float grams) {
  if (grams <= 0)    { Serial.println(F("❌ ใส่น้ำหนักเป็นกรัม เช่น c 10000")); return; }
  long ref = hasBaseline ? baselineRaw : zeroOffset;
  if (!hasBaseline && !hasZero) { Serial.println(F("❌ พิมพ์ b ก่อนวางของ")); return; }
  long raw;
  if (!readRaw(raw, 30)) return;
  long diff = raw - ref;
  if (labs(diff) < 100) { Serial.println(F("❌ ค่าเปลี่ยนน้อยเกินไป — วางของแล้วหรือยัง?")); return; }
  calFactor = diff / grams;
  hasBaseline = false;
  saveSettings();
  Serial.printf("✅ factor = %.4f\n", calFactor);
  if (!hasZero) Serial.println(F("👉 ต่อไป: ตั้งศูนย์ด้วย z (ยกเครื่องออก) หรือ k <น้ำหนักรวมตอนนี้ กรัม>"));
}

void cmdKnownTotal(float grams) {
  if (calFactor == 0) { Serial.println(F("❌ ต้องคาลิเบรตก่อน (b → c <กรัม>)")); return; }
  if (grams <= 0)     { Serial.println(F("❌ ใส่น้ำหนักรวมเป็นกรัม เช่น k 65000")); return; }
  long raw;
  if (!readRaw(raw, 30)) return;
  zeroOffset = raw - (long)(grams * calFactor);
  hasZero = true;
  saveSettings();
  Serial.printf("✅ ตั้งจุดศูนย์จากน้ำหนัก %.2f kg แล้ว\n", grams / 1000.0);
}

void cmdWasher() {
  if (calFactor == 0 || !hasZero) { Serial.println(F("❌ ตั้งศูนย์และคาลิเบรตก่อน")); return; }
  long raw;
  if (!readRaw(raw, 30)) return;
  washerWeight = rawToGrams(raw);
  saveSettings();
  Serial.printf("✅ บันทึกน้ำหนักเครื่องเปล่า = %.2f kg\n", washerWeight / 1000.0);
}

void handleSerial() {
  if (!Serial.available()) return;
  String line = Serial.readStringUntil('\n');
  line.trim();
  if (line.length() == 0) return;
  char  cmd = tolower(line.charAt(0));
  float arg = line.length() > 1 ? line.substring(1).toFloat() : 0;

  switch (cmd) {
    case 'z': cmdZero(); break;
    case 'b': cmdBaseline(); break;
    case 'c': cmdCalibrate(arg); break;
    case 'k': cmdKnownTotal(arg); break;
    case 'w': cmdWasher(); break;
    case 'f':
      if (arg == 0) { Serial.println(F("❌ factor ต้องไม่เป็น 0")); break; }
      calFactor = arg; saveSettings();
      Serial.printf("✅ factor = %.4f\n", calFactor);
      break;
    case 'r': { long raw; if (readRaw(raw)) Serial.printf("raw = %ld\n", raw); } break;
    case 'p':
      autoPrint = !autoPrint;
      Serial.println(autoPrint ? F("▶ เริ่มพิมพ์ค่า") : F("⏸ หยุดพิมพ์ค่า"));
      break;
    case 's': printSettings(); break;
    case 'x':
      prefs.clear();
      calFactor = 0; zeroOffset = 0; hasZero = false; washerWeight = -1; hasBaseline = false;
      Serial.println(F("✅ ล้างค่าทั้งหมดแล้ว เริ่มตั้งค่าใหม่ได้"));
      break;
    default:  Serial.println(F("คำสั่ง: z | b | c <g> | k <g> | w | f <factor> | r | p | s | x"));
  }
}

// ---------- setup / loop ----------
void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println();
  Serial.println(F("=== Load Cell Test — น้ำหนักรวม (HX711: DT=19, SCK=18) ==="));

  prefs.begin("loadcell", false);
  calFactor    = prefs.getFloat("factor", 0);
  zeroOffset   = prefs.getLong("zero", 0);
  hasZero      = prefs.getBool("hasZero", false);
  washerWeight = prefs.getFloat("washer", -1);
  if (calFactor == 1.0f) calFactor = 0;   // ค่าค้างจากโค้ดทดสอบรุ่นแรก (ยังไม่เคยคาลิเบรตจริง)

  scale.begin(PIN_DT, PIN_SCK);
  if (!waitReady(2000)) Serial.println(F("❌ ไม่พบ HX711 — ตรวจ VCC/GND, DT=19, SCK=18"));

  // ไม่ตั้งศูนย์อัตโนมัติ เพราะตอนเปิดเครื่องมีเครื่องซักผ้าวางอยู่บนแท่น
  printSettings();
  if (calFactor == 0 || !hasZero) {
    Serial.println(F("👉 ยังตั้งค่าไม่ครบ ดูขั้นตอน 'ตั้งค่าครั้งแรก' ด้านบนของโค้ด"));
  }
}

void loop() {
  handleSerial();
  if (!autoPrint || millis() - lastPrint < PRINT_INTERVAL_MS) return;
  lastPrint = millis();

  long raw;
  if (!waitReady(500)) { Serial.println(F("⚠️ HX711 ไม่พร้อม")); return; }
  raw = scale.read_average(SAMPLES);

  if (calFactor == 0 || !hasZero) {
    Serial.printf("raw: %ld   (ยังตั้งค่าไม่ครบ — พิมพ์ s ดูสถานะ)\n", raw);
    return;
  }

  float total = rawToGrams(raw);
  if (washerWeight >= 0) {
    float clothes = total - washerWeight;
    if (fabs(clothes) < 50) clothes = 0;          // ตัดสัญญาณรบกวนรอบศูนย์
    Serial.printf("รวม: %7.2f kg | เครื่อง: %6.2f kg | ผ้า: %6.2f kg | %s | raw: %ld\n",
                  total / 1000.0, washerWeight / 1000.0, clothes / 1000.0,
                  clothes >= CLOTHES_THRESHOLD_G ? "มีผ้า 👕" : "ว่าง", raw);
  } else {
    Serial.printf("รวม: %7.2f kg | raw: %ld   (พิมพ์ w ตอนเครื่องว่าง เพื่อแยกน้ำหนักผ้า)\n",
                  total / 1000.0, raw);
  }
}

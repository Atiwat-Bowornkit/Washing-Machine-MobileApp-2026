/*
 * LoadCell_Kg — อ่านน้ำหนักเป็นกิโลกรัม (Load Cell 4 ตัว + HX711)
 * บอร์ด: LOLIN32 Lite · HX711 DT = GPIO 19, SCK = GPIO 18, VCC = 3V
 * ไลบรารี: "HX711 Arduino Library" by Bogdan Necula
 * Serial Monitor: 115200 baud, line ending = "Newline"
 *
 * ── ตั้งค่าครั้งแรก ──
 *   1) แท่นว่าง → พิมพ์ t            (ตั้งศูนย์)
 *   2) วางของที่รู้น้ำหนัก → พิมพ์ c 5   (5 = กิโลกรัม เช่น ขวดน้ำ 6 ขวด 1.5 ลิตร ≈ 9 kg)
 *   ค่าที่ตั้งจะถูกบันทึกไว้ ปิดเครื่องแล้วไม่หาย
 *
 * ── คำสั่ง ──
 *   t        ตั้งศูนย์ (tare)
 *   c <kg>   คาลิเบรตด้วยของที่รู้น้ำหนัก
 *   s        แสดงค่าที่บันทึกไว้
 *   x        ล้างค่าทั้งหมด
 */

#include <HX711.h>
#include <Preferences.h>

const int   PIN_DT  = 19;
const int   PIN_SCK = 18;
const int   N_MEDIAN = 7;              // อ่าน 7 ครั้ง เอาค่ากลาง (ตัดค่ากระโดด)
const float SMOOTH   = 0.3;            // 0–1 ยิ่งน้อยยิ่งนิ่ง แต่ตอบสนองช้าลง
const unsigned long PRINT_MS = 500;

HX711 scale;
Preferences prefs;

long  offset = 0;          // ค่าดิบตอนแท่นว่าง
float factor = 0;          // ค่าดิบต่อ 1 kg (0 = ยังไม่คาลิเบรต)
float kgSmooth = 0;
bool  first = true;
unsigned long lastPrint = 0;

// ค่าที่เกิดจากการสื่อสารผิดพลาด ไม่ใช่ค่าน้ำหนัก
bool isGarbage(long v) {
  return v == 0 || v == -1 || v == 8388607 || v == -8388608 || v == 4194303 ||
         (v <= -6000000 && v >= -7400000);
}

bool readMedian(long &out) {
  long buf[N_MEDIAN];
  int n = 0;
  for (int tries = 0; tries < N_MEDIAN * 2 && n < N_MEDIAN; tries++) {
    unsigned long t = millis();
    while (!scale.is_ready()) {
      if (millis() - t > 300) return false;
      delay(1);
    }
    long v = scale.read();
    if (!isGarbage(v)) buf[n++] = v;
  }
  if (n < 3) return false;
  for (int i = 1; i < n; i++) {
    long k = buf[i]; int j = i - 1;
    while (j >= 0 && buf[j] > k) { buf[j + 1] = buf[j]; j--; }
    buf[j + 1] = k;
  }
  out = buf[n / 2];
  return true;
}

bool readAverage(long &out, int times) {        // ใช้ตอนตั้งศูนย์/คาลิเบรต
  long long sum = 0; int n = 0;
  for (int i = 0; i < times; i++) {
    long v;
    if (readMedian(v)) { sum += v; n++; }
  }
  if (n == 0) return false;
  out = sum / n;
  return true;
}

void save() {
  prefs.putLong("offset", offset);
  prefs.putFloat("factor", factor);
}

void cmdTare() {
  Serial.println("กำลังตั้งศูนย์... อย่าแตะแท่น");
  long v;
  if (!readAverage(v, 5)) { Serial.println("❌ อ่าน HX711 ไม่ได้"); return; }
  offset = v;
  save();
  first = true;
  Serial.printf("✅ ตั้งศูนย์แล้ว (offset = %ld)\n", offset);
}

void cmdCalibrate(float kg) {
  if (kg <= 0) { Serial.println("❌ ใส่น้ำหนักเป็น kg เช่น c 5"); return; }
  Serial.printf("กำลังคาลิเบรตด้วย %.2f kg... วางของไว้นิ่งๆ\n", kg);
  long v;
  if (!readAverage(v, 5)) { Serial.println("❌ อ่าน HX711 ไม่ได้"); return; }
  long diff = v - offset;
  if (labs(diff) < 1000) {
    Serial.println("❌ ค่าเปลี่ยนน้อยเกินไป — ตั้งศูนย์ (t) ตอนแท่นว่างแล้วหรือยัง?");
    return;
  }
  factor = diff / kg;        // ถ้า load cell ให้ค่าติดลบเมื่อกด factor จะติดลบเอง น้ำหนักยังออกมาเป็นบวก
  save();
  first = true;
  Serial.printf("✅ factor = %.2f ค่าดิบ/kg\n", factor);
}

void printSettings() {
  Serial.printf("offset = %ld\n", offset);
  if (factor != 0) Serial.printf("factor = %.2f ค่าดิบ/kg\n", factor);
  else             Serial.println("factor = ยังไม่คาลิเบรต (วางของแล้วพิมพ์ c <kg>)");
}

void handleSerial() {
  if (!Serial.available()) return;
  String line = Serial.readStringUntil('\n');
  line.trim();
  if (line.length() == 0) return;
  char c = tolower(line.charAt(0));
  float arg = line.substring(1).toFloat();
  switch (c) {
    case 't': cmdTare(); break;
    case 'c': cmdCalibrate(arg); break;
    case 's': printSettings(); break;
    case 'x': prefs.clear(); offset = 0; factor = 0; first = true;
              Serial.println("✅ ล้างค่าแล้ว"); break;
    default:  Serial.println("คำสั่ง: t | c <kg> | s | x");
  }
}

void setup() {
  Serial.begin(115200);
  delay(500);                       // รอ HX711 พร้อมหลังเปิดไฟ
  Serial.println("\n=== LoadCell_Kg (DT=19, SCK=18) ===");
  scale.begin(PIN_DT, PIN_SCK);
  prefs.begin("loadkg", false);
  offset = prefs.getLong("offset", 0);
  factor = prefs.getFloat("factor", 0);

  if (offset == 0) {
    delay(500);
    cmdTare();                      // ครั้งแรก: ตั้งศูนย์อัตโนมัติ (แท่นต้องว่าง)
  }
  printSettings();
}

void loop() {
  handleSerial();
  if (millis() - lastPrint < PRINT_MS) return;
  lastPrint = millis();

  long raw;
  if (!readMedian(raw)) { Serial.println("⚠️ อ่าน HX711 ไม่ได้ — ตรวจสาย"); return; }

  if (factor == 0) {
    Serial.printf("ยังไม่คาลิเบรต · raw = %ld (วางของแล้วพิมพ์ c <kg>)\n", raw);
    return;
  }

  float kg = (raw - offset) / factor;
  // น้ำหนักเปลี่ยนมาก (วาง/ยกของ) → ตามทันที · เปลี่ยนน้อย → เฉลี่ยให้นิ่ง
  float a = fabs(kg - kgSmooth) > 1.0 ? 0.8 : SMOOTH;
  kgSmooth = first ? kg : kgSmooth + a * (kg - kgSmooth);
  first = false;

  float shown = fabs(kgSmooth) < 0.05 ? 0 : kgSmooth;   // ตัดค่าแกว่งรอบศูนย์
  Serial.printf("น้ำหนัก: %7.2f kg\n", shown);
}

// ทดสอบ Load Cell แบบกรองค่าเสีย — HX711 DT = 19, SCK = 18
// (ถ้ายังใช้ SCK = 22 ให้แก้ PIN_SCK เป็น 22)
// ไลบรารี: "HX711 Arduino Library" by Bogdan Necula · Serial Monitor/Plotter 115200
//
// แสดง: ค่ากลาง (median) ของ 7 ครั้ง ที่ตัดค่าเสียออกแล้ว + ค่าที่เปลี่ยนจากตอนเริ่ม
// พิมพ์ r = ตั้งศูนย์ใหม่

#include <HX711.h>

const int PIN_DT  = 19;
const int PIN_SCK = 18;
const int N = 7;

HX711 scale;
long base = 0;
bool hasBase = false;
unsigned long badCount = 0;

// ค่าที่เกิดจากการสื่อสารผิดพลาด (บิตเลื่อน / ค่าขอบสุด) — ไม่ใช่ค่าน้ำหนัก
bool isGarbage(long v) {
  return v == 8388607 || v == -8388608 || v == 4194303 || v == -1 ||
         (v <= -6000000 && v >= -7400000);
}

bool readOne(long &v) {
  unsigned long t = millis();
  while (!scale.is_ready()) {
    if (millis() - t > 300) return false;
    delay(1);
  }
  v = scale.read();
  return !isGarbage(v);
}

bool readMedian(long &out) {
  long buf[N];
  int n = 0;
  for (int i = 0; i < N * 2 && n < N; i++) {
    long v;
    if (readOne(v)) buf[n++] = v;
    else badCount++;
  }
  if (n < 3) return false;
  for (int i = 1; i < n; i++) {             // insertion sort
    long k = buf[i]; int j = i - 1;
    while (j >= 0 && buf[j] > k) { buf[j + 1] = buf[j]; j--; }
    buf[j + 1] = k;
  }
  out = buf[n / 2];
  return true;
}

void setup() {
  Serial.begin(115200);
  delay(300);
  scale.begin(PIN_DT, PIN_SCK);
  Serial.println("LoadCell_Filtered: DT=19 SCK=18");
}

void loop() {
  if (Serial.available() && tolower(Serial.read()) == 'r') hasBase = false;

  long v;
  if (!readMedian(v)) {
    Serial.println("HX711 อ่านไม่ได้ (สาย/ไฟ)");
    delay(200);
    return;
  }
  if (v == 0) {                             // 0 ล้วน = HX711 ไม่มีไฟเลี้ยง
    Serial.println("raw = 0 — HX711 ไม่มีไฟ? ตรวจสาย VCC/GND");
    hasBase = false;
    delay(500);
    return;
  }
  if (!hasBase) { base = v; hasBase = true; }

  // รูปแบบนี้ Serial Plotter แสดงเป็นเส้น change ได้
  Serial.printf("change:%ld raw:%ld bad:%lu\n", v - base, v, badCount);
  delay(100);
}

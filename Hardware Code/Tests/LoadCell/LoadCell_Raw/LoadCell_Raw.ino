/*
 * LoadCell_Raw — อ่านค่าดิบ (raw) จาก HX711 อย่างเดียว ใช้ตรวจสายและการติดตั้ง load cell
 * บอร์ด: LOLIN32 Lite · DT = GPIO 19 · SCK = GPIO 18
 * ไลบรารี: "HX711 Arduino Library" by Bogdan Necula
 * Serial Monitor: 115200 baud
 *
 * แต่ละบรรทัดแสดง
 *   raw    = ค่าดิบเฉลี่ย 10 ครั้ง
 *   change = ต่างจากค่าตอนเริ่มเปิดเครื่อง (กดแท่นแล้วค่านี้ควรเปลี่ยนเป็นหลักพันขึ้นไป)
 *   noise  = ค่าสูงสุด − ต่ำสุด ใน 10 ครั้ง (ยิ่งน้อยยิ่งนิ่ง ปกติไม่เกินหลักร้อย)
 *
 * คำสั่ง (พิมพ์แล้ว Enter)
 *   r = ตั้งค่าเริ่มต้นใหม่ (change กลับเป็น 0)
 *   a = อ่านช่อง A gain 128 (ค่าเริ่มต้น — สายต่อที่ A+/A−)
 *   m = อ่านช่อง A gain 64
 *   b = อ่านช่อง B gain 32  (ถ้าสายสัญญาณต่ออยู่ที่ B+/B−)
 */

#include <HX711.h>

const int PIN_DT  = 19;
const int PIN_SCK = 18;
const int SAMPLES = 10;

HX711 scale;
long startRaw = 0;
const char* chName = "A/128";

bool readRaw(long &avg, long &noise) {
  long sum = 0, mn = LONG_MAX, mx = LONG_MIN;
  for (int i = 0; i < SAMPLES; i++) {
    unsigned long t = millis();
    while (!scale.is_ready()) {
      if (millis() - t > 500) return false;
      delay(1);
    }
    long v = scale.read();
    sum += v;
    if (v < mn) mn = v;
    if (v > mx) mx = v;
  }
  avg = sum / SAMPLES;
  noise = mx - mn;
  return true;
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println();
  Serial.println(F("=== HX711 Raw (DT=19, SCK=18) ==="));
  scale.begin(PIN_DT, PIN_SCK);

  long noise;
  if (readRaw(startRaw, noise)) {
    Serial.printf("ค่าเริ่มต้น = %ld\n", startRaw);
  } else {
    Serial.println(F("❌ ไม่พบ HX711 — ตรวจ VCC, GND, DT=19, SCK=18"));
  }
}

void loop() {
  if (Serial.available()) {
    char c = Serial.read();
    long n;
    if (c == 'r' || c == 'R') {
      if (readRaw(startRaw, n)) Serial.printf("ตั้งค่าเริ่มต้นใหม่ = %ld\n", startRaw);
    } else if (c == 'a' || c == 'm' || c == 'b') {
      byte g = (c == 'a') ? 128 : (c == 'm') ? 64 : 32;
      chName = (c == 'a') ? "A/128" : (c == 'm') ? "A/64" : "B/32";
      scale.set_gain(g);
      readRaw(startRaw, n);                // ทิ้งค่าแรกหลังเปลี่ยนช่อง
      if (readRaw(startRaw, n)) Serial.printf("▶ เปลี่ยนเป็นช่อง %s · ค่าเริ่มต้น = %ld\n", chName, startRaw);
    }
  }

  long raw, noise;
  if (readRaw(raw, noise)) {
    if (raw == 0 && noise == 0) {          // ได้ 0 ล้วน = HX711 ไม่มีไฟเลี้ยง หรือขา DT ต่อลง GND
      Serial.println(F("⚠️ raw = 0 ตลอด — HX711 ไม่มีไฟ? ตรวจสาย VCC/GND ของ HX711"));
      startRaw = 0;
      delay(500);
      return;
    }
    if (startRaw == 0) {                   // ได้ค่าจริงครั้งแรก → ใช้เป็นค่าเริ่มต้น
      startRaw = raw;
      Serial.printf("ค่าเริ่มต้น = %ld\n", startRaw);
    }
    Serial.printf("[%s] raw: %9ld | change: %+9ld | noise: %6ld\n", chName, raw, raw - startRaw, noise);
  } else {
    Serial.println(F("⚠️ HX711 ไม่ตอบสนอง"));
  }
  delay(300);
}

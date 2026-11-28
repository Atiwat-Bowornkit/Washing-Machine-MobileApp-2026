// ทดสอบ Load Cell แบบง่าย — HX711 DT = 19, SCK = 18
// ไลบรารี: "HX711 Arduino Library" by Bogdan Necula
// Serial Monitor: 115200

#include <HX711.h>

HX711 scale;

void setup() {
  Serial.begin(115200);
  scale.begin(19, 18);   // DT, SCK
  Serial.println("เริ่มทดสอบ Load Cell");
}

void loop() {
  if (scale.is_ready()) {
    long raw = scale.read();
    Serial.println(raw);
  } else {
    Serial.println("HX711 ไม่พร้อม");
  }
  delay(200);
}

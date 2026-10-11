# ESP32 WiFi Test

โค้ดสั้นๆ ทดสอบว่า ESP32 ต่อ WiFi ได้ไหม (ไม่มี Firebase / เซนเซอร์ / รีเลย์) ใช้ดูว่าบอร์ด, สาย USB, ไฟเลี้ยง และ WiFi ปกติ

```cpp
#include <WiFi.h>

const char* WIFI_SSID     = "Ruri";
const char* WIFI_PASSWORD = "123456789";

void setup() {
  Serial.begin(115200);
  delay(1000);
  Serial.println("\n=== ESP32 WiFi Test ===");

  WiFi.mode(WIFI_STA);
  WiFi.disconnect();
  delay(100);

  // สแกนหา WiFi รอบตัว (ESP32 เห็นเฉพาะ 2.4 GHz)
  Serial.println("Scanning...");
  int n = WiFi.scanNetworks();
  for (int i = 0; i < n; i++) {
    Serial.printf("  %d: %s (%d dBm) ch%d\n", i + 1, WiFi.SSID(i).c_str(), WiFi.RSSI(i), WiFi.channel(i));
  }
  if (n == 0) Serial.println("  ไม่พบ WiFi เลย");

  Serial.printf("Connecting to \"%s\"", WIFI_SSID);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
}

void loop() {
  static unsigned long last = 0;
  if (millis() - last < 1000) return;
  last = millis();

  if (WiFi.status() == WL_CONNECTED) {
    Serial.printf("\n✅ Connected! IP=%s RSSI=%d dBm\n", WiFi.localIP().toString().c_str(), WiFi.RSSI());
  } else {
    // 1=ไม่พบ SSID, 4=เชื่อมต่อล้มเหลว (รหัสผ่านผิด), 6=หลุดการเชื่อมต่อ, 0=กำลังเชื่อมต่อ/ไม่ว่าง
    Serial.printf("... status=%d\n", WiFi.status());
  }
}
```

## วิธีอ่านผล

- **ไม่มีอะไรขึ้นเลย:** ปัญหาอยู่ที่ Port, baud (ต้อง 115200), สาย USB หรือบอร์ดที่เลือก ให้กดปุ่ม EN บนบอร์ดแล้วดูใหม่
- **ขึ้น `=== ESP32 WiFi Test ===` แต่สแกนไม่เจอ `Ruri`:** ชื่อ WiFi ผิด หรือเป็น 5 GHz (ต้องเปลี่ยนเป็น 2.4 GHz)
- **เจอ `Ruri` แต่ status=4 ตลอด:** รหัสผ่านผิด
- **ขึ้น `✅ Connected!`:** WiFi ปกติ ปัญหาอยู่ที่โค้ดหลักหรือ Firebase

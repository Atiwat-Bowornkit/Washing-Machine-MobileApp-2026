/*
 * ทดสอบบอร์ด ESP32 (LOLIN32 Lite) แบบไม่มี library / ไม่มี Firebase
 * - ไฟ LED บนบอร์ด (GPIO22) กะพริบทุก 0.5 วินาที = โปรแกรมทำงาน
 * - Serial Monitor 115200: บอกสาเหตุการรีเซ็ตล่าสุด + ข้อมูลบอร์ด ทุก 2 วินาที
 * - พิมพ์ "wifi" ใน Serial Monitor เพื่อลองต่อ WiFi (แก้ชื่อ/รหัสด้านล่าง)
 * ถอดสายอุปกรณ์อื่น (รีเลย์ / เซนเซอร์) ออกก่อนทดสอบ
 */
#include <Arduino.h>
#include <WiFi.h>
#include "esp_system.h"

const char* WIFI_SSID = "Ruri";
const char* WIFI_PASS = "";      // ใส่รหัส WiFi ถ้าจะทดสอบ WiFi

const int LED_PIN = 22;          // LED บน LOLIN32 Lite (ติดเมื่อ LOW)

const char* resetReasonText(esp_reset_reason_t r) {
  switch (r) {
    case ESP_RST_POWERON:   return "POWERON (เปิดไฟปกติ)";
    case ESP_RST_SW:        return "SOFTWARE (โปรแกรมสั่งรีเซ็ต)";
    case ESP_RST_PANIC:     return "PANIC (โปรแกรมพัง/crash)";
    case ESP_RST_INT_WDT:
    case ESP_RST_TASK_WDT:
    case ESP_RST_WDT:       return "WATCHDOG (โปรแกรมค้าง)";
    case ESP_RST_BROWNOUT:  return "BROWNOUT (ไฟตก/ไฟไม่พอ!)";
    case ESP_RST_EXT:       return "EXTERNAL (กดปุ่ม EN/RST)";
    case ESP_RST_DEEPSLEEP: return "DEEPSLEEP";
    default:                return "UNKNOWN";
  }
}

void printInfo() {
  Serial.printf("\n[%lus] alive | free heap: %u bytes | WiFi: %s\n",
                millis() / 1000, ESP.getFreeHeap(),
                WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString().c_str() : "not connected");
}

void testWiFi() {
  if (strlen(WIFI_PASS) == 0) { Serial.println("ใส่ WIFI_PASS ในโค้ดก่อน"); return; }
  Serial.printf("Connecting to %s", WIFI_SSID);
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  unsigned long t = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t < 20000) { Serial.print("."); delay(500); }
  if (WiFi.status() == WL_CONNECTED) Serial.printf("\n✅ WiFi OK: %s  RSSI %d dBm\n", WiFi.localIP().toString().c_str(), WiFi.RSSI());
  else Serial.printf("\n❌ WiFi failed (status=%d) 1=ไม่พบชื่อ/เป็น 5GHz, 4=รหัสผิด\n", WiFi.status());
}

void setup() {
  Serial.begin(115200);
  delay(1000);
  pinMode(LED_PIN, OUTPUT);
  Serial.println("\n\n===== BOARD TEST =====");
  Serial.printf("Reset reason : %s\n", resetReasonText(esp_reset_reason()));
  Serial.printf("Chip         : %s rev %d, %d cores, %d MHz\n", ESP.getChipModel(), ESP.getChipRevision(), ESP.getChipCores(), ESP.getCpuFreqMHz());
  Serial.printf("Flash size   : %u MB\n", ESP.getFlashChipSize() / (1024 * 1024));
  Serial.println("พิมพ์ 'wifi' เพื่อทดสอบ WiFi");
}

void loop() {
  static unsigned long lastBlink = 0, lastInfo = 0;
  if (millis() - lastBlink >= 500) { lastBlink = millis(); digitalWrite(LED_PIN, !digitalRead(LED_PIN)); }
  if (millis() - lastInfo >= 2000) { lastInfo = millis(); printInfo(); }
  if (Serial.available()) {
    String cmd = Serial.readStringUntil('\n'); cmd.trim();
    if (cmd == "wifi") testWiFi();
  }
}

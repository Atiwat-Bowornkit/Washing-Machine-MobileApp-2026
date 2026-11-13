/*
 * ============================================================
 *  Sakphajao Washer Controller (ESP32) — โค้ดการทำงานทั้งหมด
 * ============================================================
 *  1. รีเลย์ควบคุมเครื่องซักผ้า ตาม Washer_command จากแอป (1=เริ่ม, 2=หยุด, 3=tare load cell)
 *  2. อ่านเซนเซอร์ทุก 1 วินาที → Firebase Realtime Database (เขียนทับ)
 *       - ACS712-30A : กระแส AC RMS (A) + กำลังไฟ (W)      ← วิธีคำนวณตาม ExampleCode.ino
 *       - YF-S201    : อัตราการไหล (L/min) + ปริมาตรสะสม (L) ← วิธีนับพัลส์ตาม ExampleCode.ino
 *       - Load cell 50kg ×4 + HX711 : น้ำหนัก (kg) + มีผ้า/ไม่มีผ้า
 *  3. สรุปทุก 1 นาที → Firestore WASHER/{id}/SENSOR_HISTORY (Dashboard Admin/Owner)
 *  4. จบรอบซัก → สรุปลง USAGE_HISTORY/{Current_Usage_ID}
 *  5. ระบบคิว WASHER/{id}/QUEUE + แจ้งเตือน (Firestore NOTIFICATION + FCM push)
 *
 *  Library (Arduino IDE → Library Manager):
 *   - "Firebase Arduino Client Library for ESP8266 and ESP32" by Mobizt (Firebase_ESP_Client) v4.4.x
 *   - "HX711 Arduino Library" by Bogdan Necula
 *  ค่าลับ (WiFi / service account) อยู่ใน secrets.h → คัดลอกจาก secrets.h.example
 *
 *  Serial Monitor (115200) คำสั่งทดสอบ: status | tare | start | stop
 * ============================================================
 */
#include <Arduino.h>
#include <WiFi.h>
#include <Preferences.h>
#include <time.h>
#include <HX711.h>
#include <Firebase_ESP_Client.h>
#include "addons/TokenHelper.h"
#include "secrets.h"

// ============================================================
// 0) เปิด/ปิดฮาร์ดแวร์
// ============================================================
// false = ยังไม่ได้ติด Load cell: ไม่อ่าน HX711, ไม่ส่งค่าน้ำหนัก, ถือว่า "ไม่มีผ้า" เสมอ
//         (คิวทำงานต่อได้ทันทีหลังซักเสร็จ ไม่มีแจ้งเตือนผ้าค้าง)
// true  = ติด Load cell แล้ว (ต้อง tare ตอนไม่มีผ้า และปรับ LOADCELL_CALIBRATION)
const bool USE_LOADCELL = false;

// รีเลย์ติดเมื่อขา IN เป็น HIGH (true) หรือ LOW (false)
// โมดูลรีเลย์จีนส่วนใหญ่ (มี optocoupler) เป็น active-LOW → ถ้ารีเลย์ทำงานกลับด้าน ให้เปลี่ยนเป็น false
const bool RELAY_ACTIVE_HIGH = true;

// ============================================================
// 1) Pins
// ============================================================
const int     PIN_RELAY_POWER = 33;
const int     PIN_RELAY_START = 32;
const int     ACS712_PIN      = 34;   // ACS712 OUT ผ่านตัวแบ่งแรงดัน (ADC1, input-only)
const uint8_t FLOW_SENSOR_PIN = 27;   // YF-S201 สายสัญญาณ (ลดแรงดันให้ ≤ 3.3V)
const int     HX711_DOUT_PIN  = 16;
const int     HX711_SCK_PIN   = 17;

// ============================================================
// 2) Water Flow Sensor (YF-S201) — ตาม ExampleCode.ino
// ============================================================
float HZ_PER_LPM = 7.5;                    // F(Hz) = 7.5 × Q(L/min)
const unsigned long DEBOUNCE_US = 2000;    // ตัดพัลส์ที่ถี่ผิดปกติ (noise)
const unsigned long MAX_GAP_US  = 500000;  // ห่างเกิน 0.5 วิ = เริ่มนับชุดใหม่
const uint8_t       MIN_STREAK  = 5;       // ต้องมีพัลส์ต่อเนื่อง 5 ครั้งถึงนับว่าน้ำไหลจริง

volatile unsigned long pulseCount = 0;
volatile unsigned long lastPulseMicros = 0;
volatile uint8_t streak = 0;
portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;

// ============================================================
// 3) Current Sensor (ACS712-30A) — ตาม ExampleCode.ino
// ============================================================
const float VREF          = 3.3;
const int   ADC_MAX       = 4095;
const float DIVIDER_RATIO = 1.5;     // (R1+R2)/R2 ย้อนกลับเป็นแรงดันที่ขา OUT จริง
const float SENSITIVITY   = 0.066;   // ACS712-30A = 66 mV/A
const float AC_VOLTAGE    = 220.0;   // ใช้คำนวณกำลังไฟ P = V × I
const float CURRENT_ZERO_A = 0.3;    // ต่ำกว่านี้ถือเป็น 0 A (noise)
const uint32_t CURRENT_WINDOW_MS = 1000;  // เวลาสุ่มตัวอย่างต่อครั้ง (1 วินาที)
const float RUNNING_CURRENT_A = 0.5; // > ค่านี้ = มอเตอร์/ฮีตเตอร์ทำงาน

// ============================================================
// 4) Load cell (4 ตัว ต่อ full bridge เข้า HX711 ตัวเดียว)
// ============================================================
const float LOADCELL_CALIBRATION = 420.0f;  // หน่วยดิบต่อกรัม (ปรับด้วยของที่รู้น้ำหนัก)
const float CLOTHES_ON_KG  = 0.30f;         // ≥ ค่านี้ = มีผ้า  (ต้องตรงกับแอป: loadCellEmptyThresholdGrams)
const float CLOTHES_OFF_KG = 0.20f;         // ≤ ค่านี้ = ไม่มีผ้า (hysteresis)
const float WEIGHT_EMA_ALPHA = 0.3f;        // ค่าเฉลี่ยเคลื่อนที่
const unsigned long CLOTHES_STABLE_MS = 5000;  // สถานะต้องนิ่ง 5 วิ

// ============================================================
// 5) Timing
// ============================================================
const unsigned long SENSOR_INTERVAL_MS         = 1000;          // อ่านเซนเซอร์ + RTDB
const unsigned long HISTORY_ACTIVE_INTERVAL_MS = 60UL * 1000;   // SENSOR_HISTORY ขณะซัก/มีผ้าค้าง
const unsigned long HISTORY_IDLE_INTERVAL_MS   = 15UL * 60000;  // SENSOR_HISTORY ตอนเครื่องว่าง
const unsigned long POLL_INTERVAL_MS           = 3000;          // อ่าน WASHER (ถ้าหลายเครื่องแนะนำ 5000–10000)
const unsigned long HEARTBEAT_INTERVAL_MS      = 30000;         // Washer_last_seen (แอปถือว่า offline ที่ 2 นาที)
const unsigned long QUEUE_TICK_MS              = 5000;          // ตรวจคิว (เมื่อมีคิว)
const unsigned long QUEUE_RESYNC_MS            = 120000;        // ตรวจ Queue_count ให้ตรงกับเอกสารจริง
const long          QUEUE_TURN_SECONDS         = 10 * 60;       // เวลาเข้าใช้งานเมื่อถึงคิว
// ผ้าค้างนานเกินนี้ → เริ่มนับ 10 นาทีให้คิวแรกอยู่ดี (กันคิวค้างตลอดไป) — ตั้ง 0 เพื่อปิด
const unsigned long CLOTHES_WAIT_TIMEOUT_MS    = 15UL * 60000;
const unsigned long OWNER_CACHE_MS             = 60UL * 60000;  // โหลดรายชื่อเจ้าของหอใหม่ทุก 1 ชม.
const long          FINISH_GRACE_SECONDS       = 10;            // ให้แอปปิดรอบก่อน แล้ว ESP32 ค่อยปิดให้
const unsigned long WIFI_TIMEOUT_MS            = 20000;
const unsigned long NTP_TIMEOUT_MS             = 15000;

const int MAX_QUEUE  = 5;
const int MAX_OWNERS = 5;

// ============================================================
// Globals
// ============================================================
const String WASHER_ID   = WASHER_DOC_ID;
const String WASHER_PATH = "WASHER/" + WASHER_ID;
const String QUEUE_PATH  = WASHER_PATH + "/QUEUE";

FirebaseData fbdo;     // Firestore + FCM
FirebaseData fbRtdb;   // Realtime Database (แยก session)
FirebaseAuth auth;
FirebaseConfig config;
Preferences prefs;
HX711 scale;

// ---- sensor values ----
float currentA = 0, powerW = 0, flowLpm = 0;
float weightKg = 0;
bool  weightInit = false, scaleOk = false;
bool  clothesRaw = false, clothesStable = false;
unsigned long clothesRawChangedAt = 0;
float cycleWaterL = 0;           // = water_flow/total_volume_L (reset ตอนเริ่มรอบ)
unsigned long lastFlowMs = 0;

struct Stats {
  double sumA = 0; float peakA = 0; uint32_t n = 0; float waterL = 0; double energyWh = 0;
  void reset() { sumA = 0; peakA = 0; n = 0; waterL = 0; energyWh = 0; }
  void add(float a, float liters, float wh) {
    sumA += a; if (a > peakA) peakA = a; n++; waterL += liters; energyWh += wh;
  }
  float avg() const { return n ? (float)(sumA / n) : 0; }
};
Stats periodStats;   // → SENSOR_HISTORY
Stats cycleStats;    // → USAGE_HISTORY

// ---- washer / cycle ----
bool   firstPoll = true;
bool   machineBusy = false;
String cycleUserId = "", cycleUsageId = "";
float  weightBeforeKg = 0;
String washerName = "เครื่องซักผ้า";
String dormitoryId = "";
int    queueCount = 0;
bool   clothesDetectedRemote = false;

// ---- post-wash / queue ----
bool   postWash = false;          // ซักเสร็จ กำลังรอดูผ้าค้าง
unsigned long postWashStartedMs = 0;
bool   clothesNotified = false;
String previousUserId = "";       // เจ้าของผ้ารอบล่าสุด

String ownerIds[MAX_OWNERS];
int    ownerCount = 0;
unsigned long ownersFetchedMs = 0;
bool   ownersLoaded = false;

unsigned long lastSensorMs = 0, lastHistoryMs = 0, lastPollMs = 0, lastHeartbeatMs = 0;
unsigned long lastQueueTickMs = 0, lastQueueResyncMs = 0;

// QUEUE.Queue_status (number) — ต้องตรงกับ AppConstants.queueWaiting/... ในแอป
const int QUEUE_WAITING = 0;
const int QUEUE_ACTIVE = 1;
const int QUEUE_EXPIRED = 2;
const int QUEUE_CANCELLED = 3;

struct QueueEntry { String id; String userId; int status; time_t expiresAt; int position; };

// ============================================================
// Time helpers (configTime(0,0) → UTC)
// ============================================================
bool timeSynced() { return time(nullptr) > 1700000000; }

String isoTime(time_t t) {
  struct tm tmv; gmtime_r(&t, &tmv);
  char buf[25]; strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%SZ", &tmv);
  return String(buf);
}
String nowIso() { return isoTime(time(nullptr)); }

time_t parseIso(const String &s) {          // "2026-11-11T05:00:00.123Z" → time_t
  if (s.length() < 19) return 0;
  struct tm tmv = {};
  if (!strptime(s.c_str(), "%Y-%m-%dT%H:%M:%S", &tmv)) return 0;
  return mktime(&tmv);
}

float round3(float v) { return roundf(v * 1000.0f) / 1000.0f; }

// ============================================================
// Relays
// ============================================================
// กดปุ่มเครื่องซักผ้าผ่านรีเลย์ (ติด ms มิลลิวินาที แล้วปล่อย)
void relayOff(int pin) { digitalWrite(pin, RELAY_ACTIVE_HIGH ? LOW : HIGH); }
void pressRelay(int pin, int ms = 600) {
  digitalWrite(pin, RELAY_ACTIVE_HIGH ? HIGH : LOW);
  delay(ms);
  relayOff(pin);
}

void performStartSequence() {
  Serial.println(">>> [Action] Power ON");
  pressRelay(PIN_RELAY_POWER);
  delay(1500);
  Serial.println(">>> [Action] Start Cycle");
  pressRelay(PIN_RELAY_START);
}

void performStopSequence() {
  Serial.println(">>> [Action] Stop / Power OFF");
  pressRelay(PIN_RELAY_START);
  delay(1000);
  pressRelay(PIN_RELAY_POWER);
}

// ============================================================
// Sensor: Water flow (ตาม ExampleCode.ino)
// ============================================================
void IRAM_ATTR countPulse() {
  unsigned long now = micros();
  unsigned long gap = now - lastPulseMicros;
  if (gap < DEBOUNCE_US) return;

  portENTER_CRITICAL_ISR(&mux);
  lastPulseMicros = now;
  if (gap > MAX_GAP_US) {
    streak = 1;
  } else if (streak < MIN_STREAK) {
    streak++;
    if (streak == MIN_STREAK) pulseCount += MIN_STREAK;
  } else {
    pulseCount++;
  }
  portEXIT_CRITICAL_ISR(&mux);
}

// อ่านพัลส์ที่สะสมตั้งแต่ครั้งก่อน → อัตราการไหล + ปริมาตร (ลิตร) ในช่วงนั้น
float readFlow(float &litersOut, float &elapsedOut) {
  unsigned long now = millis();
  float elapsed = lastFlowMs ? (now - lastFlowMs) / 1000.0f : 1.0f;
  lastFlowMs = now;
  elapsedOut = elapsed;

  portENTER_CRITICAL(&mux);
  unsigned long pulses = pulseCount;
  pulseCount = 0;
  portEXIT_CRITICAL(&mux);

  if (elapsed <= 0) { litersOut = 0; return 0; }
  float freqHz = pulses / elapsed;
  float lpm = freqHz / HZ_PER_LPM;
  litersOut = lpm * elapsed / 60.0f;
  return lpm;
}

// ============================================================
// Sensor: AC current RMS (ตาม ExampleCode.ino) — ใช้เวลา 1 วินาที
// ============================================================
float getAC_CurrentRMS() {
  uint32_t start_time = millis();
  uint64_t sumSquare = 0, sum = 0;
  uint32_t sampleCount = 0;

  while ((millis() - start_time) < CURRENT_WINDOW_MS) {
    int rawValue = analogRead(ACS712_PIN);
    sum += rawValue;
    sumSquare += (uint64_t)rawValue * rawValue;
    sampleCount++;
  }
  if (sampleCount == 0) return 0;

  float mean = (float)sum / sampleCount;
  float meanSquare = (float)sumSquare / sampleCount;
  float variance = meanSquare - (mean * mean);
  if (variance < 0) variance = 0;

  float rmsADC = sqrt(variance);
  float rmsVoltageESP = (rmsADC / (float)ADC_MAX) * VREF;
  float rmsVoltageSensor = rmsVoltageESP * DIVIDER_RATIO;
  float I_rms = rmsVoltageSensor / SENSITIVITY;
  if (I_rms < CURRENT_ZERO_A) I_rms = 0.0;
  return I_rms;
}

// ============================================================
// Sensor: Load cell
// ============================================================
void tareScale() {
  if (!USE_LOADCELL) { Serial.println("ℹ️ Load cell disabled (USE_LOADCELL = false)"); return; }
  if (!scale.wait_ready_timeout(1000)) { Serial.println("⚠️ HX711 not ready - tare skipped"); return; }
  scale.tare(10);
  prefs.begin("washer", false);
  prefs.putLong("hxOffset", scale.get_offset());
  prefs.end();
  weightKg = 0; weightInit = false;
  Serial.printf("✅ Scale tared (offset=%ld)\n", scale.get_offset());
}

void setupScale() {
  if (!USE_LOADCELL) { Serial.println("ℹ️ Load cell disabled → skip HX711"); return; }
  scale.begin(HX711_DOUT_PIN, HX711_SCK_PIN);
  scale.set_scale(LOADCELL_CALIBRATION);
  prefs.begin("washer", true);
  bool hasOffset = prefs.isKey("hxOffset");
  long offset = prefs.getLong("hxOffset", 0);
  prefs.end();
  if (hasOffset) {
    scale.set_offset(offset);           // ใช้ค่า tare เดิม → บูตตอนมีผ้าก็ไม่เพี้ยน
    Serial.printf("HX711 offset restored: %ld\n", offset);
  } else {
    tareScale();                        // ครั้งแรก: ต้องไม่มีผ้าในเครื่อง
  }
}

void updateWeight() {                   // ไม่บล็อก — เรียกทุกรอบ loop
  if (!USE_LOADCELL) return;
  if (!scale.is_ready()) return;
  float kg = scale.get_units(1) / 1000.0f;
  if (kg < 0) kg = 0;
  scaleOk = true;
  weightKg = weightInit ? (WEIGHT_EMA_ALPHA * kg + (1 - WEIGHT_EMA_ALPHA) * weightKg) : kg;
  weightInit = true;

  bool raw = clothesRaw;
  if (!clothesRaw && weightKg >= CLOTHES_ON_KG) raw = true;
  else if (clothesRaw && weightKg <= CLOTHES_OFF_KG) raw = false;
  if (raw != clothesRaw) { clothesRaw = raw; clothesRawChangedAt = millis(); }
  if (clothesStable != clothesRaw && millis() - clothesRawChangedAt >= CLOTHES_STABLE_MS) {
    clothesStable = clothesRaw;
    Serial.printf("👕 Clothes %s (%.2f kg)\n", clothesStable ? "DETECTED" : "REMOVED", weightKg);
  }
}

// ============================================================
// Sensor tick → Realtime Database
// ============================================================
void publishRealtime() {
  String ts = nowIso();
  FirebaseJson j;
  j.set("current/value_A", round3(currentA));
  j.set("current/power_W", round3(powerW));
  j.set("current/is_running", currentA >= RUNNING_CURRENT_A);
  j.set("current/updated_at", ts);
  j.set("water_flow/flow_rate_Lpm", round3(flowLpm));
  j.set("water_flow/total_volume_L", round3(cycleWaterL));
  j.set("water_flow/updated_at", ts);
  if (USE_LOADCELL) {   // ไม่มี load cell → ไม่ส่ง node นี้ (แอปจะแสดงว่า "ยังไม่ได้ติดตั้ง")
    j.set("load_cell/weight_kg", round3(weightKg));
    j.set("load_cell/has_clothes", clothesStable);
    j.set("load_cell/updated_at", ts);
  }
  String path = "washers/" + WASHER_ID;
  Firebase.RTDB.updateNodeSilentAsync(&fbRtdb, path.c_str(), &j);   // ไม่รอ response
}

void sensorTick() {
  lastSensorMs = millis();

  currentA = getAC_CurrentRMS();          // ใช้เวลา ~1 วินาที (พัลส์น้ำนับขนานด้วย interrupt)
  powerW = AC_VOLTAGE * currentA;

  float liters = 0, seconds = 0;
  flowLpm = readFlow(liters, seconds);     // seconds = เวลาจริงตั้งแต่ครั้งก่อน

  float wh = powerW * seconds / 3600.0f;   // พลังงานในช่วงนี้ (Wh)

  periodStats.add(currentA, liters, wh);
  if (machineBusy) { cycleStats.add(currentA, liters, wh); cycleWaterL += liters; }

  if (Firebase.ready()) publishRealtime();
}

// ============================================================
// Firestore helpers
// ============================================================
String jsonString(FirebaseJson &json, const String &path) {
  FirebaseJsonData d; json.get(d, path);
  return d.success ? d.stringValue : String("");
}

int jsonNumber(FirebaseJson &json, const String &field, int def) {
  FirebaseJsonData d;
  json.get(d, field + "/integerValue");
  if (d.success) return d.stringValue.toInt();
  json.get(d, field + "/doubleValue");
  if (d.success) return (int)d.stringValue.toFloat();
  return def;
}

bool jsonBool(FirebaseJson &json, const String &field) {
  FirebaseJsonData d; json.get(d, field + "/booleanValue");
  return d.success && d.boolValue;
}

bool patchDoc(const String &path, FirebaseJson &content, const String &mask) {
  if (Firebase.Firestore.patchDocument(&fbdo, FIREBASE_PROJECT_ID, "", path.c_str(), content.raw(), mask.c_str())) return true;
  Serial.println("❌ patch " + path + ": " + fbdo.errorReason());
  return false;
}

void historyTick() {
  bool active = machineBusy || postWash || clothesStable;
  unsigned long interval = active ? HISTORY_ACTIVE_INTERVAL_MS : HISTORY_IDLE_INTERVAL_MS;
  if (lastHistoryMs && millis() - lastHistoryMs < interval) return;
  lastHistoryMs = millis();
  if (periodStats.n == 0) return;

  FirebaseJson d;
  d.set("fields/recorded_at/timestampValue", nowIso());
  d.set("fields/avg_current_A/doubleValue", round3(periodStats.avg()));
  d.set("fields/peak_current_A/doubleValue", round3(periodStats.peakA));
  d.set("fields/energy_Wh/doubleValue", round3((float)periodStats.energyWh));
  d.set("fields/water_volume_L/doubleValue", round3(periodStats.waterL));
  if (USE_LOADCELL) {
    d.set("fields/weight_kg/doubleValue", round3(weightKg));
    d.set("fields/has_clothes/booleanValue", clothesStable);
  }
  d.set("fields/is_running/booleanValue", machineBusy);
  if (dormitoryId.length()) d.set("fields/Dormitory_ID/stringValue", dormitoryId);

  String col = WASHER_PATH + "/SENSOR_HISTORY";
  if (Firebase.Firestore.createDocument(&fbdo, FIREBASE_PROJECT_ID, "", col.c_str(), d.raw())) {
    Serial.printf("📈 SENSOR_HISTORY avg=%.2fA peak=%.2fA %.1fWh water=%.2fL w=%.2fkg\n",
                  periodStats.avg(), periodStats.peakA, periodStats.energyWh, periodStats.waterL, weightKg);
    periodStats.reset();
  } else {
    Serial.println("❌ SENSOR_HISTORY: " + fbdo.errorReason());
  }
}

// ============================================================
// Notifications (Firestore NOTIFICATION + FCM HTTP v1)
// ============================================================
String getFcmToken(const String &collection, const String &id) {
  String path = collection + "/" + id;
  if (!Firebase.Firestore.getDocument(&fbdo, FIREBASE_PROJECT_ID, "", path.c_str(), "FCM_token")) return "";
  FirebaseJson json; json.setJsonData(fbdo.payload());
  return jsonString(json, "fields/FCM_token/stringValue");
}

void sendPush(const String &token, const String &title, const String &body, const String &type) {
  if (token.length() < 10) return;
  FCM_HTTPv1_JSON_Message msg;
  msg.token = token;
  msg.notification.title = title;
  msg.notification.body = body;
  FirebaseJson data;
  data.add("type", type);
  data.add("Washer_ID", WASHER_ID);
  msg.data = data.raw();
  if (Firebase.FCM.send(&fbdo, &msg)) Serial.println("📲 Push: " + title);
  else Serial.println("❌ FCM: " + fbdo.errorReason());
}

void notifyTarget(const String &collection, const String &id, const String &title,
                  const String &body, const String &type) {
  if (id.length() == 0) return;
  FirebaseJson d;
  d.set("fields/title/stringValue", title);
  d.set("fields/subtitle/stringValue", body);
  d.set("fields/type/stringValue", type);
  d.set("fields/is_unread/booleanValue", true);
  d.set("fields/created_at/timestampValue", nowIso());
  d.set("fields/Washer_ID/stringValue", WASHER_ID);
  if (dormitoryId.length()) d.set("fields/Dormitory_ID/stringValue", dormitoryId);
  String col = collection + "/" + id + "/NOTIFICATION";
  if (!Firebase.Firestore.createDocument(&fbdo, FIREBASE_PROJECT_ID, "", col.c_str(), d.raw())) {
    Serial.println("❌ NOTIFICATION: " + fbdo.errorReason());
  }
  sendPush(getFcmToken(collection, id), title, body, type);
}

void notifyUser(const String &uid, const String &title, const String &body, const String &type) {
  notifyTarget("USER", uid, title, body, type);
}

void refreshOwners() {          // OWNER_SHIP where Dormitory_ID == dormitoryId
  if (dormitoryId.length() == 0) return;
  if (ownersLoaded && millis() - ownersFetchedMs < OWNER_CACHE_MS) return;
  FirebaseJson query;
  query.set("select/fields/[0]/fieldPath", "Owner_ID");
  query.set("from/collectionId", "OWNER_SHIP");
  query.set("from/allDescendants", false);
  query.set("where/fieldFilter/field/fieldPath", "Dormitory_ID");
  query.set("where/fieldFilter/op", "EQUAL");
  query.set("where/fieldFilter/value/stringValue", dormitoryId);
  if (!Firebase.Firestore.runQuery(&fbdo, FIREBASE_PROJECT_ID, "", "/", &query)) {
    Serial.println("❌ OWNER_SHIP query: " + fbdo.errorReason());
    return;
  }
  FirebaseJsonArray arr;
  arr.setJsonArrayData(fbdo.payload());
  ownerCount = 0;
  for (size_t i = 0; i < arr.size() && ownerCount < MAX_OWNERS; i++) {
    FirebaseJsonData d;
    arr.get(d, "[" + String(i) + "]/document/fields/Owner_ID/stringValue");
    if (d.success && d.stringValue.length()) ownerIds[ownerCount++] = d.stringValue;
  }
  ownersLoaded = true;
  ownersFetchedMs = millis();
  Serial.printf("👤 Dorm owners: %d\n", ownerCount);
}

void notifyOwners(const String &title, const String &body, const String &type) {
  refreshOwners();
  for (int i = 0; i < ownerCount; i++) notifyTarget("OWNER", ownerIds[i], title, body, type);
}

void setClothesDetected(bool value) {
  FirebaseJson d;
  d.set("fields/Clothes_detected/booleanValue", value);
  if (patchDoc(WASHER_PATH, d, "Clothes_detected")) clothesDetectedRemote = value;
}

void setQueueCount(int count) {
  FirebaseJson d;
  d.set("fields/Queue_count/integerValue", String(count));
  if (patchDoc(WASHER_PATH, d, "Queue_count")) queueCount = count;
}

// ============================================================
// Queue
// ============================================================
int listQueue(QueueEntry *out, int maxEntries) {   // เรียงตาม Queue_created_at, -1 = error
  if (!Firebase.Firestore.listDocuments(&fbdo, FIREBASE_PROJECT_ID, "", QUEUE_PATH.c_str(), 10, "",
                                        "Queue_created_at",
                                        "Queue_User_ID,Queue_status,Queue_expires_at,Queue_position", false)) {
    Serial.println("❌ list QUEUE: " + fbdo.errorReason());
    return -1;
  }
  FirebaseJson json; json.setJsonData(fbdo.payload());
  int n = 0;
  for (int i = 0; i < maxEntries; i++) {
    String base = "documents/[" + String(i) + "]";
    String name = jsonString(json, base + "/name");
    if (name.length() == 0) break;
    QueueEntry &e = out[n++];
    e.id = name.substring(name.lastIndexOf('/') + 1);
    e.userId = jsonString(json, base + "/fields/Queue_User_ID/stringValue");
    e.status = jsonNumber(json, base + "/fields/Queue_status", -1);
    if (e.status < 0) {   // ข้อมูลเก่าที่ยังเป็น string
      String s = jsonString(json, base + "/fields/Queue_status/stringValue");
      e.status = s == "active" ? QUEUE_ACTIVE : s == "expired" ? QUEUE_EXPIRED : s == "cancelled" ? QUEUE_CANCELLED : QUEUE_WAITING;
    }
    e.expiresAt = parseIso(jsonString(json, base + "/fields/Queue_expires_at/timestampValue"));
    e.position = jsonNumber(json, base + "/fields/Queue_position", 0);
  }
  return n;
}

void syncQueueMeta(QueueEntry *q, int n) {          // เรียง Queue_position + Queue_count ให้ถูก
  for (int i = 0; i < n; i++) {
    if (q[i].position == i + 1) continue;
    FirebaseJson d;
    d.set("fields/Queue_position/integerValue", String(i + 1));
    patchDoc(QUEUE_PATH + "/" + q[i].id, d, "Queue_position");
    q[i].position = i + 1;
  }
  if (n != queueCount) setQueueCount(n);
}

void activateTurn(QueueEntry &e) {                  // waiting → active + เริ่มนับ 10 นาที
  time_t now = time(nullptr);
  FirebaseJson d;
  d.set("fields/Queue_status/integerValue", String(QUEUE_ACTIVE));
  d.set("fields/Queue_turn_started_at/timestampValue", isoTime(now));
  d.set("fields/Queue_expires_at/timestampValue", isoTime(now + QUEUE_TURN_SECONDS));
  if (!patchDoc(QUEUE_PATH + "/" + e.id, d, "Queue_status,Queue_turn_started_at,Queue_expires_at")) return;
  Serial.println("⏱️ Queue turn: " + e.userId);

  String body = washerName + " ว่างแล้ว กรุณาเริ่มซักภายใน 10 นาที มิฉะนั้นคิวจะถูกยกเลิก";
  if (clothesStable) body += " (ยังมีผ้าของผู้ใช้ก่อนหน้าอยู่ในเครื่อง แต่คุณเริ่มซักได้ตามปกติ)";
  notifyUser(e.userId, "ถึงคิวของคุณแล้ว!", body, "queue");
}

void expireTurn(QueueEntry *q, int &n) {            // หมดเวลา → ลบคิว → คิวถัดไปขึ้นแทน
  QueueEntry e = q[0];
  if (!Firebase.Firestore.deleteDocument(&fbdo, FIREBASE_PROJECT_ID, "", (QUEUE_PATH + "/" + e.id).c_str())) {
    Serial.println("❌ delete queue: " + fbdo.errorReason());
    return;
  }
  Serial.println("⌛ Queue expired: " + e.userId);
  for (int i = 1; i < n; i++) q[i - 1] = q[i];
  n--;
  syncQueueMeta(q, n);
  notifyUser(e.userId, "คิวของคุณถูกยกเลิก",
             "คุณไม่ได้เริ่มใช้งาน " + washerName + " ภายใน 10 นาที ระบบจึงยกเลิกคิวและให้คิวถัดไปใช้งานแทน",
             "queue");
}

void queueTick() {
  if (machineBusy || postWash) return;
  bool due = queueCount > 0 ? (millis() - lastQueueTickMs >= QUEUE_TICK_MS)
                            : (millis() - lastQueueResyncMs >= QUEUE_RESYNC_MS);
  if (!due) return;
  lastQueueTickMs = lastQueueResyncMs = millis();

  QueueEntry q[MAX_QUEUE + 3];
  int n = listQueue(q, MAX_QUEUE + 3);
  if (n < 0) return;
  syncQueueMeta(q, n);
  if (n == 0) return;

  if (q[0].status == QUEUE_ACTIVE) {
    if (q[0].expiresAt > 0 && time(nullptr) > q[0].expiresAt) expireTurn(q, n);
  } else {
    activateTurn(q[0]);   // 0 (waiting) → 1 (active)
  }
}

// ============================================================
// Wash cycle lifecycle
// ============================================================
void onCycleStarted(const String &userId, const String &usageId) {
  machineBusy = true;
  cycleUserId = userId;
  cycleUsageId = usageId;
  weightBeforeKg = weightKg;
  cycleStats.reset();
  cycleWaterL = 0;
  postWash = false;
  clothesNotified = false;
  if (clothesDetectedRemote) setClothesDetected(false);
  Serial.printf("▶️ Cycle started by %s (%.2f kg)\n", userId.c_str(), weightBeforeKg);
}

void writeUsageSummary() {
  if (cycleUsageId.length() == 0) return;
  FirebaseJson d;
  d.set("fields/total_water_L/doubleValue", round3(cycleWaterL));
  d.set("fields/avg_current_A/doubleValue", round3(cycleStats.avg()));
  d.set("fields/peak_current_A/doubleValue", round3(cycleStats.peakA));
  d.set("fields/energy_Wh/doubleValue", round3((float)cycleStats.energyWh));
  String mask = "total_water_L,avg_current_A,peak_current_A,energy_Wh,updated_at";
  if (USE_LOADCELL) {
    d.set("fields/weight_before_kg/doubleValue", round3(weightBeforeKg));
    d.set("fields/weight_after_kg/doubleValue", round3(weightKg));
    mask += ",weight_before_kg,weight_after_kg";
  }
  d.set("fields/updated_at/timestampValue", nowIso());
  if (patchDoc("USAGE_HISTORY/" + cycleUsageId, d, mask)) {
    Serial.printf("🧾 Usage: water=%.2fL avg=%.2fA peak=%.2fA %.1fWh\n",
                  cycleWaterL, cycleStats.avg(), cycleStats.peakA, cycleStats.energyWh);
  }
}

void onCycleEnded() {
  machineBusy = false;
  writeUsageSummary();
  previousUserId = cycleUserId;
  cycleUserId = ""; cycleUsageId = "";
  postWash = true;
  postWashStartedMs = millis();
  clothesNotified = false;
  Serial.println("⏹️ Cycle ended → checking load cell");
}

void finishCycleOnFirestore() {       // แอปไม่ได้ปิดรอบให้ → ESP32 ปิดเองเมื่อถึงเวลา
  FirebaseJson d;
  d.set("fields/Washer_status/stringValue", "ready");
  d.set("fields/Washer_command/integerValue", "0");
  // ฟิลด์ใน mask ที่ไม่มีใน data จะถูกลบ
  if (patchDoc(WASHER_PATH, d, "Washer_status,Washer_command,Washer_finish_time,Current_User_ID,Current_Usage_ID")) {
    Serial.println("✅ Finish time reached → ready");
    notifyUser(cycleUserId, "การซักผ้าเสร็จสิ้น",
               washerName + " ทำงานเสร็จสิ้นแล้ว กรุณารับผ้าของท่านที่เครื่อง", "wash");
  }
}

void notifyClothesLeft() {
  String kg = String(weightKg, 1);
  notifyUser(previousUserId, "กรุณานำผ้าออกจากเครื่อง",
             washerName + " ซักเสร็จแล้ว แต่ยังมีผ้าค้างอยู่ประมาณ " + kg +
             " กก. กรุณานำผ้าออกเพื่อให้ผู้ใช้คิวถัดไปใช้งาน", "clothes_left");
  notifyOwners("มีผ้าค้างในเครื่องซักผ้า",
               washerName + " ซักเสร็จแล้วแต่ผู้ใช้ยังไม่นำผ้าออก (ประมาณ " + kg + " กก.)", "clothes_left");

  QueueEntry q[MAX_QUEUE + 3];
  int n = listQueue(q, MAX_QUEUE + 3);
  if (n > 0) {
    notifyUser(q[0].userId, "ผ้าของผู้ใช้ก่อนหน้ายังอยู่ในเครื่อง",
               washerName + " ซักเสร็จแล้วแต่ยังมีผ้าของผู้ใช้ก่อนหน้า ระบบแจ้งเจ้าของผ้าแล้ว "
               "คุณยังสามารถเริ่มซักตามคิวได้ตามปกติ", "clothes_left");
  }
}

void postWashTick() {
  if (machineBusy) return;
  bool hasClothes = scaleOk && clothesStable;   // HX711 เสีย → ถือว่าไม่มีผ้า (ไม่ให้คิวค้าง)

  if (!postWash) {
    if (clothesDetectedRemote && !hasClothes) setClothesDetected(false);
    return;
  }
  if (hasClothes) {
    if (!clothesNotified) {
      setClothesDetected(true);
      notifyClothesLeft();
      clothesNotified = true;
    }
    if (CLOTHES_WAIT_TIMEOUT_MS > 0 && millis() - postWashStartedMs > CLOTHES_WAIT_TIMEOUT_MS) {
      Serial.println("⚠️ Clothes still inside after timeout → queue continues");
      postWash = false;
    }
  } else {
    postWash = false;   // เอาผ้าออกแล้ว → queueTick เริ่มนับ 10 นาทีให้คิวแรก
    if (clothesDetectedRemote) setClothesDetected(false);
    Serial.println("✅ Drum empty → queue may proceed");
  }
}

// ============================================================
// Poll WASHER document (คำสั่ง + สถานะ)
// ============================================================
void pollWasher() {
  if (!Firebase.Firestore.getDocument(&fbdo, FIREBASE_PROJECT_ID, "", WASHER_PATH.c_str(),
        "Washer_command,Washer_status,Washer_finish_time,Current_User_ID,Current_Usage_ID,"
        "Dormitory_ID,Washer_name,Queue_count,Clothes_detected")) {
    Serial.println("❌ get WASHER: " + fbdo.errorReason());
    return;
  }
  FirebaseJson json; json.setJsonData(fbdo.payload());
  int command = jsonNumber(json, "fields/Washer_command", 0);
  String status = jsonString(json, "fields/Washer_status/stringValue");
  time_t finishAt = parseIso(jsonString(json, "fields/Washer_finish_time/timestampValue"));
  String currentUser = jsonString(json, "fields/Current_User_ID/stringValue");
  String usageId = jsonString(json, "fields/Current_Usage_ID/stringValue");
  String name = jsonString(json, "fields/Washer_name/stringValue");
  String dorm = jsonString(json, "fields/Dormitory_ID/stringValue");
  if (name.length()) washerName = name;
  if (dorm.length() && dorm != dormitoryId) { dormitoryId = dorm; ownersLoaded = false; }
  queueCount = jsonNumber(json, "fields/Queue_count", 0);
  clothesDetectedRemote = jsonBool(json, "fields/Clothes_detected");

  // ---------- คำสั่งจากแอป ----------
  if (command == 1 && status == "busy") {
    Serial.println("🔔 [Command] Start");
    FirebaseJson d; d.set("fields/Washer_command/integerValue", "0");
    if (patchDoc(WASHER_PATH, d, "Washer_command")) performStartSequence();
  } else if (command == 2) {
    Serial.println("🔔 [Command] Stop/Finish");
    FirebaseJson d;
    d.set("fields/Washer_command/integerValue", "0");
    d.set("fields/Washer_status/stringValue", "ready");
    if (patchDoc(WASHER_PATH, d, "Washer_command,Washer_status")) {
      performStopSequence();
      status = "ready";
    }
  } else if (command == 3) {
    Serial.println("🔔 [Command] Tare load cell");
    tareScale();
    FirebaseJson d; d.set("fields/Washer_command/integerValue", "0");
    patchDoc(WASHER_PATH, d, "Washer_command");
  }

  // ---------- สถานะรอบซัก ----------
  bool busy = status == "busy";
  if (firstPoll) {
    firstPoll = false;
    if (!busy && clothesDetectedRemote) {          // รีบูตระหว่างรอคนเอาผ้าออก
      postWash = true; clothesNotified = true; postWashStartedMs = millis();
    }
  }
  if (busy && !machineBusy) onCycleStarted(currentUser, usageId);
  if (busy) {
    if (currentUser.length()) cycleUserId = currentUser;
    if (usageId.length()) cycleUsageId = usageId;
    if (finishAt > 0 && time(nullptr) > finishAt + FINISH_GRACE_SECONDS) {
      finishCycleOnFirestore();
      busy = false;
    }
  }
  if (!busy && machineBusy) onCycleEnded();
}

void heartbeat() {
  if (lastHeartbeatMs && millis() - lastHeartbeatMs < HEARTBEAT_INTERVAL_MS) return;
  FirebaseJson d;
  d.set("fields/Washer_last_seen/timestampValue", nowIso());
  if (patchDoc(WASHER_PATH, d, "Washer_last_seen")) lastHeartbeatMs = millis();
}

// ============================================================
// Serial commands (ทดสอบ)
// ============================================================
void handleSerial() {
  if (Serial.available() <= 0) return;
  String cmd = Serial.readStringUntil('\n');
  cmd.trim(); cmd.toLowerCase();
  if (cmd == "status") {
    Serial.printf("I: %.3f A | P: %.1f W | Flow: %.2f L/min | Cycle water: %.2f L\n",
                  currentA, powerW, flowLpm, cycleWaterL);
    if (USE_LOADCELL) Serial.printf("Weight: %.2f kg | Clothes: %s\n", weightKg, clothesStable ? "YES" : "no");
    else Serial.println("Load cell: disabled");
    Serial.printf("Busy: %d | PostWash: %d | Queue: %d | WiFi: %d | Firebase: %d\n",
                  machineBusy, postWash, queueCount, WiFi.status() == WL_CONNECTED, Firebase.ready());
  } else if (cmd == "tare") {
    tareScale();
  } else if (cmd == "start") {
    performStartSequence();      // ทดสอบรีเลย์เท่านั้น (ไม่เปลี่ยนสถานะใน Firestore)
  } else if (cmd == "stop") {
    performStopSequence();
  } else if (cmd == "r1") {
    Serial.println("Relay POWER (GPIO33) 1s"); pressRelay(PIN_RELAY_POWER, 1000);
  } else if (cmd == "r2") {
    Serial.println("Relay START (GPIO32) 1s"); pressRelay(PIN_RELAY_START, 1000);
  } else if (cmd.length()) {
    Serial.println("Commands: status | tare | start | stop | r1 | r2");
  }
}

// ============================================================
// Setup / Loop
// ============================================================
void connectWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to WiFi");
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < WIFI_TIMEOUT_MS) { Serial.print("."); delay(500); }
  if (WiFi.status() == WL_CONNECTED) Serial.println("\n✅ WiFi: " + WiFi.localIP().toString());
  else Serial.printf("\n⚠️ WiFi timeout (status=%d) - retrying in background\n", WiFi.status());
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\n=== Sakphajao Washer ESP32 ===");

  // ตั้งสถานะ "ปล่อย" ก่อนเปิดขาเป็น OUTPUT กันรีเลย์กระตุกตอนบูต
  relayOff(PIN_RELAY_POWER);
  relayOff(PIN_RELAY_START);
  pinMode(PIN_RELAY_POWER, OUTPUT);
  pinMode(PIN_RELAY_START, OUTPUT);
  relayOff(PIN_RELAY_POWER);
  relayOff(PIN_RELAY_START);

  analogSetPinAttenuation(ACS712_PIN, ADC_11db);                                   // Current
  pinMode(FLOW_SENSOR_PIN, INPUT);                                                 // Flow
  attachInterrupt(digitalPinToInterrupt(FLOW_SENSOR_PIN), countPulse, FALLING);
  setupScale();                                                                    // Load cell

  connectWiFi();

  configTime(0, 0, "pool.ntp.org", "time.nist.gov");
  unsigned long ntpStart = millis();
  while (!timeSynced() && millis() - ntpStart < NTP_TIMEOUT_MS) delay(200);
  if (!timeSynced()) Serial.println("⚠️ NTP not synced yet");

  config.service_account.data.client_email = FIREBASE_CLIENT_EMAIL;
  config.service_account.data.project_id = FIREBASE_PROJECT_ID;
  config.service_account.data.private_key = FIREBASE_PRIVATE_KEY;
  config.database_url = FIREBASE_DATABASE_URL;
  config.token_status_callback = tokenStatusCallback;

  fbdo.setResponseSize(8192);     // list QUEUE / runQuery ต้องการ buffer ใหญ่
  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);

  lastFlowMs = millis();
  Serial.println("Commands: status | tare | start | stop | r1 | r2");
}

void loop() {
  handleSerial();
  updateWeight();

  static unsigned long ntpRetryMs = 0;
  if (!timeSynced()) {               // ยังไม่มีเวลาที่ถูกต้อง → ยังไม่ส่งข้อมูล
    if (WiFi.status() == WL_CONNECTED && millis() - ntpRetryMs > 10000) {
      ntpRetryMs = millis();
      configTime(0, 0, "pool.ntp.org", "time.nist.gov");
    }
    return;
  }

  if (millis() - lastSensorMs >= SENSOR_INTERVAL_MS) sensorTick();
  if (!Firebase.ready()) return;

  if (lastPollMs == 0 || millis() - lastPollMs >= POLL_INTERVAL_MS) {
    lastPollMs = millis();
    pollWasher();
  }
  heartbeat();
  postWashTick();
  queueTick();
  historyTick();
}

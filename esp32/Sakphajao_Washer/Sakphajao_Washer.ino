/*
 * Sakphajao Washer Controller (ESP32)
 * ------------------------------------------------------------
 * - ควบคุมรีเลย์เปิด/สั่งเริ่มเครื่องซักผ้าตาม Washer_command (เหมือนเดิม)
 * - อ่านเซนเซอร์ทุก 1 วินาที → Firebase Realtime Database (เขียนทับ)
 *     ACS712-30A  : กระแสไฟ (A RMS)
 *     YF-S201     : อัตราการไหลของน้ำ (L/min) + ปริมาตรสะสมต่อรอบ (L)
 *     HX711 + Load cell 4 ตัว : น้ำหนัก (kg) + มีผ้า/ไม่มีผ้า
 * - สรุปทุก 1 นาที → Firestore WASHER/{id}/SENSOR_HISTORY
 * - จบรอบซัก → เขียนสรุป sensor ลง USAGE_HISTORY/{Current_Usage_ID}
 * - ควบคุมระบบ QUEUE (WASHER/{id}/QUEUE) + แจ้งเตือน (Firestore NOTIFICATION + FCM push)
 *
 * Library (Arduino Library Manager):
 *   - "Firebase Arduino Client Library for ESP8266 and ESP32" by Mobizt (Firebase_ESP_Client) v4.4.x
 *   - "HX711 Arduino Library" by Bogdan Necula (bogde)
 * ค่าลับทั้งหมดอยู่ใน secrets.h (คัดลอกจาก secrets.h.example)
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
// Pins
// ============================================================
const int PIN_RELAY_POWER = 33;
const int PIN_RELAY_START = 32;
const int PIN_CURRENT     = 34;   // ACS712 OUT (ผ่านตัวแบ่งแรงดัน 10k/20k) — ADC1, input-only
const int PIN_FLOW        = 27;   // YF-S201 สายสัญญาณ (เหลือง) ผ่านตัวแบ่งแรงดันให้เหลือ ≤ 3.3V
const int PIN_HX711_DOUT  = 16;
const int PIN_HX711_SCK   = 17;

// ============================================================
// Sensor calibration
// ============================================================
const float ACS_SENSITIVITY_V_PER_A = 0.066f;   // ACS712-30A = 66 mV/A
const float ACS_DIVIDER_RATIO       = 0.6667f;  // 20k/(10k+20k)
const int   ACS_SAMPLE_WINDOW_MS    = 200;      // 10 รอบที่ 50 Hz
const float ACS_NOISE_FLOOR_A       = 0.15f;    // ต่ำกว่านี้ = 0 A
const float RUNNING_CURRENT_A       = 0.5f;     // > ค่านี้ = มอเตอร์/ฮีตเตอร์ทำงาน

const float FLOW_PULSES_PER_LITER   = 450.0f;   // YF-S201: F(Hz) = 7.5 × Q(L/min)

const float LOADCELL_CALIBRATION    = 420.0f;   // หน่วยดิบต่อกรัม (ปรับด้วยตุ้มน้ำหนักที่รู้ค่า)
const float CLOTHES_ON_KG           = 0.30f;    // ≥ ค่านี้ = มีผ้า
const float CLOTHES_OFF_KG          = 0.20f;    // ≤ ค่านี้ = ไม่มีผ้า (hysteresis กันค่ากระพือ)
const float WEIGHT_EMA_ALPHA        = 0.3f;     // ค่าเฉลี่ยเคลื่อนที่ของน้ำหนัก
const unsigned long CLOTHES_STABLE_MS = 5000;   // สถานะมีผ้า/ไม่มีผ้าต้องนิ่ง 5 วินาทีถึงจะเชื่อ

// ============================================================
// Timing
// ============================================================
const unsigned long SENSOR_INTERVAL_MS         = 1000;          // อ่านเซนเซอร์ + เขียน RTDB
const unsigned long HISTORY_ACTIVE_INTERVAL_MS = 60UL * 1000;   // SENSOR_HISTORY ขณะซัก/มีผ้าค้าง
const unsigned long HISTORY_IDLE_INTERVAL_MS   = 15UL * 60000;  // SENSOR_HISTORY ตอนเครื่องว่าง
const unsigned long POLL_INTERVAL_MS           = 3000;          // อ่านเอกสาร WASHER
const unsigned long HEARTBEAT_INTERVAL_MS      = 30000;         // Washer_last_seen (แอปถือว่า offline ที่ 2 นาที)
const unsigned long QUEUE_TICK_MS              = 5000;          // ตรวจคิวเมื่อมีคิว
const unsigned long QUEUE_RESYNC_MS            = 120000;        // ตรวจ Queue_count ให้ตรงกับเอกสารจริง
const long          QUEUE_TURN_SECONDS         = 10 * 60;       // เวลาเข้าใช้งานเมื่อถึงคิว
// ถ้าผ้าค้างนานเกินนี้ ให้เริ่มนับ 10 นาทีของคิวแรกอยู่ดี (กันคิวค้างตลอดไป) — ตั้ง 0 เพื่อปิด
const unsigned long CLOTHES_WAIT_TIMEOUT_MS    = 15UL * 60000;
const unsigned long OWNER_CACHE_MS             = 60UL * 60000;  // โหลดรายชื่อเจ้าของหอใหม่ทุก 1 ชม.
const long          FINISH_GRACE_SECONDS       = 10;            // ให้แอปจบรอบเองก่อน ESP32 จะจบให้
const unsigned long WIFI_TIMEOUT_MS            = 20000;
const unsigned long NTP_TIMEOUT_MS             = 15000;

const int MAX_QUEUE = 5;
const int MAX_OWNERS = 5;

// ============================================================
// Globals
// ============================================================
const String WASHER_ID = WASHER_DOC_ID;
const String WASHER_PATH = "WASHER/" + WASHER_ID;
const String QUEUE_PATH = WASHER_PATH + "/QUEUE";

FirebaseData fbdo;     // Firestore + FCM
FirebaseData fbRtdb;   // Realtime Database (แยกเพื่อไม่ให้ชนกัน)
FirebaseAuth auth;
FirebaseConfig config;
Preferences prefs;
HX711 scale;

// ---- sensor state ----
volatile uint32_t flowPulses = 0;
void IRAM_ATTR onFlowPulse() { flowPulses++; }

float noiseBaselineA = 0;
float currentA = 0;
float flowLpm = 0;
float weightKg = 0;
bool  weightInit = false;
bool  scaleOk = false;
bool  clothesRaw = false;       // ผลจาก hysteresis
bool  clothesStable = false;    // ผลหลัง debounce (ใช้จริง)
unsigned long clothesRawChangedAt = 0;
float cycleWaterL = 0;          // = total_volume_L (reset เมื่อเริ่มรอบใหม่)

struct Stats {
  double sumA = 0; float peakA = 0; uint32_t n = 0; float waterL = 0;
  void reset() { sumA = 0; peakA = 0; n = 0; waterL = 0; }
  void add(float a, float liters) { sumA += a; if (a > peakA) peakA = a; n++; waterL += liters; }
  float avg() const { return n ? (float)(sumA / n) : 0; }
};
Stats periodStats;   // สำหรับ SENSOR_HISTORY
Stats cycleStats;    // สำหรับ USAGE_HISTORY

// ---- washer / cycle state ----
bool   firstPoll = true;
bool   machineBusy = false;
String cycleUserId = "";
String cycleUsageId = "";
float  weightBeforeKg = 0;
String washerName = "เครื่องซักผ้า";
String dormitoryId = "";
int    queueCount = 0;
bool   clothesDetectedRemote = false;

// ---- post-wash / queue state ----
bool   postWash = false;          // ซักเสร็จแล้ว กำลังรอดูว่ามีผ้าค้างไหม
unsigned long postWashStartedMs = 0;
bool   clothesNotified = false;
String previousUserId = "";       // เจ้าของผ้ารอบล่าสุด

String ownerIds[MAX_OWNERS];
int    ownerCount = 0;
unsigned long ownersFetchedMs = 0;
bool   ownersLoaded = false;

unsigned long lastSensorMs = 0, lastHistoryMs = 0, lastPollMs = 0, lastHeartbeatMs = 0;
unsigned long lastQueueTickMs = 0, lastQueueResyncMs = 0;

struct QueueEntry {
  String id; String userId; String status; time_t expiresAt; int position;
};

// ============================================================
// Time helpers (configTime(0,0) → ใช้ UTC ทั้งหมด)
// ============================================================
bool timeSynced() { return time(nullptr) > 1700000000; }

String isoTime(time_t t) {
  struct tm tmv; gmtime_r(&t, &tmv);
  char buf[25]; strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%SZ", &tmv);
  return String(buf);
}
String nowIso() { return isoTime(time(nullptr)); }

// แปลง RFC3339 ของ Firestore (เช่น 2026-11-11T05:00:00.123Z) → time_t (UTC)
time_t parseIso(const String &s) {
  if (s.length() < 19) return 0;
  struct tm tmv = {};
  if (!strptime(s.c_str(), "%Y-%m-%dT%H:%M:%S", &tmv)) return 0;
  return mktime(&tmv);
}

float round3(float v) { return roundf(v * 1000.0f) / 1000.0f; }

// ============================================================
// Relays (ลำดับการกดปุ่มเดิม)
// ============================================================
void performStartSequence() {
  Serial.println(">>> [Action] Power ON");
  digitalWrite(PIN_RELAY_POWER, HIGH); delay(600); digitalWrite(PIN_RELAY_POWER, LOW);
  delay(1500);
  Serial.println(">>> [Action] Start Cycle");
  digitalWrite(PIN_RELAY_START, HIGH); delay(600); digitalWrite(PIN_RELAY_START, LOW);
}

void performStopSequence() {
  Serial.println(">>> [Action] Stop / Power OFF");
  digitalWrite(PIN_RELAY_START, HIGH); delay(600); digitalWrite(PIN_RELAY_START, LOW);
  delay(1000);
  digitalWrite(PIN_RELAY_POWER, HIGH); delay(600); digitalWrite(PIN_RELAY_POWER, LOW);
}

// ============================================================
// Sensors
// ============================================================
float readCurrentRawRMS() {
  const unsigned long startUs = micros();
  const unsigned long windowUs = ACS_SAMPLE_WINDOW_MS * 1000UL;
  double sum = 0, sumSq = 0; uint32_t n = 0;
  while (micros() - startUs < windowUs) {
    double mv = analogReadMilliVolts(PIN_CURRENT) / ACS_DIVIDER_RATIO;
    sum += mv; sumSq += mv * mv; n++;
  }
  if (n == 0) return 0;
  double mean = sum / n;
  double variance = (sumSq / n) - (mean * mean);
  if (variance < 0) variance = 0;
  return (float)(sqrt(variance) / 1000.0 / ACS_SENSITIVITY_V_PER_A);
}

float readCurrentA() {
  float a = readCurrentRawRMS();
  a = sqrtf(fmaxf(a * a - noiseBaselineA * noiseBaselineA, 0));
  return a < ACS_NOISE_FLOOR_A ? 0 : a;
}

void calibrateCurrentNoise() {
  float acc = 0;
  for (int i = 0; i < 10; i++) acc += readCurrentRawRMS();
  float measured = acc / 10;
  prefs.begin("washer", false);
  if (measured < 0.5f) {             // ปกติ (ไม่มีโหลดตอนบูต) → บันทึกไว้
    noiseBaselineA = measured;
    prefs.putFloat("acsNoise", measured);
  } else {                           // เครื่องกำลังทำงานตอนบูต → ใช้ค่าที่เคยบันทึก
    noiseBaselineA = prefs.getFloat("acsNoise", 0.1f);
  }
  prefs.end();
  Serial.printf("ACS712 noise baseline: %.3f A\n", noiseBaselineA);
}

void tareScale() {
  if (!scale.wait_ready_timeout(1000)) { Serial.println("⚠️ HX711 not ready - tare skipped"); return; }
  scale.tare(10);
  prefs.begin("washer", false);
  prefs.putLong("hxOffset", scale.get_offset());
  prefs.end();
  weightKg = 0; weightInit = false;
  Serial.printf("✅ Scale tared, offset=%ld\n", scale.get_offset());
}

void setupScale() {
  scale.begin(PIN_HX711_DOUT, PIN_HX711_SCK);
  scale.set_scale(LOADCELL_CALIBRATION);
  prefs.begin("washer", true);
  bool hasOffset = prefs.isKey("hxOffset");
  long offset = prefs.getLong("hxOffset", 0);
  prefs.end();
  if (hasOffset) {
    scale.set_offset(offset);         // ใช้ค่า tare เดิม (บูตตอนมีผ้าก็ไม่เพี้ยน)
    Serial.printf("HX711 offset restored: %ld\n", offset);
  } else {
    tareScale();                      // ครั้งแรก: ต้องไม่มีผ้าในเครื่อง
  }
}

// อ่านน้ำหนักแบบไม่บล็อก (HX711 ส่งค่าใหม่ ~10 ครั้ง/วินาที)
void updateWeight() {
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

void publishRealtime() {
  String ts = nowIso();
  FirebaseJson j;
  j.set("current/value_A", round3(currentA));
  j.set("current/is_running", currentA >= RUNNING_CURRENT_A);
  j.set("current/updated_at", ts);
  j.set("water_flow/flow_rate_Lpm", round3(flowLpm));
  j.set("water_flow/total_volume_L", round3(cycleWaterL));
  j.set("water_flow/updated_at", ts);
  j.set("load_cell/weight_kg", round3(weightKg));
  j.set("load_cell/has_clothes", clothesStable);
  j.set("load_cell/updated_at", ts);
  String path = "washers/" + WASHER_ID;
  // Silent + Async: ไม่รอ/ไม่ดาวน์โหลด response → ไม่บล็อก loop
  Firebase.RTDB.updateNodeSilentAsync(&fbRtdb, path.c_str(), &j);
}

void sensorTick() {
  unsigned long now = millis();
  float dtSec = lastSensorMs ? (now - lastSensorMs) / 1000.0f : 1.0f;
  lastSensorMs = now;

  currentA = readCurrentA();

  noInterrupts();
  uint32_t pulses = flowPulses; flowPulses = 0;
  interrupts();
  float liters = pulses / FLOW_PULSES_PER_LITER;
  flowLpm = dtSec > 0 ? (liters / dtSec) * 60.0f : 0;

  periodStats.add(currentA, liters);
  if (machineBusy) { cycleStats.add(currentA, liters); cycleWaterL += liters; }

  publishRealtime();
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
  d.set("fields/water_volume_L/doubleValue", round3(periodStats.waterL));
  d.set("fields/weight_kg/doubleValue", round3(weightKg));
  d.set("fields/has_clothes/booleanValue", clothesStable);
  d.set("fields/is_running/booleanValue", machineBusy);
  if (dormitoryId.length()) d.set("fields/Dormitory_ID/stringValue", dormitoryId);

  String col = WASHER_PATH + "/SENSOR_HISTORY";
  if (Firebase.Firestore.createDocument(&fbdo, FIREBASE_PROJECT_ID, "", col.c_str(), d.raw())) {
    Serial.printf("📈 SENSOR_HISTORY avg=%.2fA peak=%.2fA water=%.2fL w=%.2fkg\n",
                  periodStats.avg(), periodStats.peakA, periodStats.waterL, weightKg);
    periodStats.reset();
  } else {
    Serial.println("❌ SENSOR_HISTORY failed: " + fbdo.errorReason());
  }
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
  Serial.println("❌ patch " + path + " failed: " + fbdo.errorReason());
  return false;
}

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
  if (Firebase.FCM.send(&fbdo, &msg)) Serial.println("📲 FCM sent: " + title);
  else Serial.println("❌ FCM failed: " + fbdo.errorReason());
}

// เขียนลง {collection}/{id}/NOTIFICATION + ส่ง push ถ้ามี FCM_token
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
    Serial.println("❌ NOTIFICATION failed: " + fbdo.errorReason());
  }
  sendPush(getFcmToken(collection, id), title, body, type);
}

void notifyUser(const String &uid, const String &title, const String &body, const String &type) {
  notifyTarget("USER", uid, title, body, type);
}

void refreshOwners() {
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
    Serial.println("❌ OWNER_SHIP query failed: " + fbdo.errorReason());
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
  Serial.printf("👤 Owners of dorm: %d\n", ownerCount);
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
// คืนจำนวนคิว (เรียงตาม Queue_created_at) หรือ -1 ถ้าอ่านไม่ได้
int listQueue(QueueEntry *out, int maxEntries) {
  if (!Firebase.Firestore.listDocuments(&fbdo, FIREBASE_PROJECT_ID, "", QUEUE_PATH.c_str(), 10, "",
                                        "Queue_created_at",
                                        "Queue_User_ID,Queue_status,Queue_expires_at,Queue_position", false)) {
    Serial.println("❌ list QUEUE failed: " + fbdo.errorReason());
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
    e.status = jsonString(json, base + "/fields/Queue_status/stringValue");
    e.expiresAt = parseIso(jsonString(json, base + "/fields/Queue_expires_at/timestampValue"));
    e.position = jsonNumber(json, base + "/fields/Queue_position", 0);
  }
  return n;
}

void syncQueueMeta(QueueEntry *q, int n) {
  for (int i = 0; i < n; i++) {
    if (q[i].position == i + 1) continue;
    FirebaseJson d;
    d.set("fields/Queue_position/integerValue", String(i + 1));
    patchDoc(QUEUE_PATH + "/" + q[i].id, d, "Queue_position");
    q[i].position = i + 1;
  }
  if (n != queueCount) setQueueCount(n);
}

void activateTurn(QueueEntry &e) {
  time_t now = time(nullptr);
  FirebaseJson d;
  d.set("fields/Queue_status/stringValue", "active");
  d.set("fields/Queue_turn_started_at/timestampValue", isoTime(now));
  d.set("fields/Queue_expires_at/timestampValue", isoTime(now + QUEUE_TURN_SECONDS));
  if (!patchDoc(QUEUE_PATH + "/" + e.id, d, "Queue_status,Queue_turn_started_at,Queue_expires_at")) return;
  Serial.println("⏱️ Queue turn started: " + e.userId);

  String body = washerName + " ว่างแล้ว กรุณาเริ่มซักภายใน 10 นาที มิฉะนั้นคิวจะถูกยกเลิก";
  if (clothesStable) body += " (ยังมีผ้าของผู้ใช้ก่อนหน้าอยู่ในเครื่อง แต่คุณเริ่มซักได้ตามปกติ)";
  notifyUser(e.userId, "ถึงคิวของคุณแล้ว!", body, "queue");
}

void expireTurn(QueueEntry *q, int &n) {
  QueueEntry e = q[0];
  if (!Firebase.Firestore.deleteDocument(&fbdo, FIREBASE_PROJECT_ID, "", (QUEUE_PATH + "/" + e.id).c_str())) {
    Serial.println("❌ delete queue failed: " + fbdo.errorReason());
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

  QueueEntry &first = q[0];
  if (first.status == "active") {
    if (first.expiresAt > 0 && time(nullptr) > first.expiresAt) expireTurn(q, n);
  } else {
    activateTurn(first);   // "waiting" → "active"
  }
}

// ============================================================
// Cycle lifecycle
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
  d.set("fields/weight_before_kg/doubleValue", round3(weightBeforeKg));
  d.set("fields/weight_after_kg/doubleValue", round3(weightKg));
  d.set("fields/updated_at/timestampValue", nowIso());
  if (patchDoc("USAGE_HISTORY/" + cycleUsageId, d,
               "total_water_L,avg_current_A,peak_current_A,weight_before_kg,weight_after_kg,updated_at")) {
    Serial.printf("🧾 Usage summary: water=%.2fL avg=%.2fA peak=%.2fA\n",
                  cycleWaterL, cycleStats.avg(), cycleStats.peakA);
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

// แอปไม่ได้จบรอบให้ (ปิดแอปอยู่) → ESP32 จบรอบเองเมื่อถึง Washer_finish_time
void finishCycleOnFirestore() {
  FirebaseJson d;
  d.set("fields/Washer_status/stringValue", "ready");
  d.set("fields/Washer_command/integerValue", "0");
  // ฟิลด์ที่อยู่ใน mask แต่ไม่มีใน data จะถูกลบ
  if (patchDoc(WASHER_PATH, d, "Washer_status,Washer_command,Washer_finish_time,Current_User_ID,Current_Usage_ID")) {
    Serial.println("✅ Finish time reached → status ready");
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
      Serial.println("⚠️ Clothes still inside after timeout → continue queue anyway");
      postWash = false;
    }
  } else {
    postWash = false;   // เอาผ้าออกแล้ว (หรือไม่มีผ้าตั้งแต่แรก) → queueTick จะเริ่มนับ 10 นาที
    if (clothesDetectedRemote) setClothesDetected(false);
    Serial.println("✅ No clothes in drum → queue may proceed");
  }
}

// ============================================================
// Washer document polling
// ============================================================
void pollWasher() {
  if (Firebase.ready() == false) return;
  if (!Firebase.Firestore.getDocument(&fbdo, FIREBASE_PROJECT_ID, "", WASHER_PATH.c_str(),
        "Washer_command,Washer_status,Washer_finish_time,Current_User_ID,Current_Usage_ID,"
        "Dormitory_ID,Washer_name,Queue_count,Clothes_detected")) {
    Serial.println("❌ get WASHER failed: " + fbdo.errorReason());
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
  } else if (command == 3) {   // Admin: tare load cell (ต้องไม่มีผ้าในเครื่อง)
    Serial.println("🔔 [Command] Tare load cell");
    tareScale();
    FirebaseJson d; d.set("fields/Washer_command/integerValue", "0");
    patchDoc(WASHER_PATH, d, "Washer_command");
  }

  // ---------- สถานะรอบซัก ----------
  bool busy = status == "busy";
  if (firstPoll) {
    firstPoll = false;
    if (!busy && clothesDetectedRemote) {   // รีบูตระหว่างรอคนเอาผ้าออก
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
// Setup / Loop
// ============================================================
void connectWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to WiFi");
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < WIFI_TIMEOUT_MS) { Serial.print("."); delay(500); }
  if (WiFi.status() == WL_CONNECTED) Serial.println("\n✅ WiFi connected: " + WiFi.localIP().toString());
  else Serial.printf("\n⚠️ WiFi timeout (status=%d) - retrying in background\n", WiFi.status());
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\n=== Sakphajao Washer ESP32 ===");

  pinMode(PIN_RELAY_POWER, OUTPUT);
  pinMode(PIN_RELAY_START, OUTPUT);
  digitalWrite(PIN_RELAY_POWER, LOW);
  digitalWrite(PIN_RELAY_START, LOW);

  pinMode(PIN_CURRENT, INPUT);
  analogSetPinAttenuation(PIN_CURRENT, ADC_11db);
  calibrateCurrentNoise();

  pinMode(PIN_FLOW, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(PIN_FLOW), onFlowPulse, FALLING);

  setupScale();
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

  fbdo.setResponseSize(8192);      // list QUEUE / runQuery ต้องการ buffer ใหญ่ขึ้น
  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);
}

void loop() {
  static unsigned long ntpRetryMs = 0;
  if (!timeSynced()) {
    if (WiFi.status() == WL_CONNECTED && millis() - ntpRetryMs > 10000) {
      ntpRetryMs = millis();
      configTime(0, 0, "pool.ntp.org", "time.nist.gov");
    }
    updateWeight();
    return;   // timestamp ยังไม่ถูกต้อง → ยังไม่ส่งข้อมูล
  }

  updateWeight();   // ไม่บล็อก — เรียกทุกรอบ loop

  if (!Firebase.ready()) return;

  if (millis() - lastSensorMs >= SENSOR_INTERVAL_MS) sensorTick();
  if (millis() - lastPollMs >= POLL_INTERVAL_MS || lastPollMs == 0) {
    lastPollMs = millis();
    pollWasher();
  }
  heartbeat();
  postWashTick();
  queueTick();
  historyTick();
}

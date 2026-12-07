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
 *  Serial Monitor (115200) คำสั่งทดสอบ: status | scale | noise | tare | cal <kg> | th <g> | wet [g] | start | stop | mode | r1 | r2 | r3 | r4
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
// true  = ติด Load cell แล้ว (บูตครั้งแรกต้องไม่มีผ้าในเครื่อง → tare อัตโนมัติ)
const bool USE_LOADCELL = true;

// รีเลย์ติดเมื่อขา IN เป็น HIGH (true) หรือ LOW (false)
// โมดูลรีเลย์จีนส่วนใหญ่ (มี optocoupler) เป็น active-LOW → ถ้ารีเลย์ทำงานกลับด้าน ให้เปลี่ยนเป็น false
const bool RELAY_ACTIVE_HIGH = true;

// ============================================================
// 1) Pins
// ============================================================
const int     PIN_RELAY_POWER = 33;
const int     PIN_RELAY_START = 32;
const int     PIN_RELAY_WASH  = 25;   // ปุ่ม "ปรับรอบซัก" (Hitachi SF-100HJ)
const int     PIN_RELAY_SPIN  = 26;   // ปุ่ม "ปรับรอบปั่น"
const int     ACS712_PIN      = 34;   // ACS712 OUT ผ่านตัวแบ่งแรงดัน (ADC1, input-only)
const uint8_t FLOW_SENSOR_PIN = 27;   // YF-S201 สายสัญญาณ (ลดแรงดันให้ ≤ 3.3V)
const int     HX711_DOUT_PIN  = 19;   // HX711 DT  (VCC 3V)
const int     HX711_SCK_PIN   = 18;   // HX711 SCK (ห้ามใช้ GPIO22 — เป็นขา LED บนบอร์ด ทำให้ค่าเพี้ยน)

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
// ค่าดิบต่อ 1 kg (วัดจริงด้วย LoadCell_Kg) — คาลิเบรตใหม่ได้ด้วยคำสั่ง Serial "cal <kg>" (บันทึกใน flash)
// ถ้าบอร์ดนี้เคยคาลิเบรตด้วย LoadCell_Kg แล้ว จะดึงค่านั้นมาใช้ให้อัตโนมัติ
const float LOADCELL_FACTOR_DEFAULT = 21191.0f;
const int   WEIGHT_MEDIAN_N = 7;            // ค่ากลางของ 7 ค่าล่าสุด (ตัดค่ากระโดด)
const float WEIGHT_SMOOTH   = 0.3f;         // เปลี่ยนน้อย → เฉลี่ยให้นิ่ง
const float WEIGHT_JUMP_KG  = 1.0f;         // เปลี่ยนเกินนี้ (ใส่/เอาผ้าออก) → ตามทันที
const unsigned long SCALE_TIMEOUT_MS = 5000;   // ไม่มีค่าที่ใช้ได้นานเกินนี้ = HX711 เสีย
// ---- ตรวจผ้าชิ้นเล็ก (ถุงเท้า 1 ข้าง ≈ 25–50 g แห้ง / 40–80 g เปียก) ----
// เกณฑ์ "มีผ้า" ปรับได้ด้วยคำสั่ง Serial "th <กรัม>" (บันทึกใน flash) · "ไม่มีผ้า" = ครึ่งหนึ่งของเกณฑ์
// วิธีเลือกค่า: พิมพ์ noise ตอนถังว่าง → ใช้ค่าที่แนะนำ แล้วลองวางถุงเท้าจริง
const float CLOTHES_ON_G_DEFAULT = 30.0f;
const float CLOTHES_MIN_G = 40.0f;          // เกณฑ์ต่ำสุดที่ setup ตั้งให้ (เครื่องวางบนโหลดเซลล์ · "ไม่มีผ้า" = 20 g)
const int   FINE_N = 30;                    // ค่าละเอียด = เฉลี่ย 30 ค่าล่าสุด (~3 วิ) ลด noise ~5 เท่า
const float BIG_LOAD_KG = 0.5f;             // เกินนี้ = ผ้าแน่นอน ตัดสินทันทีไม่ต้องรอนิ่ง
const unsigned long CLOTHES_STABLE_MS = 1000;  // สถานะใหม่ต้องคงอยู่ 1 วิ (รวมกับเฉลี่ย 3 วิ)
// ชดเชยศูนย์ลอย: เครื่องว่าง + ไม่มีผ้า + ค่านิ่ง 30 วิ + ต่ำกว่าเกณฑ์ → ตั้งศูนย์ใหม่ (ไม่บันทึก flash)
// ของที่ "วางลงทันที" ≥ เกณฑ์ จะถูกจับเป็นผ้าก่อน ส่วนศูนย์ที่ค่อยๆ ลอยจะถูกแก้ทุก 30 วิ
const unsigned long ZERO_TRACK_MS = 30000;
// น้ำค้างในถังหลังซัก (ถังเปียก + น้ำในท่อ) ทำให้ถังเปล่าหนักขึ้นได้หลายสิบ–หลายร้อยกรัม
// วัดครั้งเดียว: ซักรอบเปล่า (ไม่มีผ้า) → จบรอบแล้วพิมพ์ wet → ระบบจำค่าไว้ หักออกตอนตรวจผ้าหลังซัก
const unsigned long WET_COMP_MAX_MS = 3UL * 3600000;   // หลัง 3 ชม. ถือว่าถังแห้งแล้ว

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
// ⚡ โหมดสาธิต — ต้องตรงกับแอป (AppConstants.demoMode): ถึงคิว 1 นาที · เวลาเอาผ้าออก 30 วิ
const bool          DEMO_MODE                  = true;
const long          QUEUE_TURN_SECONDS         = DEMO_MODE ? 60 : 10 * 60;   // เวลาเข้าใช้งานเมื่อถึงคิว
// เวลาเอาผ้าออกหลังซักเสร็จ: เกินนี้ → เริ่มนับเวลาให้คิวแรกอยู่ดี (ผ้าไม่ล็อกเครื่อง) — ตั้ง 0 เพื่อปิด
const unsigned long CLOTHES_WAIT_TIMEOUT_MS    = DEMO_MODE ? 30000UL : 5UL * 60000;
// จำกัดใช้งานต่อเนื่อง (ต้องตรงกับแอป AppConstants.maxContinuous / rest) — นับเฉพาะเวลาซักจริง
const long          MAX_CONTINUOUS_SECONDS     = DEMO_MODE ? 3 * 60 : 5 * 3600;
const long          REST_SECONDS               = DEMO_MODE ? 60 : 30 * 60;
// แจ้งเตือนล่วงหน้า "อีกประมาณ 10 นาทีจะถึงคิว / จะซักเสร็จ" (ต้องตรงกับแอป AppConstants.notifyAhead)
const long          NOTIFY_AHEAD_SECONDS       = DEMO_MODE ? 30 : 10 * 60;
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
float weightKg = 0;              // น้ำหนักผ้า (kg) ≥ 0 — tare ตอนเครื่องเปล่า
float weightSigned = 0;          // ค่าก่อนตัดติดลบ (ใช้ชดเชยศูนย์)
bool  weightInit = false, scaleOk = false;
long  hxOffset = 0;              // ค่าดิบตอนเครื่องเปล่า
float hxFactor = LOADCELL_FACTOR_DEFAULT;
long  hxBuf[WEIGHT_MEDIAN_N];
int   hxCount = 0, hxIdx = 0;
unsigned long lastScaleOkMs = 0, zeroRefMs = 0;
float zeroRefKg = 0;
// HX711 อ่านใน task แยก (ไม่โดน WiFi/Firebase บล็อก) · mutex กัน tare/cal อ่านชนกับ task
SemaphoreHandle_t scaleMutex = nullptr;
volatile bool clothesChanged = false;   // สถานะผ้าเปลี่ยน → loop ส่ง RTDB ทันที
float clothesOnKg  = CLOTHES_ON_G_DEFAULT / 1000.0f;
float clothesOffKg = CLOTHES_ON_G_DEFAULT / 2000.0f;
float wetResidualKg = 0;         // น้ำค้างหลังซัก (คำสั่ง wet)
bool  wetComp = false;           // อยู่ในช่วงหลังซัก → หักน้ำค้างก่อนตัดสิน
unsigned long wetCompSince = 0;
float fineBuf[FINE_N];
int   fineCount = 0, fineIdx = 0;
float fineKg = 0, fineStdKg = 0; // น้ำหนักละเอียด (เฉลี่ย ~3 วิ) + ส่วนเบี่ยงเบน
volatile float lastKgMed = 0;    // ค่าล่าสุดหลังกรองค่ากลาง (ใช้กับคำสั่ง noise)
bool  clothesRaw = false, clothesStable = false;
// คำสั่ง setup (ตั้งค่าเครื่องบนโหลดเซลล์): ระหว่างตั้งค่าหยุดตัดสินมีผ้า/ไม่มีผ้า และหยุด auto-zero
volatile bool scaleSetupActive = false;
int setupStep = 0;               // 0 = ไม่ได้ตั้งค่า · 1 รอถังว่าง · 2 รอของรู้น้ำหนัก · 3 รอเอาของออก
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
// ตัวนับใช้งานต่อเนื่อง (แอปเขียนตอนเริ่มซัก) — ใช้ตัดสินว่าเครื่องต้องพักไหม
long   runStreakSeconds = 0;     // WASHER.Run_streak_seconds
time_t lastCycleEndAt = 0;       // WASHER.Last_cycle_end_at
long   washDurationSec = 30 * 60; // WASHER.Washer_duration (นาที → วินาที)
time_t restNotifiedUntil = 0;    // แจ้งคิวแรกเรื่องพักเครื่องไปแล้ว (กันแจ้งซ้ำ)
time_t washerFinishAt = 0;       // WASHER.Washer_finish_time ของรอบที่กำลังซัก (0 = ไม่ได้ซัก)
bool   finishSoonEligible = false; // รอบนี้ยาวกว่าเวลาแจ้งล่วงหน้า → แจ้ง "ใกล้เสร็จ" ได้
bool   finishSoonNotified = false; // แจ้ง "อีกประมาณ 10 นาทีจะซักเสร็จ" ไปแล้ว (รอบนี้)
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
// Washer_status (number) — ต้องตรงกับแอป AppConstants.washerReady ...
const int WASHER_READY = 0;        // ว่าง
const int WASHER_BUSY = 1;         // กำลังซัก
const int WASHER_MAINTENANCE = 2;  // ปิดปรับปรุง
const int WASHER_OFFLINE = 3;      // ขาดการเชื่อมต่อ

const int QUEUE_WAITING = 0;
const int QUEUE_ACTIVE = 1;
const int QUEUE_EXPIRED = 2;
const int QUEUE_CANCELLED = 3;

struct QueueEntry { String id; String userId; int status; time_t expiresAt; int position; bool notifiedAhead; };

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

// ---- ตั้งโหมดซักเร็วที่สุดก่อนกดเริ่ม ----
// หลังเปิดเครื่อง กด "ปรับรอบซัก" 3 ครั้ง + "ปรับรอบปั่น" 3 ครั้ง (ตั้งค่าบนเครื่องจริงแล้วนับครั้งให้ตรง)
const int MODE_WASH_PRESSES   = 3;
const int MODE_SPIN_PRESSES   = 3;
const int MODE_PRESS_MS       = 300;   // กดค้างต่อครั้ง
const int MODE_PRESS_GAP_MS   = 700;   // เว้นระหว่างครั้ง (ให้เครื่องรับทีละครั้ง)
const int POWER_ON_SETTLE_MS  = 1500;  // รอหน้าจอเครื่องพร้อมหลังกด Power

void pressTimes(int pin, int times, const char *name) {
  for (int i = 1; i <= times; i++) {
    Serial.printf(">>> [Action] %s %d/%d\n", name, i, times);
    pressRelay(pin, MODE_PRESS_MS);
    delay(MODE_PRESS_GAP_MS);
  }
}

void setFastestMode() {
  pressTimes(PIN_RELAY_WASH, MODE_WASH_PRESSES, "ปรับรอบซัก");
  pressTimes(PIN_RELAY_SPIN, MODE_SPIN_PRESSES, "ปรับรอบปั่น");
}

void performStartSequence() {
  Serial.println(">>> [Action] Power ON");
  pressRelay(PIN_RELAY_POWER);
  delay(POWER_ON_SETTLE_MS);
  setFastestMode();                    // โหมดซักเร็วที่สุด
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
// ค่าที่เกิดจากการสื่อสารผิดพลาด ไม่ใช่ค่าน้ำหนัก (เจอตอนสายหลวม / SCK ชนขา LED)
bool hxGarbage(long v) {
  return v == 0 || v == -1 || v == 8388607 || v == -8388608 || v == 4194303 ||
         (v <= -6000000 && v >= -7400000);
}

void sortLongs(long *a, int n) {
  for (int i = 1; i < n; i++) {
    long k = a[i]; int j = i - 1;
    while (j >= 0 && a[j] > k) { a[j + 1] = a[j]; j--; }
    a[j + 1] = k;
  }
}

// อ่านแบบรอ (ใช้ตอน tare / คาลิเบรตเท่านั้น) → ค่ากลางของ n ค่า
bool readRawBlocking(long &out, int n) {
  long buf[21];
  if (n > 21) n = 21;
  int got = 0;
  unsigned long t0 = millis();
  while (got < n && millis() - t0 < 4000) {
    if (!scale.is_ready()) { delay(2); continue; }
    long v = scale.read();
    if (!hxGarbage(v)) buf[got++] = v;
  }
  if (got < 3) return false;
  sortLongs(buf, got);
  out = buf[got / 2];
  return true;
}

bool tareScale() {                      // เครื่องต้องว่าง (ไม่มีผ้า/น้ำ) · วางบนโหลดเซลล์แล้ว = ศูนย์รวมน้ำหนักตัวเครื่อง
  if (!USE_LOADCELL) { Serial.println("ℹ️ Load cell disabled (USE_LOADCELL = false)"); return false; }
  long v;
  xSemaphoreTake(scaleMutex, portMAX_DELAY);
  bool ok = readRawBlocking(v, 15);
  if (ok) {
    hxOffset = v;
    weightKg = weightSigned = 0; weightInit = false; hxCount = 0; zeroRefMs = 0;
  }
  xSemaphoreGive(scaleMutex);
  if (!ok) { Serial.println("⚠️ HX711 not ready - tare skipped (ตรวจสาย DT=19 SCK=18)"); return false; }
  prefs.begin("washer", false);
  prefs.putLong("hxOffset", hxOffset);
  prefs.end();
  Serial.printf("✅ Scale tared (offset=%ld)\n", hxOffset);
  return true;
}

void calibrateScale(float kg) {         // วางของที่รู้น้ำหนักในถังซัก แล้วสั่ง cal <kg>
  if (!USE_LOADCELL) { Serial.println("ℹ️ Load cell disabled"); return; }
  if (kg <= 0) { Serial.println("❌ ใส่น้ำหนักเป็น kg เช่น cal 5"); return; }
  long v;
  xSemaphoreTake(scaleMutex, portMAX_DELAY);
  bool ok = readRawBlocking(v, 15);
  xSemaphoreGive(scaleMutex);
  if (!ok) { Serial.println("❌ อ่าน HX711 ไม่ได้"); return; }
  long diff = v - hxOffset;
  if (labs(diff) < 1000) { Serial.println("❌ ค่าเปลี่ยนน้อยเกินไป — tare ตอนเครื่องว่างแล้วหรือยัง?"); return; }
  hxFactor = diff / kg;                 // ติดลบได้ (ขึ้นกับทิศสาย) น้ำหนักยังออกมาเป็นบวก
  prefs.begin("washer", false);
  prefs.putFloat("hxFactor", hxFactor);
  prefs.end();
  weightInit = false;
  Serial.printf("✅ factor = %.1f ค่าดิบ/kg (บันทึกแล้ว)\n", hxFactor);
}

void scaleTask(void *);                // อยู่ด้านล่าง

void setupScale() {
  if (!USE_LOADCELL) { Serial.println("ℹ️ Load cell disabled → skip HX711"); return; }
  scale.begin(HX711_DOUT_PIN, HX711_SCK_PIN);
  scaleMutex = xSemaphoreCreateMutex();
  delay(500);                           // รอ HX711 พร้อมหลังเปิดไฟ

  prefs.begin("washer", true);
  bool hasOffset = prefs.isKey("hxOffset");
  long offset = prefs.getLong("hxOffset", 0);
  float factor = prefs.isKey("hxFactor") ? prefs.getFloat("hxFactor", 0) : 0;
  float onG = prefs.getFloat("clothOnG", CLOTHES_ON_G_DEFAULT);
  wetResidualKg = prefs.getFloat("wetG", 0) / 1000.0f;
  prefs.end();
  if (onG > 0) { clothesOnKg = onG / 1000.0f; clothesOffKg = clothesOnKg / 2; }

  if (factor == 0 && prefs.begin("loadkg", true)) {   // ค่าจากสเก็ตช์ LoadCell_Kg (ถ้าเคยคาลิเบรต)
    factor = prefs.getFloat("factor", 0);
    prefs.end();
    if (factor != 0) Serial.println("ℹ️ ใช้ factor จาก LoadCell_Kg");
  }
  if (factor != 0) hxFactor = factor;

  if (hasOffset) {
    hxOffset = offset;                  // ใช้ค่า tare เดิม → บูตตอนมีผ้าก็ไม่เพี้ยน
    Serial.printf("HX711 offset restored: %ld\n", hxOffset);
  } else {
    tareScale();                        // ครั้งแรก: ต้องไม่มีผ้าในเครื่อง
  }
  Serial.printf("⚖️ HX711 DT=%d SCK=%d · factor=%.1f raw/kg · offset=%ld\n",
                HX711_DOUT_PIN, HX711_SCK_PIN, hxFactor, hxOffset);
  Serial.printf("👕 เกณฑ์มีผ้า %.0f g · ไม่มีผ้า %.0f g · น้ำค้างหลังซัก %.0f g\n",
                clothesOnKg * 1000, clothesOffKg * 1000, wetResidualKg * 1000);
  // อ่านน้ำหนักใน task แยก ~10 ครั้ง/วิ (priority สูงกว่า loop → ไม่ต้องรอ Firebase/ACS712 ที่บล็อกนาน)
  xTaskCreatePinnedToCore(scaleTask, "scale", 4096, nullptr, 2, nullptr, 1);
}

// เลื่อนศูนย์ dk kg (ค่าที่อ่านได้ทั้งหมดลดลง dk)
void shiftZero(float dk) {
  hxOffset += (long)(dk * hxFactor);
  weightSigned -= dk;
  for (int i = 0; i < fineCount; i++) fineBuf[i] -= dk;
  fineKg -= dk;
}

bool fineStable() {                     // ค่าละเอียดนิ่งพอจะตัดสินของชิ้นเล็ก
  return fineCount >= FINE_N && fineStdKg < max(clothesOnKg / 3, 0.004f);
}

// ชดเชยศูนย์ลอย (ติดลบหลังยกของหนัก / อุณหภูมิ / ถังแห้ง) — เฉพาะตอนเครื่องว่างและไม่มีผ้า
void zeroTrack() {
  if (machineBusy || postWash || wetComp || clothesRaw || clothesStable ||
      !fineStable() || fineKg >= clothesOnKg) {
    zeroRefMs = 0;
    return;
  }
  // ลอยช้า (load cell ยืดตัวหลังวางเครื่อง ~50 kg / อุณหภูมิ): ตามศูนย์ทีละนิดทุก 1 วิ (τ ≈ 20 วิ)
  // เฉพาะตอนค่าอยู่ในช่วง "ไม่มีผ้า" และนิ่ง — ของที่วางลงทันทีทำให้ค่าไม่นิ่ง/เกินช่วงนี้ จึงยังถูกจับเป็นผ้าก่อน
  // (เดิม: ลอยเร็วกว่า 10 g/30 วิ จะไม่ถูกแก้ จนเกินเกณฑ์แล้วค้างเป็น "มีผ้า" ตลอด)
  static unsigned long lastCreepMs = 0;
  if (millis() - lastCreepMs >= 1000) {
    lastCreepMs = millis();
    if (fabs(fineKg) < clothesOffKg) shiftZero(fineKg / 20.0f);
  }
  if (zeroRefMs == 0 || fabs(fineKg - zeroRefKg) > clothesOffKg) {   // ค่าขยับ → เริ่มจับเวลาใหม่
    zeroRefKg = fineKg; zeroRefMs = millis();
    return;
  }
  if (millis() - zeroRefMs < ZERO_TRACK_MS) return;
  if (fabs(fineKg) >= 0.002f) {
    Serial.printf("⚖️ Auto-zero %+.0f g → 0\n", fineKg * 1000);
    if (fabs(fineKg) > 1.0f)
      Serial.println("   ⚠️ ค่าเปลี่ยนมาก — ถ้าเพิ่งวาง/ย้ายเครื่องซักผ้าบนโหลดเซลล์ ให้พิมพ์ setup (โหลดเซลล์อาจต่อกลับทิศ)");
    shiftZero(fineKg);
  }
  zeroRefKg = 0; zeroRefMs = millis();
}

void updateWeight() {                   // ไม่บล็อก — อ่านทีละค่าเมื่อ HX711 พร้อม (≈10 ครั้ง/วิ)
  if (!USE_LOADCELL) return;
  if (scaleOk && millis() - lastScaleOkMs > SCALE_TIMEOUT_MS) {
    scaleOk = false;
    Serial.println("⚠️ HX711 ไม่มีค่า → ถือว่าไม่มีผ้า (ตรวจสาย)");
  }
  if (xSemaphoreTake(scaleMutex, 0) != pdTRUE) return;   // tare/cal กำลังใช้ HX711
  bool ready = scale.is_ready();
  long v = ready ? scale.read() : 0;
  xSemaphoreGive(scaleMutex);
  if (!ready || hxGarbage(v)) return;

  hxBuf[hxIdx] = v;
  hxIdx = (hxIdx + 1) % WEIGHT_MEDIAN_N;
  if (hxCount < WEIGHT_MEDIAN_N) hxCount++;
  if (hxCount < 3) return;

  long tmp[WEIGHT_MEDIAN_N];
  memcpy(tmp, hxBuf, sizeof(long) * hxCount);
  sortLongs(tmp, hxCount);
  float kg = (tmp[hxCount / 2] - hxOffset) / hxFactor;
  lastKgMed = kg;

  scaleOk = true;
  lastScaleOkMs = millis();

  // 1) ค่าเร็ว (แสดงผล / ผ้าเยอะ)
  float a = fabs(kg - weightSigned) > WEIGHT_JUMP_KG ? 0.8f : WEIGHT_SMOOTH;
  weightSigned = weightInit ? weightSigned + a * (kg - weightSigned) : kg;
  weightInit = true;

  // 2) ค่าละเอียด: เฉลี่ย ~3 วิ + ส่วนเบี่ยงเบน (บอกว่านิ่งไหม)
  if (fineCount > 0 && fabs(kg - fineKg) > WEIGHT_JUMP_KG) fineCount = 0;   // ใส่/เอาผ้าออกทีละเยอะ → เริ่มใหม่
  if (fineCount == 0) fineIdx = 0;
  fineBuf[fineIdx] = kg;
  fineIdx = (fineIdx + 1) % FINE_N;
  if (fineCount < FINE_N) fineCount++;
  double sum = 0, sq = 0;
  for (int i = 0; i < fineCount; i++) { sum += fineBuf[i]; sq += (double)fineBuf[i] * fineBuf[i]; }
  double mean = sum / fineCount;
  fineKg = mean;
  fineStdKg = sqrt(max(0.0, sq / fineCount - mean * mean));

  // ระหว่างคำสั่ง setup: แสดงน้ำหนักอย่างเดียว ไม่ตัดสินมีผ้า/ไม่มีผ้า ไม่ auto-zero
  if (scaleSetupActive) {
    weightKg = weightSigned < 0.005f ? 0 : weightSigned;
    return;
  }

  // 3) ตัดสินมีผ้า/ไม่มีผ้า
  if (wetComp && millis() - wetCompSince > WET_COMP_MAX_MS) wetComp = false;
  float wet = wetComp ? wetResidualKg : 0;
  float content = fineKg - wet;         // น้ำหนักผ้า (หักน้ำค้างหลังซักแล้ว)
  bool raw = clothesRaw;
  if (weightSigned - wet >= BIG_LOAD_KG) raw = true;             // ผ้าเยอะ → รู้ทันที
  else if (fineStable()) {
    if (!clothesRaw && content >= clothesOnKg) raw = true;
    else if (clothesRaw && content <= clothesOffKg) raw = false;
  }
  if (raw != clothesRaw) { clothesRaw = raw; clothesRawChangedAt = millis(); }
  if (clothesStable != clothesRaw && millis() - clothesRawChangedAt >= CLOTHES_STABLE_MS) {
    clothesStable = clothesRaw;
    clothesChanged = true;
    Serial.printf("👕 Clothes %s (%.0f g)\n", clothesStable ? "DETECTED" : "REMOVED", max(0.0f, content) * 1000);
    if (!clothesStable && wetComp) {    // เอาผ้าออกหมดหลังซัก → ถือค่าปัจจุบัน (ถังเปียก) เป็นศูนย์ใหม่
      shiftZero(fineKg);
      wetComp = false;
      Serial.println("⚖️ ถังเปล่าหลังซัก → ตั้งศูนย์ใหม่ (รวมน้ำค้าง)");
    }
  }
  zeroTrack();

  float shown = weightSigned - wet;
  weightKg = shown < 0.005f ? 0 : shown;   // น้ำหนักผ้าที่แสดง (ตัดค่าแกว่ง ±5 g)
}

// ข้อความน้ำหนัก เช่น "35 กรัม" / "2.4 กก."
String weightText(float kg) {
  if (kg < 1.0f) return String((int)roundf(kg * 1000)) + " กรัม";
  return String(kg, 1) + " กก.";
}

void scaleTask(void *) {
  for (;;) {
    updateWeight();
    vTaskDelay(pdMS_TO_TICKS(20));      // HX711 ให้ค่าใหม่ ~10 ครั้ง/วิ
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
    j.set("load_cell/threshold_g", round3(clothesOnKg * 1000));   // แอปใช้แสดงเกณฑ์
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

// Washer_status → ตัวเลข (รับได้ทั้ง 1, "1" และค่าเก่า "busy" ช่วงย้ายข้อมูล / WebApp เขียน string)
int washerStatusOf(FirebaseJson &json) {
  FirebaseJsonData d;
  json.get(d, "fields/Washer_status/integerValue");
  if (d.success) return d.stringValue.toInt();
  json.get(d, "fields/Washer_status/doubleValue");
  if (d.success) return (int)d.stringValue.toFloat();
  json.get(d, "fields/Washer_status/stringValue");
  if (!d.success) return WASHER_READY;
  String v = d.stringValue; v.trim();
  if (v.length() && isDigit(v[0])) return v.toInt();
  if (v == "busy") return WASHER_BUSY;
  if (v == "maintenance") return WASHER_MAINTENANCE;
  if (v == "offline") return WASHER_OFFLINE;
  return WASHER_READY;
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

unsigned long clothesPatchFailedMs = 0;
void setClothesDetected(bool value) {
  if (clothesPatchFailedMs && millis() - clothesPatchFailedMs < 5000) return;   // เพิ่งล้มเหลว → รอ 5 วิค่อยลองใหม่
  FirebaseJson d;
  d.set("fields/Clothes_detected/booleanValue", value);
  if (patchDoc(WASHER_PATH, d, "Clothes_detected")) {
    clothesDetectedRemote = value;
    clothesPatchFailedMs = 0;
    Serial.printf("👕 Clothes_detected = %s\n", value ? "true" : "false");
  } else {
    clothesPatchFailedMs = millis();
  }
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
                                        "Queue_User_ID,Queue_status,Queue_expires_at,Queue_position,Queue_notified_ahead", false)) {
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
    e.notifiedAhead = jsonBool(json, base + "/fields/Queue_notified_ahead");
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

// เวลาเอาผ้าออกหลังซักเสร็จ เช่น "5 นาที" / "30 วินาที"
String graceText() {
  unsigned long s = CLOTHES_WAIT_TIMEOUT_MS / 1000;
  if (s % 60 == 0) return String(s / 60) + " นาที";
  return String(s) + " วินาที";
}

// ข้อความเวลาเข้าใช้งาน เช่น "10 นาที" / "1 นาที" / "45 วินาที"
String turnText() {
  if (QUEUE_TURN_SECONDS % 60 == 0) return String(QUEUE_TURN_SECONDS / 60) + " นาที";
  return String(QUEUE_TURN_SECONDS) + " วินาที";
}

// ลบ USER/{uid}.Active_queues.<เครื่องนี้> (key ขึ้นต้นด้วยตัวเลขได้ จึงครอบด้วย backtick)
// ใส่ใน updateMask แต่ไม่ใส่ใน body = ลบฟิลด์นั้น · ถ้าไม่สำเร็จ แอปจะล้างให้เองตอนเปิดหน้า "คิวของฉัน"
void clearActiveQueue(const String &uid) {
  if (!uid.length()) return;
  FirebaseJson d;   // body ว่าง {} + mask = ลบฟิลด์ใน mask
  patchDoc("USER/" + uid, d, "Active_queues.`" + WASHER_ID + "`");
}

void activateTurn(QueueEntry &e) {                  // waiting → active + เริ่มนับเวลาเข้าใช้งาน
  time_t now = time(nullptr);
  FirebaseJson d;
  d.set("fields/Queue_status/integerValue", String(QUEUE_ACTIVE));
  d.set("fields/Queue_turn_started_at/timestampValue", isoTime(now));
  d.set("fields/Queue_expires_at/timestampValue", isoTime(now + QUEUE_TURN_SECONDS));
  if (!patchDoc(QUEUE_PATH + "/" + e.id, d, "Queue_status,Queue_turn_started_at,Queue_expires_at")) return;
  Serial.println("⏱️ Queue turn: " + e.userId);

  String body = washerName + " ว่างแล้ว กรุณาเริ่มซักภายใน " + turnText() + " มิฉะนั้นคิวจะถูกยกเลิก";
  if (clothesStable) body += e.userId == previousUserId
      ? " (ผ้าของคุณจากรอบก่อนยังอยู่ในเครื่อง)"
      : " (ยังมีผ้าของผู้ใช้ก่อนหน้าอยู่ในเครื่อง แต่คุณเริ่มซักได้ตามปกติ)";
  notifyUser(e.userId, "ถึงคิวของคุณแล้ว! " + washerName, body, "queue");
}

void expireTurn(QueueEntry *q, int &n) {            // หมดเวลา → ลบคิว → คิวถัดไปขึ้นแทน
  QueueEntry e = q[0];
  // อ่านซ้ำก่อนลบ (L5): ผู้ใช้อาจเพิ่งกดเริ่มซัก (แอปลบคิวเองแล้ว) หรือจองใหม่ (เอกสารใหม่ id เดิม)
  String qPath = QUEUE_PATH + "/" + e.id;
  if (!Firebase.Firestore.getDocument(&fbdo, FIREBASE_PROJECT_ID, "", qPath.c_str(), "Queue_status,Queue_expires_at")) {
    Serial.println("ℹ️ Queue " + e.userId + " already gone → skip expire");
    return;
  }
  {
    FirebaseJson cur; cur.setJsonData(fbdo.payload());
    time_t exp = parseIso(jsonString(cur, "fields/Queue_expires_at/timestampValue"));
    if (jsonNumber(cur, "fields/Queue_status", -1) != QUEUE_ACTIVE || exp <= 0 || time(nullptr) <= exp) {
      Serial.println("ℹ️ Queue " + e.userId + " changed → skip expire");
      return;
    }
  }
  if (machineBusy) return;                          // เครื่องเพิ่งเริ่มซัก → ไม่ลบ
  if (!Firebase.Firestore.deleteDocument(&fbdo, FIREBASE_PROJECT_ID, "", qPath.c_str())) {
    Serial.println("❌ delete queue: " + fbdo.errorReason());
    return;
  }
  Serial.println("⌛ Queue expired: " + e.userId);
  clearActiveQueue(e.userId);
  for (int i = 1; i < n; i++) q[i - 1] = q[i];
  n--;
  syncQueueMeta(q, n);
  notifyUser(e.userId, "คิวของคุณถูกยกเลิก",
             "คุณไม่ได้เริ่มใช้งาน " + washerName + " ภายใน " + turnText() + " ระบบจึงยกเลิกคิวและให้คิวถัดไปใช้งานแทน",
             "queue");
}

// เครื่องต้องพักถึงเมื่อไร (0 = ไม่ต้องพัก) — สูตรเดียวกับแอป lib/usage_limit.dart
time_t restingUntil() {
  time_t now = time(nullptr);
  if (lastCycleEndAt <= 0 || lastCycleEndAt > now) return 0;          // ยังไม่เคยซัก / รอบล่าสุดยังไม่จบ
  long streak = now < lastCycleEndAt + REST_SECONDS ? runStreakSeconds : 0;  // ว่างครบเวลาพัก = นับใหม่
  if (streak <= 0 || streak + washDurationSec <= MAX_CONTINUOUS_SECONDS) return 0;
  return lastCycleEndAt + REST_SECONDS;
}

String hhmm(time_t t) {                  // เวลาไทย HH:MM
  t += 7 * 3600;
  struct tm tmv; gmtime_r(&t, &tmv);
  char buf[6]; snprintf(buf, sizeof(buf), "%02d:%02d", tmv.tm_hour, tmv.tm_min);
  return String(buf);
}

// ข้อความเวลาแบบสั้น เช่น "8 นาที" / "ไม่ถึง 1 นาที"
String minutesText(long secs) {
  if (secs < 60) return "ไม่ถึง 1 นาที";
  return String((secs + 59) / 60) + " นาที";
}

// ประมาณเวลาเริ่มซักของคิวที่ 1..count (รวมช่วงพัก) — สูตรเดียวกับแอป UsageLimit.project
void projectStarts(int count, time_t *out) {
  time_t now = time(nullptr);
  time_t lastEnd = lastCycleEndAt;
  if (machineBusy && washerFinishAt > now && (lastEnd <= 0 || washerFinishAt > lastEnd)) lastEnd = washerFinishAt;
  time_t t = now;
  if (lastEnd > t) t = lastEnd;                         // รอรอบปัจจุบันซักเสร็จ
  if (postWash && !machineBusy) {                       // กำลังรอเอาผ้าออก → นับเวลาที่เหลือด้วย
    unsigned long used = millis() - postWashStartedMs;
    if (used < CLOTHES_WAIT_TIMEOUT_MS) t = max(t, now + (time_t)((CLOTHES_WAIT_TIMEOUT_MS - used) / 1000));
  }
  long streak = (lastEnd > 0 && t < lastEnd + REST_SECONDS) ? runStreakSeconds : 0;
  for (int i = 0; i < count; i++) {
    if (streak > 0 && streak + washDurationSec > MAX_CONTINUOUS_SECONDS) {   // ต้องพักก่อนคิวนี้
      time_t restEnd = (lastEnd > 0 ? lastEnd : t) + REST_SECONDS;
      if (restEnd > t) t = restEnd;
      streak = 0;
    }
    out[i] = t;
    t += washDurationSec;
    lastEnd = t;
    streak += washDurationSec;
  }
}

// "อีกประมาณ 10 นาทีจะถึงคิว" → ทุกคิวที่รออยู่และ ETA ≤ NOTIFY_AHEAD_SECONDS (ครั้งเดียวต่อคิว: Queue_notified_ahead)
void notifyAheadTick(QueueEntry *q, int n) {
  time_t starts[MAX_QUEUE + 3];
  projectStarts(n, starts);
  time_t now = time(nullptr);
  bool idle = !machineBusy && !postWash && restingUntil() == 0;
  for (int i = 0; i < n; i++) {
    if (q[i].status != QUEUE_WAITING || q[i].notifiedAhead) continue;
    if (i == 0 && idle) continue;                       // จะถึงคิวทันที → ใช้แจ้งเตือน "ถึงคิว" แทน
    long left = (long)(starts[i] - now);
    if (left > NOTIFY_AHEAD_SECONDS) continue;
    FirebaseJson d;
    d.set("fields/Queue_notified_ahead/booleanValue", true);
    if (!patchDoc(QUEUE_PATH + "/" + q[i].id, d, "Queue_notified_ahead")) continue;
    q[i].notifiedAhead = true;
    Serial.printf("🔔 Ahead: #%d %s in %lds\n", i + 1, q[i].userId.c_str(), left);
    notifyUser(q[i].userId, "อีกประมาณ " + minutesText(max(0L, left)) + " จะถึงคิวของคุณ",
               washerName + " · คิวที่ " + String(i + 1) + " ซักได้ประมาณ " + hhmm(starts[i]) +
               " น. เตรียมตัวมาที่เครื่องได้เลย", "queue_soon");
  }
}

// "อีกประมาณ 10 นาทีจะซักเสร็จ" → คนที่กำลังซัก (ครั้งเดียวต่อรอบ)
void finishSoonTick() {
  if (!machineBusy || finishSoonNotified || !finishSoonEligible || washerFinishAt <= 0) return;
  long left = (long)(washerFinishAt - time(nullptr));
  if (left > NOTIFY_AHEAD_SECONDS || left <= 0) return;
  finishSoonNotified = true;
  notifyUser(cycleUserId, "อีกประมาณ " + minutesText(left) + " จะซักเสร็จ",
             washerName + " จะซักเสร็จประมาณ " + hhmm(washerFinishAt) + " น. เตรียมมารับผ้าได้เลย", "wash_soon");
}

void queueTick() {
  bool due = queueCount > 0 ? (millis() - lastQueueTickMs >= QUEUE_TICK_MS)
                            : (millis() - lastQueueResyncMs >= QUEUE_RESYNC_MS);
  if (!due) return;
  lastQueueTickMs = lastQueueResyncMs = millis();

  QueueEntry q[MAX_QUEUE + 3];
  int n = listQueue(q, MAX_QUEUE + 3);
  if (n < 0) return;
  syncQueueMeta(q, n);
  if (n == 0) return;
  notifyAheadTick(q, n);               // ทำทุกสถานะ (รวมตอนกำลังซัก)
  if (machineBusy || postWash) return; // เปิด/หมดเวลาคิว เฉพาะตอนเครื่องว่าง

  if (q[0].status == QUEUE_ACTIVE) {
    if (q[0].expiresAt > 0 && time(nullptr) > q[0].expiresAt) expireTurn(q, n);
    return;
  }
  time_t restUntil = restingUntil();
  if (restUntil > 0) {                  // ☕ เครื่องพัก → ยังไม่เปิดคิว (0 → 1) จนกว่าจะพักเสร็จ
    if (restNotifiedUntil != restUntil) {
      restNotifiedUntil = restUntil;
      Serial.println("☕ Machine resting until " + hhmm(restUntil) + " → queue waits");
      notifyUser(q[0].userId, "เครื่องกำลังพัก",
                 washerName + " ใช้งานต่อเนื่องครบกำหนดแล้ว ต้องพักถึง " + hhmm(restUntil) +
                 " น. พักเสร็จเราจะแจ้งให้มาเริ่มซัก", "queue");
    }
    return;
  }
  activateTurn(q[0]);   // 0 (waiting) → 1 (active)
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
  wetComp = false;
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
  wetComp = wetResidualKg > 0;          // ถังเปียก → หักน้ำค้างตอนตรวจผ้า
  wetCompSince = millis();
  Serial.println("⏹️ Cycle ended → checking load cell");
}

void finishCycleOnFirestore() {       // แอปไม่ได้ปิดรอบให้ → ESP32 ปิดเองเมื่อถึงเวลา
  FirebaseJson d;
  d.set("fields/Washer_status/integerValue", String(WASHER_READY));
  d.set("fields/Washer_command/integerValue", "0");
  // ฟิลด์ใน mask ที่ไม่มีใน data จะถูกลบ
  if (patchDoc(WASHER_PATH, d, "Washer_status,Washer_command,Washer_finish_time,Current_User_ID,Current_Usage_ID")) {
    Serial.println("✅ Finish time reached → ready");
    notifyUser(cycleUserId, "การซักผ้าเสร็จสิ้น",
               washerName + " ทำงานเสร็จสิ้นแล้ว กรุณานำผ้าออกภายใน " + graceText(), "wash");
  }
}

void notifyClothesLeft() {
  String w = weightText(weightKg);
  notifyUser(previousUserId, "กรุณานำผ้าออกจากเครื่อง",
             washerName + " ซักเสร็จเกิน " + graceText() + " แล้ว แต่ยังมีผ้าค้างอยู่ประมาณ " + w +
             " กรุณานำผ้าออกเพื่อให้ผู้ใช้คิวถัดไปใช้งาน", "clothes_left");
  notifyOwners("มีผ้าค้างในเครื่องซักผ้า",
               washerName + " ซักเสร็จแล้วแต่ผู้ใช้ยังไม่นำผ้าออก (ประมาณ " + w + ")", "clothes_left");

  QueueEntry q[MAX_QUEUE + 3];
  int n = listQueue(q, MAX_QUEUE + 3);
  if (n > 0 && q[0].userId != previousUserId) {   // คิวแรกเป็นเจ้าของผ้าเอง → ได้แจ้งเตือนด้านบนแล้ว
    notifyUser(q[0].userId, "ผ้าของผู้ใช้ก่อนหน้ายังอยู่ในเครื่อง",
               washerName + " ซักเสร็จแล้วแต่ยังมีผ้าของผู้ใช้ก่อนหน้า ระบบแจ้งเจ้าของผ้าแล้ว "
               "คุณยังสามารถเริ่มซักตามคิวได้ตามปกติ", "clothes_left");
  }
}

void postWashTick() {
  if (machineBusy) return;
  bool hasClothes = scaleOk && clothesStable;   // HX711 เสีย → ถือว่าไม่มีผ้า (ไม่ให้คิวค้าง)

  if (!postWash) {
    // เครื่องว่าง: Clothes_detected = "ตอนนี้มีผ้าอยู่ในเครื่อง" ให้แอปแสดง (ไม่แจ้งเตือน ไม่ล็อกเครื่อง)
    if (hasClothes != clothesDetectedRemote) setClothesDetected(hasClothes);
    return;
  }
  if (hasClothes) {
    if (!clothesDetectedRemote) setClothesDetected(true);   // แอปแสดง "มีผ้าอยู่ในเครื่อง" ทันทีที่ซักเสร็จ
    // ให้เวลาเอาผ้าออก (5 นาที / สาธิต 30 วิ) — ครบแล้วผ้ายังอยู่ → แจ้งเจ้าของผ้า + เจ้าของหอ + คิวถัดไป แล้วเดินคิวต่อ
    if (millis() - postWashStartedMs > CLOTHES_WAIT_TIMEOUT_MS) {
      if (!clothesNotified) {
        notifyClothesLeft();
        clothesNotified = true;
      }
      Serial.println("⚠️ Clothes still inside after grace → queue continues (machine not locked)");
      postWash = false;
    }
  } else {
    postWash = false;   // เอาผ้าออกแล้ว → queueTick เริ่มนับเวลาเข้าใช้งานให้คิวแรก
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
        "Dormitory_ID,Washer_name,Queue_count,Clothes_detected,"
        "Run_streak_seconds,Last_cycle_end_at,Washer_duration")) {
    Serial.println("❌ get WASHER: " + fbdo.errorReason());
    return;
  }
  FirebaseJson json; json.setJsonData(fbdo.payload());
  int command = jsonNumber(json, "fields/Washer_command", 0);
  int status = washerStatusOf(json);
  time_t finishAt = parseIso(jsonString(json, "fields/Washer_finish_time/timestampValue"));
  String currentUser = jsonString(json, "fields/Current_User_ID/stringValue");
  String usageId = jsonString(json, "fields/Current_Usage_ID/stringValue");
  String name = jsonString(json, "fields/Washer_name/stringValue");
  String dorm = jsonString(json, "fields/Dormitory_ID/stringValue");
  if (name.length()) washerName = name;
  if (dorm.length() && dorm != dormitoryId) { dormitoryId = dorm; ownersLoaded = false; }
  queueCount = jsonNumber(json, "fields/Queue_count", 0);
  clothesDetectedRemote = jsonBool(json, "fields/Clothes_detected");
  runStreakSeconds = jsonNumber(json, "fields/Run_streak_seconds", 0);
  lastCycleEndAt = parseIso(jsonString(json, "fields/Last_cycle_end_at/timestampValue"));
  {
    FirebaseJsonData d;
    json.get(d, "fields/Washer_duration/doubleValue");
    if (!d.success) json.get(d, "fields/Washer_duration/integerValue");
    if (d.success && d.stringValue.toFloat() > 0) washDurationSec = max(1L, (long)lroundf(d.stringValue.toFloat() * 60));
  }

  // ---------- คำสั่งจากแอป ----------
  if (command == 1 && status == WASHER_BUSY) {
    Serial.println("🔔 [Command] Start");
    FirebaseJson d; d.set("fields/Washer_command/integerValue", "0");
    if (patchDoc(WASHER_PATH, d, "Washer_command")) performStartSequence();
  } else if (command == 2) {
    Serial.println("🔔 [Command] Stop/Finish");
    FirebaseJson d;
    d.set("fields/Washer_command/integerValue", "0");
    d.set("fields/Washer_status/integerValue", String(WASHER_READY));
    if (patchDoc(WASHER_PATH, d, "Washer_command,Washer_status")) {
      performStopSequence();
      status = WASHER_READY;
    }
  } else if (command == 3) {
    Serial.println("🔔 [Command] Tare load cell");
    tareScale();
    FirebaseJson d; d.set("fields/Washer_command/integerValue", "0");
    patchDoc(WASHER_PATH, d, "Washer_command");
  }

  // ---------- สถานะรอบซัก ----------
  bool busy = status == WASHER_BUSY;
  if (firstPoll) {
    firstPoll = false;
    if (!busy && clothesDetectedRemote) {          // รีบูตระหว่างรอคนเอาผ้าออก
      postWash = true; clothesNotified = true; postWashStartedMs = millis();
    }
  }
  if (busy && !machineBusy) {
    onCycleStarted(currentUser, usageId);
    finishSoonNotified = false;
    finishSoonEligible = finishAt > 0 && (long)(finishAt - time(nullptr)) > NOTIFY_AHEAD_SECONDS;
  }
  washerFinishAt = busy ? finishAt : 0;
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
// วัด noise 10 วิ (ถังว่าง ห้ามแตะ) → คืนเกณฑ์มีผ้าที่แนะนำ (กรัม)
// ============================================================
float measureNoise() {
  Serial.println("กำลังวัด 10 วินาที... อย่าแตะเครื่อง");
  double sum = 0, sq = 0; float mn = 1e9, mx = -1e9; int n = 0;
  double fsum = 0, fsq = 0; int fn = 0;
  unsigned long t0 = millis();
  while (millis() - t0 < 10000) {
    float k = lastKgMed * 1000;
    sum += k; sq += (double)k * k; mn = min(mn, k); mx = max(mx, k); n++;
    if (fineCount >= FINE_N) { float f = fineKg * 1000; fsum += f; fsq += (double)f * f; fn++; }
    delay(100);
  }
  double sd = sqrt(max(0.0, sq / n - (sum / n) * (sum / n)));
  double fsd = fn ? sqrt(max(0.0, fsq / fn - (fsum / fn) * (fsum / fn))) : sd;
  float suggest = max(10.0, ceil(max(6 * fsd, (double)(mx - mn) / 2) / 5) * 5);
  Serial.printf("ค่าดิบ: เฉลี่ย %+.1f g · SD %.1f g · กว้าง %.1f g | ค่าละเอียด SD %.1f g\n", sum / n, sd, mx - mn, fsd);
  Serial.printf("👉 แนะนำ: th %.0f  (ของที่เบากว่านี้ตรวจไม่ได้)\n", suggest);
  return suggest;
}

// ============================================================
// คำสั่ง setup — ตั้งค่าหลังวางเครื่องซักผ้าบนโหลดเซลล์ (ทำทีละขั้นผ่าน Serial)
//   1) ถังว่าง → tare (ศูนย์ = รวมน้ำหนักตัวเครื่อง)
//   2) ใส่ของรู้น้ำหนัก → คาลิเบรต + ตรวจทิศสายอัตโนมัติ (factor ติดลบได้)
//   3) เอาของออก → วัด noise แล้วตั้งเกณฑ์ "มีผ้า" ให้
// ค่าทั้งหมดบันทึกใน flash · ระหว่างตั้งค่าไม่ตัดสินมีผ้า (ไม่ส่ง Clothes_detected / ไม่แจ้งเตือน)
// ============================================================
void setupPrompt() {
  switch (setupStep) {
    case 1:
      Serial.println("\n🧺 ตั้งค่าเครื่องบนโหลดเซลล์ (1/3)");
      Serial.println("   วางเครื่องซักผ้าบนโหลดเซลล์ให้ครบ 4 ขา · ถังว่าง (ไม่มีผ้า/น้ำ) · ห้ามแตะหรือพิงเครื่อง");
      Serial.println("   พร้อมแล้วพิมพ์ ok   (ยกเลิก: cancel)");
      break;
    case 2:
      Serial.println("\n🧺 (2/3) ใส่ของที่รู้น้ำหนักลงในถัง อย่างน้อย 1 kg (เช่น ขวดน้ำ 1.5 L × 4 ≈ 6 kg) แล้วปล่อยมือ");
      Serial.println("   พิมพ์น้ำหนักเป็น kg เช่น 6");
      Serial.println("   ไม่รู้น้ำหนัก → ใส่ของหนัก ≥ 1 kg แล้วพิมพ์ any (แก้ทิศอย่างเดียว ใช้ factor เดิม)");
      break;
    case 3:
      Serial.println("\n🧺 (3/3) เอาของออกจากถังให้หมด · ห้ามแตะเครื่อง แล้วพิมพ์ ok");
      Serial.println("   ระบบจะวัด noise 10 วินาที แล้วตั้งเกณฑ์ \"มีผ้า\" ให้");
      break;
  }
}

void endScaleSetup(bool done) {
  setupStep = 0;
  hxCount = 0; fineCount = 0; weightInit = false; zeroRefMs = 0;   // เริ่มเก็บค่าใหม่ด้วย offset/factor ใหม่
  clothesRawChangedAt = millis();
  scaleSetupActive = false;
  if (!done) Serial.println("↩️ ยกเลิกการตั้งค่า (ขั้นที่ทำไปแล้วบันทึกไว้แล้ว)");
}

void startScaleSetup() {
  if (!USE_LOADCELL) { Serial.println("Load cell: disabled (USE_LOADCELL = false)"); return; }
  if (machineBusy) { Serial.println("❌ เครื่องกำลังซัก — รอให้จบรอบก่อนค่อย setup"); return; }
  scaleSetupActive = true;
  setupStep = 1;
  setupPrompt();
}

bool readRawNow(long &v) {
  xSemaphoreTake(scaleMutex, portMAX_DELAY);
  bool ok = readRawBlocking(v, 15);
  xSemaphoreGive(scaleMutex);
  if (!ok) Serial.println("❌ อ่าน HX711 ไม่ได้ (ตรวจสาย DT=19 SCK=18)");
  return ok;
}

void handleSetupInput(const String &in) {
  if (in == "cancel") { endScaleSetup(false); return; }

  if (setupStep == 1) {
    if (in != "ok") { setupPrompt(); return; }
    if (!tareScale()) { endScaleSetup(false); return; }
    Serial.println("   ✅ ตั้งศูนย์แล้ว (รวมน้ำหนักตัวเครื่อง)");
    setupStep = 2;
    setupPrompt();
    return;
  }

  if (setupStep == 2) {
    float kg = in.toFloat();
    if (in != "any" && kg <= 0) { Serial.println("❌ พิมพ์น้ำหนักเป็น kg เช่น 6 หรือพิมพ์ any"); return; }
    delay(1500);                         // รอของในถังนิ่ง
    long v;
    if (!readRawNow(v)) return;
    long diff = v - hxOffset;
    if (labs(diff) < 1000) {
      Serial.println("❌ ค่าแทบไม่เปลี่ยน — ใส่ของหนักขึ้น (≥ 1 kg) หรือตรวจสายโหลดเซลล์ แล้วพิมพ์ใหม่");
      return;
    }
    if (in == "any") {
      if ((diff > 0) != (hxFactor > 0)) {
        hxFactor = -hxFactor;
        Serial.println("🔄 โหลดเซลล์ต่อกลับทิศ → กลับเครื่องหมาย factor ให้แล้ว (ไม่ต้องสลับสาย)");
      } else {
        Serial.println("✅ ทิศโหลดเซลล์ถูกต้อง");
      }
      Serial.printf("   ของในถังอ่านได้ประมาณ %.2f kg (ถ้าไม่ตรง ให้ setup ใหม่ด้วยของที่รู้น้ำหนัก)\n", diff / hxFactor);
    } else {
      hxFactor = diff / kg;
      Serial.printf("✅ factor = %.1f ค่าดิบ/kg%s\n", hxFactor,
                    hxFactor < 0 ? " · โหลดเซลล์ต่อกลับทิศ ชดเชยให้แล้ว (ไม่ต้องสลับสาย)" : "");
    }
    prefs.begin("washer", false);
    prefs.putFloat("hxFactor", hxFactor);
    prefs.end();
    hxCount = 0; fineCount = 0; weightInit = false;
    setupStep = 3;
    setupPrompt();
    return;
  }

  if (setupStep == 3) {
    if (in != "ok") { setupPrompt(); return; }
    long v;
    if (!readRawNow(v)) return;
    float emptyKg = (v - hxOffset) / hxFactor;
    if (fabs(emptyKg) > 0.2f) {
      Serial.printf("⚠️ ถังว่างแต่อ่านได้ %+.0f g — เครื่องอาจถูกขยับระหว่างตั้งค่า → พิมพ์ setup ทำใหม่ได้\n", emptyKg * 1000);
    }
    delay(3500);                         // ให้ค่าละเอียด (เฉลี่ย ~3 วิ) เป็นค่าถังว่าง
    // เผื่อ 1.5 เท่าของ noise (โหลดเซลล์รับเครื่องทั้งตัว ค่าแกว่ง/ลอยมากกว่าตอนวัด) · ต่ำสุด CLOTHES_MIN_G
    float th = constrain(ceilf(measureNoise() * 1.5f / 5.0f) * 5.0f, CLOTHES_MIN_G, 500.0f);
    clothesOnKg = th / 1000.0f;
    clothesOffKg = clothesOnKg / 2;
    prefs.begin("washer", false);
    prefs.putFloat("clothOnG", th);
    prefs.end();
    Serial.printf("\n✅ ตั้งค่าเสร็จ · factor %.1f ค่าดิบ/kg · มีผ้าเมื่อ ≥ %.0f g (บันทึกแล้ว)\n", hxFactor, th);
    if (th > 60) Serial.println("ℹ️ เกณฑ์เกิน 60 g = ถุงเท้า 1 ข้างอาจจับไม่ได้ — ตรวจว่าเครื่องวางนิ่ง ขาไม่โยก โหลดเซลล์ทั้ง 4 ตัวรับน้ำหนัก");
    Serial.println("   ปรับเองได้: th <กรัม> · ขึ้นมีผ้าค้างทั้งที่ถังว่าง → tare แล้ว th สูงขึ้น");
    Serial.println("👉 ทดสอบ: วางผ้า → ควรเห็น 👕 Clothes DETECTED · หลังซักรอบเปล่ารอบแรก พิมพ์ wet ภายใน 30 วิ");
    endScaleSetup(true);
  }
}

// ============================================================
// Serial commands (ทดสอบ)
// ============================================================
void handleSerial() {
  if (Serial.available() <= 0) return;
  String cmd = Serial.readStringUntil('\n');
  cmd.trim(); cmd.toLowerCase();
  if (setupStep) { handleSetupInput(cmd); return; }   // กำลังทำคำสั่ง setup
  if (cmd == "status") {
    Serial.printf("I: %.3f A | P: %.1f W | Flow: %.2f L/min | Cycle water: %.2f L\n",
                  currentA, powerW, flowLpm, cycleWaterL);
    if (USE_LOADCELL) Serial.printf("Weight: %.2f kg | Clothes: %s\n", weightKg, clothesStable ? "YES" : "no");
    else Serial.println("Load cell: disabled");
    Serial.printf("Busy: %d | PostWash: %d | Queue: %d | WiFi: %d | Firebase: %d\n",
                  machineBusy, postWash, queueCount, WiFi.status() == WL_CONNECTED, Firebase.ready());
  } else if (cmd == "setup") {
    startScaleSetup();
  } else if (cmd == "tare") {
    tareScale();
  } else if (cmd.startsWith("cal")) {
    calibrateScale(cmd.substring(3).toFloat());
  } else if (cmd == "scale") {
    if (!USE_LOADCELL) { Serial.println("Load cell: disabled"); return; }
    long raw = hxCount ? hxBuf[(hxIdx + WEIGHT_MEDIAN_N - 1) % WEIGHT_MEDIAN_N] : 0;
    Serial.printf("HX711 ok=%d raw=%ld offset=%ld factor=%.1f\n", scaleOk, raw, hxOffset, hxFactor);
    Serial.printf("ละเอียด %+.1f g (±%.1f g, %s) · แสดง %.0f g · มีผ้า=%d\n",
                  fineKg * 1000, fineStdKg * 1000, fineStable() ? "นิ่ง" : "ไม่นิ่ง", weightKg * 1000, clothesStable);
    Serial.printf("เกณฑ์มีผ้า %.0f g / ไม่มีผ้า %.0f g · น้ำค้างหลังซัก %.0f g (%s)\n",
                  clothesOnKg * 1000, clothesOffKg * 1000, wetResidualKg * 1000, wetComp ? "กำลังหัก" : "ไม่หัก");
  } else if (cmd.startsWith("th")) {             // th 30 = มีผ้าเมื่อ ≥ 30 กรัม
    float g = cmd.substring(2).toFloat();
    if (g < 5 || g > 1000) { Serial.println("❌ ใช้ th <กรัม> เช่น th 30 (5–1000)"); return; }
    clothesOnKg = g / 1000.0f; clothesOffKg = clothesOnKg / 2;
    prefs.begin("washer", false); prefs.putFloat("clothOnG", g); prefs.end();
    Serial.printf("✅ มีผ้าเมื่อ ≥ %.0f g · ไม่มีผ้าเมื่อ ≤ %.0f g (บันทึกแล้ว)\n", g, g / 2);
  } else if (cmd.startsWith("wet")) {            // wet = วัดน้ำค้างตอนนี้ (หลังซักรอบเปล่า) · wet 120 = ตั้งเอง · wet 0 = ปิด
    String arg = cmd.substring(3); arg.trim();
    float g = arg.length() ? arg.toFloat() : fineKg * 1000;   // ค่าละเอียดเทียบกับ tare ตอนถังแห้ง
    if (g < 0) g = 0;
    wetResidualKg = g / 1000.0f;
    prefs.begin("washer", false); prefs.putFloat("wetG", g); prefs.end();
    Serial.printf("✅ น้ำค้างหลังซัก = %.0f g (บันทึกแล้ว)\n", g);
  } else if (cmd == "noise") {                   // วัด noise 10 วิ ตอนถังว่าง → แนะนำเกณฑ์
    if (!USE_LOADCELL) { Serial.println("Load cell: disabled"); return; }
    measureNoise();
  } else if (cmd == "start") {
    performStartSequence();      // ทดสอบรีเลย์เท่านั้น (ไม่เปลี่ยนสถานะใน Firestore)
  } else if (cmd == "stop") {
    performStopSequence();
  } else if (cmd == "r1") {
    Serial.println("Relay POWER (GPIO33) 1s"); pressRelay(PIN_RELAY_POWER, 1000);
  } else if (cmd == "r2") {
    Serial.println("Relay START (GPIO32) 1s"); pressRelay(PIN_RELAY_START, 1000);
  } else if (cmd == "r3") {
    Serial.println("Relay ปรับรอบซัก (GPIO25) 1 ครั้ง"); pressRelay(PIN_RELAY_WASH, MODE_PRESS_MS);
  } else if (cmd == "r4") {
    Serial.println("Relay ปรับรอบปั่น (GPIO26) 1 ครั้ง"); pressRelay(PIN_RELAY_SPIN, MODE_PRESS_MS);
  } else if (cmd == "mode") {
    setFastestMode();            // ทดสอบตั้งโหมด (เปิดเครื่องไว้ก่อน ยังไม่กดเริ่ม)
  } else if (cmd.length()) {
    Serial.println("Commands: status | setup | scale | noise | tare | cal <kg> | th <g> | wet [g] | start | stop | mode | r1 | r2 | r3 | r4");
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
  const int relayPins[] = {PIN_RELAY_POWER, PIN_RELAY_START, PIN_RELAY_WASH, PIN_RELAY_SPIN};
  for (int pin : relayPins) {
    relayOff(pin);
    pinMode(pin, OUTPUT);
    relayOff(pin);
  }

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
  Serial.println("Commands: status | setup | scale | noise | tare | cal <kg> | th <g> | wet [g] | start | stop | mode | r1 | r2 | r3 | r4");
}

void loop() {
  handleSerial();                    // updateWeight() อยู่ใน scaleTask แล้ว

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
  if (clothesChanged) {              // ผ้าเปลี่ยน → ส่ง RTDB ทันที (Firestore ส่งใน postWashTick ด้านล่าง)
    clothesChanged = false;
    publishRealtime();
  }

  if (lastPollMs == 0 || millis() - lastPollMs >= POLL_INTERVAL_MS) {
    lastPollMs = millis();
    pollWasher();
  }
  heartbeat();
  postWashTick();
  finishSoonTick();
  queueTick();
  historyTick();
}

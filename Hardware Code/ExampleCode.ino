/*
 * โค้ดรวม: วัดกระแส AC (ACS712-30A) + วัดอัตราการไหลของน้ำ (YF-S201) สำหรับ ESP32
 * รองรับคำสั่ง: start, pause, resume, stop
 */

#include <Arduino.h>

// ==========================================
// --- 1. ตั้งค่า Water Flow Sensor (YF-S201) ---
// ==========================================
const uint8_t FLOW_SENSOR_PIN = 27;
float HZ_PER_LPM = 7.5;
const unsigned long DEBOUNCE_US = 2000;
const unsigned long MAX_GAP_US  = 500000;
const uint8_t       MIN_STREAK  = 5;

volatile unsigned long pulseCount = 0;
volatile unsigned long lastPulseMicros = 0;
volatile uint8_t streak = 0;
portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;
unsigned long lastTime = 0;

// ==========================================
// --- 2. ตั้งค่า Current Sensor (ACS712 30A) ---
// ==========================================
const int ACS712_PIN = 34;       
const float VREF = 3.3;          
const int ADC_MAX = 4095;        
const float DIVIDER_RATIO = 1.5; 
const float SENSITIVITY = 0.066; 
const float AC_VOLTAGE = 220.0;  

bool isLogging = false;
uint32_t totalSeconds = 0;


// --- ฟังก์ชัน Interrupt สำหรับนับพัลส์น้ำ ---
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

// --- ฟังก์ชันสำหรับหาค่ากระแสไฟสลับ (AC RMS) ใช้เวลา 1000ms ---
float getAC_CurrentRMS() {
  uint32_t start_time = millis();
  uint64_t sumSquare = 0; 
  uint64_t sum = 0;       
  uint32_t sampleCount = 0;
  
  while((millis() - start_time) < 1000) {
    int rawValue = analogRead(ACS712_PIN);
    sum += rawValue;
    sumSquare += (uint64_t)rawValue * rawValue;
    sampleCount++;
  }
  
  float mean = (float)sum / sampleCount;
  float meanSquare = (float)sumSquare / sampleCount;
  float variance = meanSquare - (mean * mean);
  
  if (variance < 0) variance = 0;
  
  float rmsADC = sqrt(variance);
  float rmsVoltageESP = (rmsADC / (float)ADC_MAX) * VREF;
  float rmsVoltageSensor = rmsVoltageESP * DIVIDER_RATIO;
  float I_rms = rmsVoltageSensor / SENSITIVITY;
  
  if (I_rms < 0.3) { 
    I_rms = 0.0;
  }
  
  return I_rms;
}


void setup() {
  Serial.begin(115200);
  
  // Setup Current Sensor
  analogSetPinAttenuation(ACS712_PIN, ADC_11db);
  
  // Setup Flow Sensor
  pinMode(FLOW_SENSOR_PIN, INPUT);               
  attachInterrupt(digitalPinToInterrupt(FLOW_SENSOR_PIN), countPulse, FALLING);

  Serial.println("=========================================");
  Serial.println("System Ready: Flow & Current Sensor");
  Serial.println("Baud Rate: 115200");
  Serial.println("Commands:");
  Serial.println("  'start'  -> เริ่มจับค่าใหม่");
  Serial.println("  'pause'  -> หยุดชั่วคราว");
  Serial.println("  'resume' -> ทำงานต่อจากเวลาเดิม");
  Serial.println("  'stop'   -> หยุดจับค่า");
  Serial.println("=========================================");
}

void loop() {
  // === ตรวจสอบคำสั่ง Serial ===
  if (Serial.available() > 0) {
    String command = Serial.readStringUntil('\n'); 
    command.trim();         
    command.toLowerCase();  
    
    if (command == "start") {
      isLogging = true;
      totalSeconds = 0;
      
      // รีเซ็ตพัลส์และเวลาของ Flow Sensor
      portENTER_CRITICAL(&mux);
      pulseCount = 0;
      portEXIT_CRITICAL(&mux);
      lastTime = millis();
      
      Serial.println("\n--- START MEASURING ---");
    } 
    else if (command == "pause") {
      isLogging = false;
      Serial.println("\n--- PAUSED ---");
    }
    else if (command == "resume") {
      isLogging = true;
      
      // รีเซ็ตพัลส์และเวลาใหม่กันพัลส์ตกค้างช่วงหยุด
      portENTER_CRITICAL(&mux);
      pulseCount = 0;
      portEXIT_CRITICAL(&mux);
      lastTime = millis();
      
      Serial.println("\n--- RESUMED ---");
    }
    else if (command == "stop") {
      isLogging = false;
      Serial.println("\n--- STOP MEASURING ---");
    }
  }

  // === อ่านค่าและแสดงผลเมื่อระบบทำงาน ===
  if (isLogging) {
    // 1. อ่านค่ากระแส (กินเวลา 1 วินาทีพอดี)
    float current_A = getAC_CurrentRMS();
    float power_W = AC_VOLTAGE * current_A;

    // 2. คำนวณอัตราการไหล (พัลส์ถูกนับขนานกันมาตลอด 1 วินาทีด้วย Interrupt)
    unsigned long now = millis();
    float elapsed = (now - lastTime) / 1000.0; // หาระยะเวลาจริงที่ผ่านไป (ประมาณ 1.0 วิ)
    lastTime = now;

    portENTER_CRITICAL(&mux);
    unsigned long pulses = pulseCount;
    pulseCount = 0;
    portEXIT_CRITICAL(&mux);

    float freqHz  = pulses / elapsed;
    float flowLpm = freqHz / HZ_PER_LPM;

    totalSeconds++; // นับเวลาเพิ่ม 1 วินาที

    // 3. แสดงผลรวบยอด
    Serial.printf("Time: %lu s | V: %.0f V | I: %.3f A | P: %.2f W | Flow: %.2f L/min\n", 
                  totalSeconds, AC_VOLTAGE, current_A, power_W, flowLpm);
  }
}
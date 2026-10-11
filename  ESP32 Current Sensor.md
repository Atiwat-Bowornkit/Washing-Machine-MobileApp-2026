
```cpp
#include <Arduino.h>

// ===== การตั้งค่า =====
const int   CURRENT_PIN        = 34;       // ขาสัญญาณจาก ACS712 (ADC1, input-only)
const float SENSITIVITY_V_PER_A = 0.066f;  // ACS712-30A = 66 mV/A
const float DIVIDER_RATIO      = 0.6667f;  // R2/(R1+R2) = 20k/(10k+20k)
const int   SAMPLE_WINDOW_MS   = 200;      // 200 ms = 10 รอบที่ 50 Hz (12 รอบที่ 60 Hz)
const float NOISE_FLOOR_A      = 0.15f;    // ต่ำกว่านี้ถือว่าเป็น 0 A
float noiseBaselineA = 0;                  // noise ขณะไม่มีโหลด (วัดตอนเปิดเครื่อง)
const unsigned long PRINT_INTERVAL_MS = 1000;

// วัดกระแส AC (RMS) ในหน่วยแอมป์
// ใช้ค่าเฉลี่ยของแต่ละช่วงเป็นจุดศูนย์ (ชดเชย offset ~2.5V อัตโนมัติ)
float readCurrentRMS(float &avgSensorMv) {
  const unsigned long startUs = micros();
  const unsigned long windowUs = SAMPLE_WINDOW_MS * 1000UL;

  double sum = 0, sumSq = 0;
  uint32_t n = 0;

  while (micros() - startUs < windowUs) {
    // analogReadMilliVolts ใช้ค่า calibration ของชิป → แม่นกว่า analogRead
    // แล้วหารด้วย DIVIDER_RATIO เพื่อย้อนกลับเป็นแรงดันที่ขา OUT จริง (mV)
    double mv = analogReadMilliVolts(CURRENT_PIN) / DIVIDER_RATIO;
    sum += mv;
    sumSq += mv * mv;
    n++;
  }

  if (n == 0) return 0;

  double mean = sum / n;                       // ≈ จุดศูนย์ (offset)
  double variance = (sumSq / n) - (mean * mean);
  if (variance < 0) variance = 0;
  double rmsMv = sqrt(variance);               // RMS ของส่วน AC

  avgSensorMv = (float)mean;
  return (float)(rmsMv / 1000.0 / SENSITIVITY_V_PER_A);
}

void setup() {
  Serial.begin(115200);
  pinMode(CURRENT_PIN, INPUT);
  analogSetPinAttenuation(CURRENT_PIN, ADC_11db);  // ช่วงอ่าน ~0 - 3.3V

  Serial.println();
  Serial.println("=== ACS712-30A Current Sensor Test (GPIO34) ===");
  Serial.println("ตอนนี้ไม่ควรมีโหลดต่ออยู่ เพื่อดูค่า offset ที่ขา OUT (ควรอยู่ราว 2500 mV)");
  delay(1000);

  // วัด noise ตอนไม่มีโหลด 10 ครั้งแล้วเฉลี่ย (ต้องไม่มีไฟผ่านเซนเซอร์ตอนนี้)
  float tmp, acc = 0;
  for (int i = 0; i < 10; i++) acc += readCurrentRMS(tmp);
  noiseBaselineA = acc / 10;
  Serial.printf("Noise baseline: %.3f A (หักออกจากค่าที่อ่านอัตโนมัติ)\n", noiseBaselineA);
}

void loop() {
  static unsigned long lastPrint = 0;

  float offsetMv = 0;
  float amps = readCurrentRMS(offsetMv);
  // หัก noise แบบ quadrature (noise กับสัญญาณจริงเป็นอิสระต่อกัน)
  amps = sqrtf(fmaxf(amps * amps - noiseBaselineA * noiseBaselineA, 0));
  if (amps < NOISE_FLOOR_A) amps = 0;

  if (millis() - lastPrint >= PRINT_INTERVAL_MS) {
    lastPrint = millis();
    Serial.printf("Offset (OUT): %7.1f mV | Current: %6.3f A (RMS)", offsetMv, amps);
    Serial.printf(" | Power @230V ≈ %6.1f W\n", amps * 230.0f);
  }
}
```

## วิธีทดสอบ

1. อัปโหลดโค้ด เปิด Serial Monitor ที่ **115200 baud**
2. **ตอนยังไม่มีโหลด**: ค่า `Offset` ควรอยู่ราว 2400–2600 mV และ `Current` ควรเป็น 0 A
   - ถ้า offset ผิดไปมาก แสดงว่าวงจรแบ่งแรงดันหรือจ่ายไฟ 5V ไม่ถูกต้อง
3. **ต่อโหลดที่รู้กำลังไฟ** (เช่น หลอดไฟ/เครื่องทำน้ำร้อน) แล้วเทียบกับ I = P / V
   - เช่น โหลด 100 W ที่ 230 V ≈ 0.43 A
4. ถ้าค่าคลาดเคลื่อน ให้เทียบกับมัลติมิเตอร์แบบ clamp แล้วปรับ `SENSITIVITY_V_PER_A` หรือ `DIVIDER_RATIO`

## หมายเหตุ

- โค้ดนี้วัดกระแส **AC (RMS)** ใช้ค่าเฉลี่ยในแต่ละช่วง 200 ms เป็นจุดศูนย์ จึงไม่ต้อง calibrate offset ด้วยมือ ถ้าจะวัดกระแส DC ให้ใช้ `mean - offset` แทน RMS
- ACS712-30A ความละเอียดต่ำ (66 mV/A) กระแสต่ำกว่าราว 0.1–0.2 A จะแยกจาก noise ได้ยาก จึงตั้ง `NOISE_FLOOR_A` ไว้ที่ 0.10 A
- ถ้าจะนำไปตรวจว่าเครื่องซักผ้ากำลังทำงานหรือไม่ ให้ใช้เกณฑ์กระแส (เช่น > 0.5 A = เครื่องทำงาน) แล้วต่อยอดเข้ากับ [ESP32 Code](ESP32 Code)

## โค้ดวินิจฉัย noise (ใช้เมื่อค่าไม่เป็น 0 ทั้งที่ไม่มีโหลด)

อัปโหลดโค้ดนี้แทนโค้ดหลักชั่วคราว จะแสดงค่า min / max / peak-to-peak และความถี่โดยประมาณของสัญญาณที่ขา OUT (ก่อนผ่านตัวแบ่งแรงดัน)

```cpp
#include <Arduino.h>

const int   CURRENT_PIN   = 34;
const float DIVIDER_RATIO = 0.6667f;
const int   N             = 2000;      // จำนวน sample ต่อรอบ
static uint16_t mv[N];

void setup() {
  Serial.begin(115200);
  pinMode(CURRENT_PIN, INPUT);
  analogSetPinAttenuation(CURRENT_PIN, ADC_11db);
}

void loop() {
  unsigned long t0 = micros();
  for (int i = 0; i < N; i++) mv[i] = analogReadMilliVolts(CURRENT_PIN);
  unsigned long dt = micros() - t0;

  double sum = 0;
  uint16_t mn = 65535, mx = 0;
  for (int i = 0; i < N; i++) {
    sum += mv[i];
    if (mv[i] < mn) mn = mv[i];
    if (mv[i] > mx) mx = mv[i];
  }
  float mean = sum / N;

  // นับจำนวนครั้งที่สัญญาณตัดผ่านค่าเฉลี่ย (ขาขึ้น) เพื่อประมาณความถี่
  // ใช้ hysteresis เล็กน้อยกัน noise เล็กๆ
  int crossings = 0;
  bool below = mv[0] < mean;
  for (int i = 1; i < N; i++) {
    if (below && mv[i] > mean + 5) { crossings++; below = false; }
    else if (!below && mv[i] < mean - 5) { below = true; }
  }
  float sampleRate = N * 1e6f / dt;
  float freq = crossings * sampleRate / N;

  Serial.printf("mean=%.0f mV | min=%u max=%u | p-p(pin)=%u mV (OUT=%.0f mV) | rate=%.0f Hz | freq~%.1f Hz\n",
                mean, mn, mx, mx - mn, (mx - mn) / DIVIDER_RATIO, sampleRate, freq);
  delay(1000);
}
```

## วิธีอ่านผล

| ผลที่ได้ | ความหมาย | วิธีแก้ |
|---|---|---|
| freq ≈ 50 Hz (หรือ 60) | ไฟ AC รบกวนเข้าสายสัญญาณ | แยกสายสัญญาณให้ห่างสาย AC, ใช้สายสั้น/หุ้มฉนวน, ต่อ 0.1 µF คร่อม GPIO34–GND |
| freq สูง (หลาย kHz) หรือสุ่ม ค่า p-p ใหญ่ | ripple จากบัคคอนเวอร์เตอร์ / ไฟ 5V ไม่นิ่ง | ต่อ 10 µF + 0.1 µF คร่อม 5V–GND ที่โมดูล ACS712, ลองจ่าย 5V จากแหล่งอื่น (USB/แบตเตอรี่) |
| p-p ต่ำ (< 20 mV) | สัญญาณนิ่ง ปัญหาอยู่ที่ส่วนคำนวณ | แจ้งผลมาให้ดู |
| p-p ใหญ่แต่ freq ไม่เป็นระเบียบ | ขา GPIO34 รับ noise จากการต่อสายหลวม / ไม่มี GND ร่วม | ตรวจสาย GND ระหว่าง ACS712 กับ ESP32 ให้แน่น |

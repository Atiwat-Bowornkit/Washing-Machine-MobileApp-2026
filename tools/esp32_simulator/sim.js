/**
 * sim.js — ตัวจำลอง ESP32 (ใช้ทดสอบแอปตอนไม่มีบอร์ด)
 *
 *   cd tools/esp32_simulator
 *   node sim.js                     ใช้เครื่องแรกที่เจอใน WASHER
 *   node sim.js --washer <ID>       ระบุเครื่อง
 *
 * ⚠️ ห้ามรันพร้อมกับ ESP32 จริง (จะทำงานซ้อนกัน)
 * ใช้ firebase-admin + serviceAccountKey.json จาก ../firestore_migration (ไม่ต้อง npm install เพิ่ม)
 *
 * ทำตามตรรกะเดียวกับ Hardware Code/Sakphajao_ESP32/Sakphajao_ESP32.ino:
 *   - heartbeat Washer_last_seen ทุก 30 วิ (แอปไม่ขึ้น "ขาดการเชื่อมต่อ")
 *   - Washer_command 1/2/3 · ปิดรอบเมื่อเลยเวลาซักเสร็จ 10 วิ · แจ้ง "การซักผ้าเสร็จสิ้น"
 *   - คิว: เรียงลำดับ + Queue_count · เปิดคิว (0→1) · หมดเวลา → ลบ (อ่านซ้ำก่อนลบ) + ล้าง Active_queues
 *   - พักเครื่อง (ใช้ต่อเนื่องเกินกำหนด) → ไม่เปิดคิว + แจ้งคิวแรกครั้งเดียว
 *   - แจ้ง "อีกประมาณ X จะถึงคิว" ทุกคิว (Queue_notified_ahead) · "อีกประมาณ X จะซักเสร็จ"
 *   - เวลาเอาผ้าออกหลังซักเสร็จ → ครบแล้วผ้ายังอยู่ แจ้งเจ้าของผ้า + เจ้าของหอ + คิวถัดไป
 *   - Clothes_detected + RTDB washers/{id} (current / water_flow / load_cell) ทุก 1 วิ
 *   - แจ้งเตือน: NOTIFICATION ในแอป + FCM push (ถ้าผู้ใช้มี FCM_token)
 * ไม่ได้จำลอง: SENSOR_HISTORY, สรุปเซนเซอร์ลง USAGE_HISTORY
 */
const fs = require('fs');
const path = require('path');
const readline = require('readline');

const MIG = path.join(__dirname, '../firestore_migration');
module.paths.push(path.join(MIG, 'node_modules'));
const admin = require('firebase-admin');

// ---------- ค่าจากแอป (lib/constants.dart) ----------
const constants = fs.readFileSync(path.join(__dirname, '../../lib/constants.dart'), 'utf8');
const DEMO = /static const bool demoMode = true/.test(constants);
const RTDB_URL = (constants.match(/rtdbUrl =\s*'([^']+)'/) || [])[1];

const TURN = DEMO ? 60 : 10 * 60;            // วินาที เวลาเข้าใช้งานเมื่อถึงคิว
const GRACE = DEMO ? 30 : 5 * 60;            // เวลาเอาผ้าออก
const AHEAD = DEMO ? 30 : 10 * 60;           // แจ้งล่วงหน้า
const MAX_CONTINUOUS = DEMO ? 3 * 60 : 5 * 3600;
const REST = DEMO ? 60 : 30 * 60;
const HEARTBEAT_MS = 30000, POLL_MS = 2000, QUEUE_TICK_MS = 3000, FINISH_GRACE = 10;
const MAX_QUEUE = 5;
const READY = 0, BUSY = 1, MAINTENANCE = 2, OFFLINE = 3;
const Q_WAITING = 0, Q_ACTIVE = 1;

const serviceAccount = require(path.join(MIG, 'serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount), databaseURL: RTDB_URL });
const db = admin.firestore();
const rtdb = admin.database();
const FV = admin.firestore.FieldValue;
const TS = admin.firestore.Timestamp;

// ---------- สถานะ ----------
let WASHER_ID = (process.argv.find((a, i) => process.argv[i - 1] === '--washer')) || null;
let washerRef, queueCol;
const st = {
  online: true, machineBusy: false, firstPoll: true,
  cycleUserId: '', cycleUsageId: '', finishAt: 0, previousUserId: '',
  postWash: false, postWashStartedAt: 0, clothesNotified: false,
  clothes: false, weightKg: 0, thresholdG: 30,
  name: 'เครื่องซักผ้า', dormId: '', queueCount: 0, clothesRemote: false,
  runStreak: 0, lastCycleEnd: 0, durationSec: 30 * 60,
  restNotifiedUntil: 0, finishSoonEligible: false, finishSoonNotified: false,
  lastHeartbeat: 0, lastPoll: 0, lastQueueTick: 0,
};

const now = () => Math.floor(Date.now() / 1000);
const tsSec = v => (v && typeof v.toDate === 'function') ? Math.floor(v.toDate().getTime() / 1000) : 0;
const hhmm = s => new Date(s * 1000).toLocaleTimeString('th-TH', { hour: '2-digit', minute: '2-digit', hour12: false, timeZone: 'Asia/Bangkok' });
const dur = s => s % 60 === 0 ? `${s / 60} นาที` : `${s} วินาที`;
const minutesText = s => s < 60 ? 'ไม่ถึง 1 นาที' : `${Math.ceil(s / 60)} นาที`;
const log = (...a) => console.log(`[${new Date().toLocaleTimeString('th-TH', { hour12: false })}]`, ...a);
function statusOf(v) {
  if (typeof v === 'number') return v;
  if (typeof v === 'string') {
    if (/^\d+$/.test(v.trim())) return Number(v);
    return { busy: BUSY, maintenance: MAINTENANCE, offline: OFFLINE }[v.trim()] ?? READY;
  }
  return READY;
}

// ---------- แจ้งเตือน ----------
async function notifyTarget(col, id, title, body, type) {
  if (!id) return;
  try {
    const ref = db.collection(col).doc(id);
    const data = { title, subtitle: body, type, is_unread: true, created_at: TS.now(), Washer_ID: WASHER_ID };
    if (st.dormId) data.Dormitory_ID = st.dormId;
    await ref.collection('NOTIFICATION').add(data);
    const token = (await ref.get()).get('FCM_token');
    if (typeof token === 'string' && token.length > 10) {
      await admin.messaging().send({ token, notification: { title, body }, data: { type, Washer_ID: WASHER_ID } })
        .then(() => log('📲 Push:', title))
        .catch(e => log('❌ FCM:', e.message));
    }
    log(`🔔 ${col}/${id.slice(0, 6)}… ${title}`);
  } catch (e) { log('❌ NOTIFICATION:', e.message); }
}
const notifyUser = (uid, t, b, type) => notifyTarget('USER', uid, t, b, type);
async function notifyOwners(t, b, type) {
  if (!st.dormId) return;
  const own = await db.collection('OWNER_SHIP').where('Dormitory_ID', '==', st.dormId).get();
  for (const d of own.docs) await notifyTarget('OWNER', d.get('Owner_ID'), t, b, type);
}

// ---------- พักเครื่อง / เวลาคิว (สูตรเดียวกับแอป UsageLimit) ----------
function restingUntil() {
  const n = now();
  if (st.lastCycleEnd <= 0 || st.lastCycleEnd > n) return 0;
  const streak = n < st.lastCycleEnd + REST ? st.runStreak : 0;
  if (streak <= 0 || streak + st.durationSec <= MAX_CONTINUOUS) return 0;
  return st.lastCycleEnd + REST;
}
function projectStarts(count) {
  const n = now();
  let lastEnd = st.lastCycleEnd;
  if (st.machineBusy && st.finishAt > n && (lastEnd <= 0 || st.finishAt > lastEnd)) lastEnd = st.finishAt;
  let t = Math.max(n, lastEnd);
  if (st.postWash && !st.machineBusy) t = Math.max(t, st.postWashStartedAt + GRACE);   // รอเอาผ้าออก
  let streak = (lastEnd > 0 && t < lastEnd + REST) ? st.runStreak : 0;
  const out = [];
  for (let i = 0; i < count; i++) {
    if (streak > 0 && streak + st.durationSec > MAX_CONTINUOUS) {
      t = Math.max(t, (lastEnd > 0 ? lastEnd : t) + REST);
      streak = 0;
    }
    out.push(t);
    t += st.durationSec; lastEnd = t; streak += st.durationSec;
  }
  return out;
}

// ---------- WASHER ----------
async function setClothesDetected(v) {
  await washerRef.update({ Clothes_detected: v });
  st.clothesRemote = v;
  log(`👕 Clothes_detected = ${v}`);
}

async function pollWasher() {
  const snap = await washerRef.get();
  const w = snap.data() || {};
  const command = Number(w.Washer_command) || 0;
  let status = statusOf(w.Washer_status);
  const finishAt = tsSec(w.Washer_finish_time);
  st.name = w.Washer_name || st.name;
  st.dormId = w.Dormitory_ID || st.dormId;
  st.queueCount = Number(w.Queue_count) || 0;
  st.clothesRemote = w.Clothes_detected === true;
  st.runStreak = Number(w.Run_streak_seconds) || 0;
  st.lastCycleEnd = tsSec(w.Last_cycle_end_at);
  const d = parseFloat(w.Washer_duration);
  if (d > 0) st.durationSec = Math.max(1, Math.round(d * 60));

  if (command === 1 && status === BUSY) {
    await washerRef.update({ Washer_command: 0 });
    log('▶️  [Command 1] รีเลย์: กดเปิด + กดเริ่ม (จำลอง)');
  } else if (command === 2) {
    await washerRef.update({ Washer_command: 0, Washer_status: READY });
    status = READY;
    log('⏹️  [Command 2] รีเลย์: หยุด (จำลอง)');
  } else if (command === 3) {
    await washerRef.update({ Washer_command: 0 });
    st.weightKg = 0; st.clothes = false;
    log('⚖️  [Command 3] tare');
  }

  let busy = status === BUSY;
  if (st.firstPoll) {
    st.firstPoll = false;
    if (!busy && st.clothesRemote) { st.postWash = true; st.clothesNotified = true; st.postWashStartedAt = now(); st.clothes = true; }
  }
  if (busy && !st.machineBusy) {
    st.machineBusy = true;
    st.cycleUserId = w.Current_User_ID || '';
    st.cycleUsageId = w.Current_Usage_ID || '';
    st.postWash = false; st.clothesNotified = false;
    st.clothes = true; if (st.weightKg < 0.5) st.weightKg = 3.2;        // ซักผ้า = มีผ้าในถัง
    if (st.clothesRemote) await setClothesDetected(false);
    st.finishSoonNotified = false;
    st.finishSoonEligible = finishAt > 0 && finishAt - now() > AHEAD;
    log(`🧺 เริ่มรอบ: ${st.cycleUserId.slice(0, 6)}… เสร็จ ${finishAt ? hhmm(finishAt) : '-'}`);
  }
  st.finishAt = busy ? finishAt : 0;
  if (busy) {
    if (w.Current_User_ID) st.cycleUserId = w.Current_User_ID;
    if (finishAt > 0 && now() > finishAt + FINISH_GRACE) {
      await washerRef.update({
        Washer_status: READY, Washer_command: 0,
        Washer_finish_time: FV.delete(), Current_User_ID: FV.delete(), Current_Usage_ID: FV.delete(),
      });
      log('✅ เลยเวลาซักเสร็จ → ปิดรอบ (ว่าง)');
      await notifyUser(st.cycleUserId, 'การซักผ้าเสร็จสิ้น', `${st.name} ทำงานเสร็จสิ้นแล้ว กรุณานำผ้าออกภายใน ${dur(GRACE)}`, 'wash');
      busy = false;
    }
  }
  if (!busy && st.machineBusy) {
    st.machineBusy = false;
    st.previousUserId = st.cycleUserId;
    st.cycleUserId = ''; st.cycleUsageId = '';
    st.postWash = true; st.postWashStartedAt = now(); st.clothesNotified = false;
    log(`⏹️  จบรอบ → รอเอาผ้าออก ${dur(GRACE)} (พิมพ์ off = เอาผ้าออก)`);
  }
}

async function notifyClothesLeft() {
  const wt = st.weightKg < 1 ? `${Math.round(st.weightKg * 1000)} กรัม` : `${st.weightKg.toFixed(1)} กก.`;
  await notifyUser(st.previousUserId, 'กรุณานำผ้าออกจากเครื่อง',
    `${st.name} ซักเสร็จเกิน ${dur(GRACE)} แล้ว แต่ยังมีผ้าค้างอยู่ประมาณ ${wt} กรุณานำผ้าออกเพื่อให้ผู้ใช้คิวถัดไปใช้งาน`, 'clothes_left');
  await notifyOwners('มีผ้าค้างในเครื่องซักผ้า', `${st.name} ซักเสร็จแล้วแต่ผู้ใช้ยังไม่นำผ้าออก (ประมาณ ${wt})`, 'clothes_left');
  const q = await listQueue();
  if (q.length && q[0].userId !== st.previousUserId) await notifyUser(q[0].userId, 'ผ้าของผู้ใช้ก่อนหน้ายังอยู่ในเครื่อง',
    `${st.name} ซักเสร็จแล้วแต่ยังมีผ้าของผู้ใช้ก่อนหน้า ระบบแจ้งเจ้าของผ้าแล้ว คุณยังสามารถเริ่มซักตามคิวได้ตามปกติ`, 'clothes_left');
}

async function postWashTick() {
  if (st.machineBusy) return;
  const has = st.clothes;
  if (!st.postWash) { if (has !== st.clothesRemote) await setClothesDetected(has); return; }
  if (has) {
    if (!st.clothesRemote) await setClothesDetected(true);
    if (now() - st.postWashStartedAt > GRACE) {
      if (!st.clothesNotified) { await notifyClothesLeft(); st.clothesNotified = true; }
      log('⚠️ ครบเวลาเอาผ้าออกแล้วผ้ายังอยู่ → เดินคิวต่อ (ไม่ล็อกเครื่อง)');
      st.postWash = false;
    }
  } else {
    st.postWash = false;
    if (st.clothesRemote) await setClothesDetected(false);
    log('✅ ถังว่าง → เดินคิวต่อได้');
  }
}

async function finishSoonTick() {
  if (!st.machineBusy || st.finishSoonNotified || !st.finishSoonEligible || st.finishAt <= 0) return;
  const left = st.finishAt - now();
  if (left > AHEAD || left <= 0) return;
  st.finishSoonNotified = true;
  await notifyUser(st.cycleUserId, `อีกประมาณ ${minutesText(left)} จะซักเสร็จ`,
    `${st.name} จะซักเสร็จประมาณ ${hhmm(st.finishAt)} น. เตรียมมารับผ้าได้เลย`, 'wash_soon');
}

// ---------- คิว ----------
async function listQueue() {
  const s = await queueCol.orderBy('Queue_created_at').limit(MAX_QUEUE + 3).get();
  return s.docs.map(d => ({
    ref: d.ref, id: d.id, userId: d.get('Queue_User_ID') || d.id,
    status: Number(d.get('Queue_status')) || 0, expiresAt: tsSec(d.get('Queue_expires_at')),
    position: Number(d.get('Queue_position')) || 0, notifiedAhead: d.get('Queue_notified_ahead') === true,
  }));
}

async function syncQueueMeta(q) {
  for (let i = 0; i < q.length; i++) {
    if (q[i].position !== i + 1) { await q[i].ref.update({ Queue_position: i + 1 }); q[i].position = i + 1; }
  }
  if (q.length !== st.queueCount) { await washerRef.update({ Queue_count: q.length }); st.queueCount = q.length; }
}

async function notifyAheadTick(q) {
  const starts = projectStarts(q.length);
  const n = now();
  const idle = !st.machineBusy && !st.postWash && restingUntil() === 0;
  for (let i = 0; i < q.length; i++) {
    if (q[i].status !== Q_WAITING || q[i].notifiedAhead) continue;
    if (i === 0 && idle) continue;
    const left = starts[i] - n;
    if (left > AHEAD) continue;
    await q[i].ref.update({ Queue_notified_ahead: true });
    q[i].notifiedAhead = true;
    await notifyUser(q[i].userId, `อีกประมาณ ${minutesText(Math.max(0, left))} จะถึงคิวของคุณ`,
      `${st.name} · คิวที่ ${i + 1} ซักได้ประมาณ ${hhmm(starts[i])} น. เตรียมตัวมาที่เครื่องได้เลย`, 'queue_soon');
  }
}

async function activateTurn(e) {
  const n = now();
  await e.ref.update({
    Queue_status: Q_ACTIVE,
    Queue_turn_started_at: TS.fromMillis(n * 1000),
    Queue_expires_at: TS.fromMillis((n + TURN) * 1000),
  });
  log(`⏱️  ถึงคิว: ${e.userId.slice(0, 6)}… (มีเวลา ${dur(TURN)})`);
  let body = `${st.name} ว่างแล้ว กรุณาเริ่มซักภายใน ${dur(TURN)} มิฉะนั้นคิวจะถูกยกเลิก`;
  if (st.clothes) body += e.userId === st.previousUserId
    ? ' (ผ้าของคุณจากรอบก่อนยังอยู่ในเครื่อง)'
    : ' (ยังมีผ้าของผู้ใช้ก่อนหน้าอยู่ในเครื่อง แต่คุณเริ่มซักได้ตามปกติ)';
  await notifyUser(e.userId, `ถึงคิวของคุณแล้ว! ${st.name}`, body, 'queue');
}

async function expireTurn(e) {
  // อ่านซ้ำก่อนลบ (เหมือน ESP32): ผู้ใช้อาจเพิ่งเริ่มซัก หรือจองใหม่
  const ok = await db.runTransaction(async tx => {
    const cur = await tx.get(e.ref);
    if (!cur.exists) return false;
    const exp = tsSec(cur.get('Queue_expires_at'));
    if (Number(cur.get('Queue_status')) !== Q_ACTIVE || exp <= 0 || now() <= exp) return false;
    tx.delete(e.ref);
    return true;
  });
  if (!ok || st.machineBusy) { log(`ℹ️ คิว ${e.userId.slice(0, 6)}… เปลี่ยนไปแล้ว → ไม่ลบ`); return; }
  log(`⌛ คิวหมดเวลา: ${e.userId.slice(0, 6)}…`);
  await db.collection('USER').doc(e.userId).update({ [`Active_queues.${WASHER_ID}`]: FV.delete() }).catch(() => {});
  await notifyUser(e.userId, 'คิวของคุณถูกยกเลิก',
    `คุณไม่ได้เริ่มใช้งาน ${st.name} ภายใน ${dur(TURN)} ระบบจึงยกเลิกคิวและให้คิวถัดไปใช้งานแทน`, 'queue');
}

async function queueTick() {
  const q = await listQueue();
  await syncQueueMeta(q);
  if (!q.length) return;
  await notifyAheadTick(q);
  if (st.machineBusy || st.postWash) return;
  if (q[0].status === Q_ACTIVE) {
    if (q[0].expiresAt > 0 && now() > q[0].expiresAt) { await expireTurn(q[0]); st.lastQueueTick = 0; }
    return;
  }
  const rest = restingUntil();
  if (rest > 0) {
    if (st.restNotifiedUntil !== rest) {
      st.restNotifiedUntil = rest;
      log(`☕ เครื่องพักถึง ${hhmm(rest)} → คิวรอ`);
      await notifyUser(q[0].userId, 'เครื่องกำลังพัก',
        `${st.name} ใช้งานต่อเนื่องครบกำหนดแล้ว ต้องพักถึง ${hhmm(rest)} น. พักเสร็จเราจะแจ้งให้มาเริ่มซัก`, 'queue');
    }
    return;
  }
  await activateTurn(q[0]);
}

// ---------- RTDB (ทุก 1 วิ) ----------
async function publishRealtime() {
  const ts = new Date().toISOString();
  const a = st.machineBusy ? 2.4 + Math.random() * 0.3 : 0;
  await rtdb.ref(`washers/${WASHER_ID}`).update({
    current: { value_A: +a.toFixed(3), power_W: +(a * 220).toFixed(1), is_running: a >= 0.5, updated_at: ts },
    water_flow: { flow_rate_Lpm: st.machineBusy ? 6.5 : 0, total_volume_L: 0, updated_at: ts },
    load_cell: { weight_kg: +(st.clothes ? st.weightKg : 0).toFixed(3), has_clothes: st.clothes, threshold_g: st.thresholdG, updated_at: ts },
  });
}

// ---------- คำสั่งพิมพ์ ----------
function help() {
  console.log(`
คำสั่ง:
  on [กรัม]     ใส่ผ้า (ค่าเริ่มต้น 35 g = ถุงเท้า 1 ข้าง) เช่น on 2000
  off           เอาผ้าออกหมด
  finish        ให้รอบที่กำลังซักเสร็จทันที
  offline / online   หยุด / เริ่ม heartbeat (ทดสอบ "ขาดการเชื่อมต่อ" หลัง 2 นาที)
  status        ดูสถานะ
  queue         ดูคิว
  help · quit
`);
}
async function handle(line) {
  const [cmd, arg] = line.trim().split(/\s+/);
  try {
    switch ((cmd || '').toLowerCase()) {
      case 'on': st.clothes = true; st.weightKg = (Number(arg) || 35) / 1000; log(`👕 ใส่ผ้า ${Math.round(st.weightKg * 1000)} g`); break;
      case 'off': st.clothes = false; st.weightKg = 0; log('👕 เอาผ้าออกหมด'); break;
      case 'finish':
        if (!st.machineBusy) { log('ℹ️ ไม่ได้ซักอยู่'); break; }
        await washerRef.update({ Washer_finish_time: TS.fromMillis((now() - FINISH_GRACE - 1) * 1000), Last_cycle_end_at: TS.now() });
        log('⏩ ตั้งเวลาเสร็จ = ตอนนี้'); break;
      case 'offline': st.online = false; log('📴 หยุด heartbeat (แอปจะขึ้นขาดการเชื่อมต่อใน ~2 นาที)'); break;
      case 'online': st.online = true; st.lastHeartbeat = 0; log('📶 heartbeat ต่อ'); break;
      case 'status': {
        const r = restingUntil();
        log(`เครื่อง ${st.name} · ${st.machineBusy ? `กำลังซัก เสร็จ ${hhmm(st.finishAt)}` : 'ว่าง'}${st.postWash ? ' · รอเอาผ้าออก' : ''}${r ? ` · ☕ พักถึง ${hhmm(r)}` : ''}`);
        log(`ผ้า ${st.clothes ? Math.round(st.weightKg * 1000) + ' g' : 'ไม่มี'} · คิว ${st.queueCount} · สะสม ${st.runStreak}s / ${MAX_CONTINUOUS}s · รอบละ ${st.durationSec}s · ${st.online ? 'online' : 'offline'}`);
        break;
      }
      case 'queue': {
        const q = await listQueue(); const s = projectStarts(q.length);
        if (!q.length) log('ไม่มีคิว');
        q.forEach((e, i) => log(`#${i + 1} ${e.userId.slice(0, 8)}… สถานะ ${e.status}${e.status === Q_ACTIVE ? ` หมด ${hhmm(e.expiresAt)}` : ` ETA ${hhmm(s[i])}`}${e.notifiedAhead ? ' 🔔' : ''}`));
        break;
      }
      case 'help': case '': help(); break;
      case 'quit': case 'exit': process.exit(0);
      default: log('ไม่รู้จักคำสั่ง — พิมพ์ help');
    }
  } catch (e) { log('❌', e.message); }
}

// ---------- main ----------
async function main() {
  if (!WASHER_ID) {
    const ws = await db.collection('WASHER').limit(2).get();
    if (ws.size !== 1) { console.error('มีหลายเครื่อง/ไม่มีเครื่อง — ใช้ node sim.js --washer <ID>'); process.exit(1); }
    WASHER_ID = ws.docs[0].id;
  }
  washerRef = db.collection('WASHER').doc(WASHER_ID);
  queueCol = washerRef.collection('QUEUE');
  if (!(await washerRef.get()).exists) { console.error(`ไม่พบ WASHER/${WASHER_ID}`); process.exit(1); }
  console.log(`🤖 ESP32 simulator · WASHER/${WASHER_ID} · ${DEMO ? 'โหมดสาธิต' : 'โหมดปกติ'} (ถึงคิว ${dur(TURN)}, เอาผ้าออก ${dur(GRACE)}, แจ้งล่วงหน้า ${dur(AHEAD)}, ต่อเนื่อง ${dur(MAX_CONTINUOUS)}, พัก ${dur(REST)})`);
  console.log('⚠️  อย่ารันพร้อมกับ ESP32 จริง · พิมพ์ help ดูคำสั่ง');

  readline.createInterface({ input: process.stdin }).on('line', handle);

  for (;;) {
    const t = Date.now();
    try {
      if (st.online && t - st.lastHeartbeat >= HEARTBEAT_MS) {
        await washerRef.update({ Washer_last_seen: TS.now() });
        st.lastHeartbeat = t;
      }
      if (st.online) {
        if (t - st.lastPoll >= POLL_MS) { st.lastPoll = t; await pollWasher(); }
        await postWashTick();
        await finishSoonTick();
        if (t - st.lastQueueTick >= QUEUE_TICK_MS) { st.lastQueueTick = t; await queueTick(); }
        await publishRealtime();
      }
    } catch (e) { log('❌', e.message); }
    await new Promise(r => setTimeout(r, 1000));
  }
}
main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

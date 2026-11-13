/**
 * อัปเดตข้อมูลใน Firestore ให้ตรงกับ Firebase_Structure
 *
 *   node migrate.js                 → dry-run: แสดงสิ่งที่จะเปลี่ยน ไม่เขียนอะไร
 *   node migrate.js --apply         → เขียนจริง (สำรองข้อมูลเดิมเป็น backup-*.json ก่อนทุกครั้ง)
 *   node migrate.js --key path.json → ระบุไฟล์ service account (ค่าเริ่มต้น ./serviceAccountKey.json)
 *
 * สิ่งที่ทำ
 *   DORMITORY      Dormitory_lat/lng → Dormitory_location {lat,lng} · GeoPoint → map · Dromitory_name → Dormitory_name
 *   WASHER         Washer_maxload → WASHER_TYPE.Capacity_kg (+ Washer_Type_ID)
 *                  Washer_brand   → WASHER_BRAND.Brand_name  (+ Washer_Brand_ID)
 *                  ลบ Load_cell_weight / Load_cell_updated_at / Load_cell_empty_threshold (ย้ายไป RTDB แล้ว)
 *                  เติม Queue_count, Clothes_detected
 *   WASHER/QUEUE   User_ID → Queue_User_ID · Created_at → Queue_created_at · เรียง Queue_position
 *                  Queue_status string → number (waiting=0, active=1, expired=2, cancelled=3)
 *                  ลบคิวที่ไม่ใช่ 0 waiting / 1 active (cancelled/completed เก่า)
 *   USAGE_HISTORY  UsageHistory_timestamp → created_at · Washer_name → Washer_ID (ถ้ายังไม่มี) แล้วลบ Washer_name
 *   TOPUP_HISTORY  Topup_timestamp → created_at
 *   REPORT         Report_timestamp → created_at
 *   USER|OWNER/NOTIFICATION timestamp → created_at
 *   ทุกคอลเลกชัน    เติมฟิลด์รหัส (เช่น Washer_ID) = document id ถ้ายังไม่มี
 *
 * ฟิลด์อื่นที่ไม่อยู่ใน Firebase_Structure จะ "รายงาน" เท่านั้น ไม่ลบ
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const args = process.argv.slice(2);
const APPLY = args.includes('--apply');
const keyArg = args.indexOf('--key');
const KEY_PATH = path.resolve(keyArg >= 0 ? args[keyArg + 1] : './serviceAccountKey.json');

if (!fs.existsSync(KEY_PATH)) {
  console.error(`ไม่พบไฟล์ service account: ${KEY_PATH}`);
  console.error('Firebase Console → Project settings → Service accounts → Generate new private key');
  process.exit(1);
}
const serviceAccount = require(KEY_PATH);
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();
const FV = admin.firestore.FieldValue;
const { Timestamp, GeoPoint } = admin.firestore;

// ------------------------------------------------------------
// ฟิลด์ตาม Firebase_Structure (ใช้ตรวจหาฟิลด์ที่ไม่รู้จัก)
// ------------------------------------------------------------
const EXPECTED = {
  ADMIN: ['Admin_ID', 'Admin_name', 'Admin_tel', 'Admin_email', 'Admin_address', 'created_at', 'updated_at'],
  OWNER: ['Owner_ID', 'Owner_name', 'Owner_email', 'Owner_tel', 'Owner_address', 'FCM_token', 'created_at', 'updated_at'],
  DORMITORY: ['Dormitory_ID', 'Dormitory_name', 'Dormitory_address', 'Dormitory_location', 'Dormitory_image_url', 'created_at', 'updated_at'],
  OWNER_SHIP: ['Ownership_ID', 'Owner_ID', 'Dormitory_ID', 'share_percentage', 'role', 'created_at', 'updated_at'],
  WASHER_TYPE: ['Washer_Type_ID', 'Type_name', 'Capacity_kg', 'Default_price', 'created_at', 'updated_at'],
  WASHER_BRAND: ['Washer_Brand_ID', 'Brand_name', 'Warranty_months', 'Service_contact', 'created_at', 'updated_at'],
  WASHER: ['Washer_ID', 'Washer_name', 'Washer_number', 'Washer_price', 'Washer_duration', 'Washer_status', 'Washer_command',
    'Washer_location', 'Dormitory_ID', 'Washer_Type_ID', 'Washer_Brand_ID', 'Washer_finish_time', 'Current_User_ID',
    'Current_Usage_ID', 'Washer_last_seen', 'Queue_count', 'Clothes_detected', 'created_at', 'updated_at'],
  QUEUE: ['Queue_ID', 'Queue_User_ID', 'Queue_position', 'Queue_status', 'Queue_created_at', 'Queue_turn_started_at', 'Queue_expires_at'],
  SENSOR_HISTORY: ['recorded_at', 'avg_current_A', 'peak_current_A', 'energy_Wh', 'water_volume_L', 'weight_kg', 'has_clothes', 'is_running', 'Dormitory_ID'],
  USER: ['User_ID', 'User_name', 'User_email', 'User_phone', 'User_balance', 'User_image_url', 'FCM_token', 'created_at', 'updated_at'],
  NOTIFICATION: ['Notification_ID', 'title', 'subtitle', 'detail', 'type', 'is_unread', 'Washer_ID', 'Dormitory_ID', 'created_at', 'updated_at'],
  TOPUP_HISTORY: ['Topup_ID', 'User_ID', 'Topup_amount', 'Topup_status', 'Topup_method', 'Reference_ID', 'created_at', 'updated_at'],
  USAGE_HISTORY: ['UsageHistory_ID', 'User_ID', 'Washer_ID', 'UsageHistory_price', 'UsageHistory_duration', 'total_water_L',
    'avg_current_A', 'peak_current_A', 'energy_Wh', 'weight_before_kg', 'weight_after_kg', 'created_at', 'updated_at'],
  REPORT: ['Report_ID', 'User_ID', 'Washer_ID', 'Dormitory_ID', 'Report_name', 'Report_detail', 'Report_status', 'created_at', 'updated_at'],
};

// ฟิลด์รหัสที่ควรเท่ากับ document id
const ID_FIELD = {
  ADMIN: 'Admin_ID', OWNER: 'Owner_ID', DORMITORY: 'Dormitory_ID', OWNER_SHIP: 'Ownership_ID',
  WASHER_TYPE: 'Washer_Type_ID', WASHER_BRAND: 'Washer_Brand_ID', WASHER: 'Washer_ID', USER: 'User_ID',
  TOPUP_HISTORY: 'Topup_ID', USAGE_HISTORY: 'UsageHistory_ID', REPORT: 'Report_ID',
};

// ------------------------------------------------------------
// Plan / apply helpers
// ------------------------------------------------------------
const ops = [];          // { type: 'update'|'set'|'delete', ref, data }
const backup = {};       // path → ข้อมูลเดิม
const stats = {};        // หัวข้อ → จำนวน
const unknown = {};      // คอลเลกชัน → { field → จำนวน }

const count = (key, n = 1) => { stats[key] = (stats[key] || 0) + n; };

function planUpdate(doc, data, reason) {
  if (!Object.keys(data).length) return;
  backup[doc.ref.path] = doc.data();
  ops.push({ type: 'update', ref: doc.ref, data });
  count(reason);
  console.log(`  ✏️  ${doc.ref.path}  ${describe(data)}`);
}
function planCreate(ref, data, reason) {
  ops.push({ type: 'set', ref, data });
  count(reason);
  console.log(`  ➕ ${ref.path}  ${describe(data)}`);
}
function planDelete(doc, reason) {
  backup[doc.ref.path] = doc.data();
  ops.push({ type: 'delete', ref: doc.ref });
  count(reason);
  console.log(`  🗑️  ${doc.ref.path}  (${reason})`);
}
function describe(data) {
  return Object.entries(data)
    .map(([k, v]) => (isDelete(v) ? `-${k}` : `${k}=${short(v)}`))
    .join(', ');
}
function short(v) {
  if (v instanceof Timestamp) return v.toDate().toISOString();
  if (v && typeof v === 'object' && v.constructor && v.constructor.name.includes('FieldValue')) return '(server)';
  const s = JSON.stringify(v);
  return s && s.length > 60 ? s.slice(0, 57) + '...' : s;
}
const DEL = () => FV.delete();
const num = (v) => (typeof v === 'number' ? v : v != null && v !== '' && !isNaN(parseFloat(v)) ? parseFloat(v) : null);
const has = (d, k) => Object.prototype.hasOwnProperty.call(d, k);
// Queue_status: 0 waiting | 1 active | 2 expired | 3 cancelled (ข้อมูลเก่าเป็น string)
const QUEUE_STATUS = { waiting: 0, active: 1, expired: 2, cancelled: 3 };
const queueStatusNumber = (v) => (typeof v === 'number' ? v : QUEUE_STATUS[v] ?? -1);

function isDelete(v) { return v && typeof v.isEqual === 'function' && v.isEqual(FV.delete()); }

// รายงานฟิลด์ที่ไม่อยู่ใน Firebase_Structure (ยกเว้นฟิลด์ที่สคริปต์กำลังลบให้อยู่แล้ว)
function audit(col, doc, upd = {}) {
  const allowed = new Set(EXPECTED[col] || []);
  for (const k of Object.keys(doc.data())) {
    if (allowed.has(k) || isDelete(upd[k])) continue;
    unknown[col] = unknown[col] || {};
    unknown[col][k] = (unknown[col][k] || 0) + 1;
  }
}

// เติม ID field + ย้าย timestamp เก่า → created_at
function commonFixes(col, doc, upd, oldTimestampFields = []) {
  const d = doc.data();
  const idField = ID_FIELD[col];
  if (idField && !d[idField]) upd[idField] = doc.id;
  for (const f of oldTimestampFields) {
    if (!has(d, f)) continue;
    if (d.created_at === undefined && !has(upd, 'created_at')) upd.created_at = d[f];
    upd[f] = DEL();
  }
}

// ------------------------------------------------------------
// Migrations
// ------------------------------------------------------------
async function simpleCollection(col, oldTimestampFields = []) {
  console.log(`\n▶ ${col}`);
  const snap = await db.collection(col).get();
  for (const doc of snap.docs) {
    const upd = {};
    commonFixes(col, doc, upd, oldTimestampFields);
    planUpdate(doc, upd, `${col}: อัปเดต`);
    audit(col, doc, upd);
  }
  console.log(`  (${snap.size} เอกสาร)`);
  return snap;
}

async function migrateDormitory() {
  console.log('\n▶ DORMITORY');
  const snap = await db.collection('DORMITORY').get();
  for (const doc of snap.docs) {
    const d = doc.data();
    const upd = {};
    commonFixes('DORMITORY', doc, upd);

    const loc = d.Dormitory_location;
    if (loc instanceof GeoPoint) {
      upd.Dormitory_location = { lat: loc.latitude, lng: loc.longitude };
    } else if (!loc || typeof loc !== 'object') {
      const lat = num(d.Dormitory_lat), lng = num(d.Dormitory_lng);
      if (lat != null && lng != null) upd.Dormitory_location = { lat, lng };
    } else if (num(loc.lat) == null && (num(loc.latitude) != null)) {
      upd.Dormitory_location = { lat: num(loc.latitude), lng: num(loc.longitude) };
    }
    if (has(d, 'Dormitory_lat')) upd.Dormitory_lat = DEL();
    if (has(d, 'Dormitory_lng')) upd.Dormitory_lng = DEL();

    if (has(d, 'Dromitory_name')) {
      if (!d.Dormitory_name) upd.Dormitory_name = d.Dromitory_name;
      upd.Dromitory_name = DEL();
    }
    planUpdate(doc, upd, 'DORMITORY: อัปเดต');
    audit('DORMITORY', doc, upd);
  }
  console.log(`  (${snap.size} เอกสาร)`);
}

async function migrateWashers() {
  console.log('\n▶ WASHER_TYPE / WASHER_BRAND (โหลดข้อมูลเดิม)');
  const typeByCap = new Map();
  const typeIds = new Set();
  for (const doc of (await simpleCollection('WASHER_TYPE')).docs) {
    typeIds.add(doc.id);
    const cap = num(doc.data().Capacity_kg);
    if (cap != null && !typeByCap.has(cap)) typeByCap.set(cap, doc.id);
  }
  const brandByName = new Map();
  const brandIds = new Set();
  for (const doc of (await simpleCollection('WASHER_BRAND')).docs) {
    brandIds.add(doc.id);
    const name = (doc.data().Brand_name || '').toString().trim().toLowerCase();
    if (name && !brandByName.has(name)) brandByName.set(name, doc.id);
  }

  console.log('\n▶ WASHER');
  const snap = await db.collection('WASHER').get();
  const now = Timestamp.now();
  for (const doc of snap.docs) {
    const d = doc.data();
    const upd = {};
    commonFixes('WASHER', doc, upd);

    // Washer_maxload → WASHER_TYPE
    if (has(d, 'Washer_maxload')) {
      const cap = num(d.Washer_maxload);
      if ((!d.Washer_Type_ID || !typeIds.has(d.Washer_Type_ID)) && cap != null) {
        let typeId = typeByCap.get(cap);
        if (!typeId) {
          const ref = db.collection('WASHER_TYPE').doc();
          typeId = ref.id;
          planCreate(ref, {
            Washer_Type_ID: typeId,
            Type_name: `เครื่องซักผ้า ${cap} kg`,
            Capacity_kg: cap,
            Default_price: num(d.Washer_price) ?? 0,
            created_at: now,
            updated_at: now,
          }, 'WASHER_TYPE: สร้างใหม่');
          typeByCap.set(cap, typeId);
          typeIds.add(typeId);
        }
        upd.Washer_Type_ID = typeId;
      }
      upd.Washer_maxload = DEL();
    }

    // Washer_brand → WASHER_BRAND
    if (has(d, 'Washer_brand')) {
      const name = (d.Washer_brand || '').toString().trim();
      if ((!d.Washer_Brand_ID || !brandIds.has(d.Washer_Brand_ID)) && name) {
        let brandId = brandByName.get(name.toLowerCase());
        if (!brandId) {
          const ref = db.collection('WASHER_BRAND').doc();
          brandId = ref.id;
          planCreate(ref, {
            Washer_Brand_ID: brandId,
            Brand_name: name,
            Warranty_months: 0,
            Service_contact: '',
            created_at: now,
            updated_at: now,
          }, 'WASHER_BRAND: สร้างใหม่');
          brandByName.set(name.toLowerCase(), brandId);
          brandIds.add(brandId);
        }
        upd.Washer_Brand_ID = brandId;
      }
      upd.Washer_brand = DEL();
    }

    // Load cell ย้ายไป Realtime Database แล้ว
    for (const f of ['Load_cell_weight', 'Load_cell_updated_at', 'Load_cell_empty_threshold']) {
      if (has(d, f)) upd[f] = DEL();
    }
    if (d.Clothes_detected === undefined) upd.Clothes_detected = false;

    // QUEUE subcollection
    const qSnap = await doc.ref.collection('QUEUE').get();
    const live = [];
    for (const q of qSnap.docs) {
      const qd = q.data();
      const st = queueStatusNumber(qd.Queue_status);
      if (st === 0 || st === 1) live.push(q);
      else planDelete(q, `QUEUE: ลบคิวเก่า (status=${qd.Queue_status ?? '-'})`);
    }
    const createdOf = (q) => q.data().Queue_created_at || q.data().Created_at || null;
    live.sort((a, b) => {
      const ta = createdOf(a), tb = createdOf(b);
      if (!ta && !tb) return 0;
      if (!ta) return 1;
      if (!tb) return -1;
      return ta.toMillis() - tb.toMillis();
    });
    live.forEach((q, i) => {
      const qd = q.data();
      const qu = {};
      if (!qd.Queue_ID) qu.Queue_ID = q.id;
      if (typeof qd.Queue_status !== 'number') qu.Queue_status = queueStatusNumber(qd.Queue_status);
      if (!qd.Queue_User_ID && qd.User_ID) qu.Queue_User_ID = qd.User_ID;
      if (!qd.Queue_created_at && qd.Created_at) qu.Queue_created_at = qd.Created_at;
      if (qd.Queue_position !== i + 1) qu.Queue_position = i + 1;
      if (!has(qd, 'Queue_turn_started_at')) qu.Queue_turn_started_at = null;
      if (!has(qd, 'Queue_expires_at')) qu.Queue_expires_at = null;
      for (const f of ['User_ID', 'User_name', 'Created_at', 'Washer_ID', 'Washer_name', 'Cancelled_at', 'Completed_at']) {
        if (has(qd, f)) qu[f] = DEL();
      }
      planUpdate(q, qu, 'QUEUE: อัปเดต');
      audit('QUEUE', q, qu);
    });
    if (d.Queue_count !== live.length) upd.Queue_count = live.length;

    planUpdate(doc, upd, 'WASHER: อัปเดต');
    audit('WASHER', doc, upd);
  }
  console.log(`  (${snap.size} เอกสาร)`);
  return snap;
}

async function migrateUsageHistory(washerSnap) {
  // map ชื่อเครื่อง → id (ใช้เฉพาะชื่อที่ไม่ซ้ำ)
  const byName = new Map();
  const dup = new Set();
  for (const w of washerSnap.docs) {
    const n = (w.data().Washer_name || '').toString().trim();
    if (!n) continue;
    if (byName.has(n)) dup.add(n); else byName.set(n, w.id);
  }
  console.log('\n▶ USAGE_HISTORY');
  const snap = await db.collection('USAGE_HISTORY').get();
  for (const doc of snap.docs) {
    const d = doc.data();
    const upd = {};
    commonFixes('USAGE_HISTORY', doc, upd, ['UsageHistory_timestamp', 'timestamp']);
    if (has(d, 'Washer_name')) {
      const n = (d.Washer_name || '').toString().trim();
      if (!d.Washer_ID) {
        if (byName.has(n) && !dup.has(n)) {
          upd.Washer_ID = byName.get(n);
          upd.Washer_name = DEL();
        } else {
          count('USAGE_HISTORY: หา Washer_ID จากชื่อไม่ได้ (คง Washer_name ไว้)');
        }
      } else {
        upd.Washer_name = DEL();
      }
    }
    planUpdate(doc, upd, 'USAGE_HISTORY: อัปเดต');
    audit('USAGE_HISTORY', doc, upd);
  }
  console.log(`  (${snap.size} เอกสาร)`);
}

async function migrateNotifications() {
  console.log('\n▶ NOTIFICATION (ทุก USER / OWNER)');
  const snap = await db.collectionGroup('NOTIFICATION').get();
  for (const doc of snap.docs) {
    const upd = {};
    commonFixes('NOTIFICATION', doc, upd, ['timestamp', 'Notification_timestamp']);
    planUpdate(doc, upd, 'NOTIFICATION: อัปเดต');
    audit('NOTIFICATION', doc, upd);
  }
  console.log(`  (${snap.size} เอกสาร)`);
}

// ------------------------------------------------------------
// Run
// ------------------------------------------------------------
async function applyOps() {
  const writer = db.bulkWriter();
  writer.onWriteError((err) => {
    console.error(`  ❌ ${err.documentRef.path}: ${err.message}`);
    return false;
  });
  for (const op of ops) {
    if (op.type === 'update') writer.update(op.ref, op.data);
    else if (op.type === 'set') writer.set(op.ref, op.data);
    else writer.delete(op.ref);
  }
  await writer.close();
}

(async () => {
  console.log(`Project: ${serviceAccount.project_id}`);
  console.log(APPLY ? '⚠️  โหมด APPLY — จะเขียนลง Firestore จริง' : '🔍 โหมด DRY-RUN — ยังไม่เขียนอะไร (ใส่ --apply เพื่อเขียนจริง)');

  await simpleCollection('ADMIN');
  await simpleCollection('OWNER');
  await simpleCollection('OWNER_SHIP');
  await migrateDormitory();
  const washerSnap = await migrateWashers();
  await simpleCollection('USER');
  await migrateNotifications();
  await simpleCollection('TOPUP_HISTORY', ['Topup_timestamp', 'timestamp']);
  await migrateUsageHistory(washerSnap);
  await simpleCollection('REPORT', ['Report_timestamp', 'timestamp']);

  console.log('\n================ สรุป ================');
  if (!Object.keys(stats).length) console.log('ข้อมูลตรงกับ Firebase_Structure แล้ว ไม่มีอะไรต้องแก้');
  for (const [k, v] of Object.entries(stats)) console.log(`  ${k}: ${v}`);

  if (Object.keys(unknown).length) {
    console.log('\nฟิลด์ที่ไม่อยู่ใน Firebase_Structure (ไม่ได้ลบ — ตรวจสอบเองว่ายังใช้อยู่หรือไม่):');
    for (const [col, fields] of Object.entries(unknown)) {
      console.log(`  ${col}: ${Object.entries(fields).map(([f, n]) => `${f} (${n})`).join(', ')}`);
    }
  }

  if (!ops.length) return;
  if (!APPLY) {
    console.log(`\nจะมีการเขียนทั้งหมด ${ops.length} รายการ — รัน "node migrate.js --apply" เพื่อเขียนจริง`);
    return;
  }
  const file = `backup-${new Date().toISOString().replace(/[:.]/g, '-')}.json`;
  fs.writeFileSync(file, JSON.stringify(backup, null, 2));
  console.log(`\n💾 สำรองข้อมูลเดิม ${Object.keys(backup).length} เอกสาร → ${file}`);
  await applyOps();
  console.log(`✅ เขียนเสร็จ ${ops.length} รายการ`);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});

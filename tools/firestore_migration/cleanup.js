/**
 * cleanup.js — ทำความสะอาดข้อมูล Firestore หลังรัน migrate.js (28 พ.ย. 2026)
 *
 *   node cleanup.js            ดูก่อน (dry-run) ยังไม่เขียนอะไร
 *   node cleanup.js --apply    เขียนจริง + สำรองข้อมูลเดิมไว้ที่ backup-cleanup-<เวลา>.json
 *
 * สิ่งที่ทำ
 *   1. ลบเครื่องทดสอบ "เครื่องที่ 2" และ "เครื่องที่ 4" (รวม subcollection QUEUE / SENSOR_HISTORY)
 *   2. เครื่องที่ 1: ลบคิวค้างทั้งหมด · Queue_count = 0 · Washer_price = 50 · Washer_duration = 0.25 (15 วินาที)
 *   3. ลบฟิลด์เก่าที่ไม่อยู่ใน Firebase_Structure (รายการชัดเจนด้านล่าง ไม่ลบอะไรนอกรายการ)
 *   4. รายงานฟิลด์อื่นที่ยังไม่อยู่ใน Firebase_Structure (รายงานอย่างเดียว ไม่ลบ)
 *
 * รันซ้ำได้ปลอดภัย — ถ้าไม่มีอะไรต้องแก้ จะไม่เขียนอะไร
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const APPLY = process.argv.includes('--apply');
const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();
const FV = admin.firestore.FieldValue;

// ── ค่าที่ตัดสินแล้ว ──
const MAIN_WASHER = '9RQXPbPJWmp9GGpsFQUw';                       // เครื่องที่ 1 (ต่อ ESP32)
const DELETE_WASHERS = ['iRaPE5pVfwbKzK407bCX', '25d3kMAQpnCzPI7BDwna']; // เครื่องที่ 2, เครื่องที่ 4
const MAIN_WASHER_SET = { Washer_price: 50, Washer_duration: 0.25, Queue_count: 0 };

// ── ฟิลด์เก่าที่จะลบ (ต่อชื่อ collection — ใช้กับ subcollection ชื่อเดียวกันทุกที่) ──
const DROP = {
  WASHER:        ['Admin_ID', 'Washer_running', 'Washer_current', 'Washer_maxload', 'Washer_type', 'Washer_brand',
                  'Load_cell_weight', 'Load_cell_updated_at', 'Load_cell_empty_threshold'],
  DORMITORY:     ['Admin_ID', 'Owner_ID', 'Washer_amount', 'Dormitory_lat', 'Dormitory_lng', 'Dromitory_name'],
  OWNER:         ['Admin_ID', 'Owner_password'],
  USAGE_HISTORY: ['UsageHistory_timestamp', 'Washer_name', 'Dormitory_ID', 'is_reviewed', ' UsageHistory_price'],
  TOPUP_HISTORY: ['Topup_timestamp'],
  REPORT:        ['Report_timestamp', 'Washer_Name'],
  NOTIFICATION:  ['timestamp'],
  QUEUE:         ['User_ID', 'User_name', 'Washer_ID', 'Washer_name', 'Created_at', 'Cancelled_at'],
};
// ฟิลด์ชื่อเก่า → ชื่อใหม่: ถ้าชื่อใหม่ยังไม่มี ให้คัดลอกค่าก่อนลบ (กันข้อมูลหาย)
const COPY_IF_MISSING = {
  USAGE_HISTORY: { ' UsageHistory_price': 'UsageHistory_price', UsageHistory_timestamp: 'created_at' },
  TOPUP_HISTORY: { Topup_timestamp: 'created_at' },
  REPORT:        { Report_timestamp: 'created_at' },
  NOTIFICATION:  { timestamp: 'created_at' },
  DORMITORY:     { Dromitory_name: 'Dormitory_name' },
};

const backup = {};
const ops = [];   // { kind: 'delete' | 'update', ref, data, note }
const stats = {};
const unknown = {};
const warn = [];
const bump = (k, n = 1) => { stats[k] = (stats[k] || 0) + n; };

// ── อ่านรายชื่อฟิลด์จาก Firebase_Structure (ใช้รายงานเท่านั้น) ──
function documentedFields() {
  const f = path.resolve(__dirname, '../../Firebase_Structure');
  const out = {};
  if (!fs.existsSync(f)) return out;
  let cur = null;
  for (const line of fs.readFileSync(f, 'utf8').split('\n')) {
    const h = line.match(/(?:Collection|Subcollection):\s*(\w+)/) || line.match(/\/\/\s*WASHER\/\{Washer_ID\}\/(\w+)\//);
    if (h) { cur = h[1]; out[cur] = out[cur] || new Set(); continue; }
    const m = line.match(/^\s*(?:\/\/\s*)?"([^"]+)"\s*:/);
    if (m && cur) out[cur].add(m[1]);
  }
  return out;
}
const DOC = documentedFields();

async function collectDeepDelete(ref) {
  // เก็บเอกสาร + subcollection ทั้งหมดใต้ ref (ลบลูกก่อนแม่)
  for (const sub of await ref.listCollections()) {
    const snap = await sub.get();
    for (const d of snap.docs) await collectDeepDelete(d.ref);
  }
  const s = await ref.get();
  if (s.exists) {
    backup[ref.path] = s.data();
    ops.push({ kind: 'delete', ref, note: 'deep' });
    bump(`ลบเอกสาร (${ref.parent.id})`);
  }
}

// subcollection ที่มีในระบบ — อ่านทีเดียวด้วย collectionGroup (เร็วกว่าไล่ทีละเอกสารมาก)
const SUBCOLLECTIONS = ['NOTIFICATION', 'QUEUE', 'SENSOR_HISTORY'];

async function walk(query, col) {
  const snap = await query.get();
  console.log(`  ⏳ ${col}: ${snap.size} เอกสาร`);
  for (const doc of snap.docs) {
    if (col === 'WASHER' && DELETE_WASHERS.includes(doc.id)) continue;   // จัดการแยก
    if (DELETE_WASHERS.some(id => doc.ref.path.startsWith(`WASHER/${id}/`))) continue;
    if (doc.ref.path.startsWith(`WASHER/${MAIN_WASHER}/QUEUE/`)) continue;  // ลบทั้งเอกสารแล้ว
    const data = doc.data();
    const upd = {};
    // คัดลอกค่าชื่อเก่า → ชื่อใหม่ (ถ้ายังไม่มี)
    for (const [oldK, newK] of Object.entries(COPY_IF_MISSING[col] || {})) {
      if (oldK in data && !(newK in data) && data[oldK] != null) { upd[newK] = data[oldK]; bump(`${col}: คัดลอก "${oldK}" → ${newK}`); }
    }
    // แปลงพิกัดเก่า ถ้ายังไม่มี Dormitory_location
    if (col === 'DORMITORY' && !('Dormitory_location' in data) && data.Dormitory_lat != null && data.Dormitory_lng != null) {
      upd.Dormitory_location = { lat: Number(data.Dormitory_lat), lng: Number(data.Dormitory_lng) };
      bump('DORMITORY: แปลง lat/lng → Dormitory_location');
    }
    // ลบฟิลด์เก่า
    for (const k of DROP[col] || []) {
      if (k in data) {
        upd[k] = FV.delete(); bump(`${col}: ลบ "${k}"`);
        if (col === 'USAGE_HISTORY' && k === 'Washer_name' && !data.Washer_ID) warn.push(`${doc.ref.path} ไม่มี Washer_ID (ลบ Washer_name แล้วจะไม่รู้ว่าเป็นเครื่องไหน)`);
      }
    }
    // รายงานฟิลด์อื่นที่ไม่อยู่ในเอกสารโครงสร้าง
    if (DOC[col]) for (const k of Object.keys(data)) {
      if (!DOC[col].has(k) && !(DROP[col] || []).includes(k)) { unknown[col] = unknown[col] || {}; unknown[col][k] = (unknown[col][k] || 0) + 1; }
    }
    if (Object.keys(upd).length) { backup[doc.ref.path] = data; ops.push({ kind: 'update', ref: doc.ref, data: upd }); }
  }
}

async function main() {
  console.log(`Project: ${serviceAccount.project_id}`);
  console.log(APPLY ? '✍️  โหมด APPLY — เขียนจริง' : '🔍 โหมด DRY-RUN — ยังไม่เขียนอะไร (ใส่ --apply เพื่อเขียนจริง)');

  // 1) ลบเครื่องทดสอบ
  for (const id of DELETE_WASHERS) {
    const ref = db.collection('WASHER').doc(id);
    const s = await ref.get();
    console.log(s.exists ? `🗑️  WASHER/${id} (${s.data().Washer_name}) จะถูกลบ พร้อม subcollection` : `ℹ️  WASHER/${id} ไม่มีแล้ว`);
    await collectDeepDelete(ref);
  }

  // 2) เครื่องที่ 1
  const mainRef = db.collection('WASHER').doc(MAIN_WASHER);
  const main = await mainRef.get();
  if (!main.exists) throw new Error(`ไม่พบ WASHER/${MAIN_WASHER}`);
  const q = await mainRef.collection('QUEUE').get();
  for (const d of q.docs) { backup[d.ref.path] = d.data(); ops.push({ kind: 'delete', ref: d.ref }); bump('เครื่องที่ 1: ลบคิวค้าง'); }
  const setMain = {};
  for (const [k, v] of Object.entries(MAIN_WASHER_SET)) if (main.data()[k] !== v) setMain[k] = v;
  if (Object.keys(setMain).length) {
    backup[mainRef.path] = main.data();
    ops.push({ kind: 'update', ref: mainRef, data: setMain });
    console.log(`🔧 WASHER/${MAIN_WASHER}:`, JSON.stringify(setMain));
  }

  // 3) ไล่ลบฟิลด์เก่าทุก collection
  console.log('\n🔎 กำลังอ่านข้อมูลทั้งหมด...');
  for (const col of await db.listCollections()) await walk(col, col.id);
  for (const name of SUBCOLLECTIONS) await walk(db.collectionGroup(name), name);

  // รวม update ที่ซ้ำเอกสารเดียวกัน
  const merged = new Map();
  for (const op of ops) {
    const key = op.kind + ':' + op.ref.path;
    if (op.kind === 'update' && merged.has(key)) Object.assign(merged.get(key).data, op.data);
    else merged.set(key, op);
  }
  const final = [...merged.values()];

  console.log('\n── สรุป ──');
  for (const [k, v] of Object.entries(stats).sort()) console.log(`  ${k}: ${v}`);
  console.log(`  รวม: ลบ ${final.filter(o => o.kind === 'delete').length} เอกสาร · แก้ ${final.filter(o => o.kind === 'update').length} เอกสาร`);
  if (warn.length) { console.log(`\n⚠️  คำเตือน (${warn.length}):`); warn.slice(0, 10).forEach(w => console.log('  ' + w)); }
  if (Object.keys(unknown).length) {
    console.log('\nℹ️  ฟิลด์อื่นที่ยังไม่อยู่ใน Firebase_Structure (รายงานอย่างเดียว ไม่ลบ):');
    for (const [c, f] of Object.entries(unknown)) console.log(`  ${c}: ${Object.entries(f).map(([k, n]) => `${k}(${n})`).join(', ')}`);
  }

  if (!APPLY) { console.log('\nยังไม่ได้เขียนอะไร — ถ้าถูกต้อง รัน: node cleanup.js --apply'); return; }

  const file = `backup-cleanup-${new Date().toISOString().replace(/[:.]/g, '-')}.json`;
  fs.writeFileSync(file, JSON.stringify(backup, null, 1));
  console.log(`\n💾 สำรองข้อมูลเดิม → ${file}`);
  console.log(`✍️  กำลังเขียน ${final.length} รายการ...`);
  const bw = db.bulkWriter();
  for (const op of final) op.kind === 'delete' ? bw.delete(op.ref) : bw.update(op.ref, op.data);
  await bw.close();
  console.log('✅ เสร็จแล้ว');
}

main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

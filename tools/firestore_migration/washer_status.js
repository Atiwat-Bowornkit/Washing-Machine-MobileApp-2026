/**
 * washer_status.js — เปลี่ยน WASHER.Washer_status จากข้อความเป็นตัวเลข
 *
 *   node washer_status.js            ดูก่อน (dry-run)
 *   node washer_status.js --apply    เขียนจริง + สำรองไว้ที่ backup-status-<เวลา>.json
 *
 *   "ready"       → 0  ว่าง
 *   "busy"        → 1  กำลังซัก
 *   "maintenance" → 2  ปิดปรับปรุง
 *   "offline"     → 3  ขาดการเชื่อมต่อ
 *   "0".."3"      → 0..3 (string ตัวเลขจาก WebApp)
 *
 * แอปและ ESP32 อ่านได้ทั้งแบบเก่าและใหม่ จึงรันตอนไหนก็ได้ (แนะนำตอนเครื่องไม่ได้ซักอยู่)
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const APPLY = process.argv.includes('--apply');
const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();

const MAP = { ready: 0, busy: 1, maintenance: 2, offline: 3 };

function toNumber(v) {
  if (typeof v === 'number') return null;                 // เป็นตัวเลขแล้ว
  if (typeof v === 'string') {
    const t = v.trim();
    if (/^[0-3]$/.test(t)) return Number(t);
    if (t in MAP) return MAP[t];
  }
  return 0;                                               // ไม่มี / ค่าแปลก → ว่าง
}

async function main() {
  console.log(APPLY ? '✍️  APPLY' : '🔍 DRY-RUN (ใส่ --apply เพื่อเขียนจริง)');
  const snap = await db.collection('WASHER').get();
  const backup = {};
  const batch = db.batch();
  let n = 0;
  for (const d of snap.docs) {
    const cur = d.get('Washer_status');
    const next = toNumber(cur);
    console.log(`  ${d.id} (${d.get('Washer_name') || '-'}): ${JSON.stringify(cur)} → ${next === null ? 'ไม่ต้องแก้' : next}`);
    if (next === null) continue;
    backup[d.ref.path] = { Washer_status: cur ?? null };
    batch.update(d.ref, { Washer_status: next });
    n++;
  }
  if (!APPLY || n === 0) { console.log(n ? `\nจะแก้ ${n} เครื่อง — รัน: node washer_status.js --apply` : '\nไม่มีอะไรต้องแก้'); return; }
  const file = `backup-status-${new Date().toISOString().replace(/[:.]/g, '-')}.json`;
  fs.writeFileSync(file, JSON.stringify(backup, null, 1));
  await batch.commit();
  console.log(`💾 สำรอง → ${file}\n✅ แก้ ${n} เครื่องแล้ว`);
}
main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

/**
 * washer_count.js — ตั้ง DORMITORY.Washer_count = จำนวนเครื่องที่เปิดใช้ (ไม่นับ maintenance)
 *
 *   node washer_count.js            ดูก่อน (dry-run)
 *   node washer_count.js --apply    เขียนจริง
 *
 * แอปไม่ได้พึ่งฟิลด์นี้ (นับจาก WASHER เองถ้าไม่มี) — ใช้ให้ WebApp/รายงานอ่านง่าย
 * รันซ้ำได้ทุกครั้งที่เพิ่ม/ลบ/ปิดปรับปรุงเครื่อง
 */
const path = require('path');
const admin = require('firebase-admin');

const APPLY = process.argv.includes('--apply');
const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();

async function main() {
  console.log(APPLY ? '✍️  APPLY' : '🔍 DRY-RUN (ใส่ --apply เพื่อเขียนจริง)');
  const [dorms, washers] = await Promise.all([db.collection('DORMITORY').get(), db.collection('WASHER').get()]);
  const count = {};
  for (const w of washers.docs) {
    const dorm = w.get('Dormitory_ID');
    if (!dorm || [2, '2', 'maintenance'].includes(w.get('Washer_status'))) continue;
    count[dorm] = (count[dorm] || 0) + 1;
  }
  const batch = db.batch();
  let n = 0;
  for (const d of dorms.docs) {
    const want = count[d.id] || 0;
    const cur = d.get('Washer_count');
    console.log(`  ${d.id} (${d.get('Dormitory_name') || '-'}): ${cur ?? '-'} → ${want}${cur === want ? ' ✓' : ''}`);
    if (cur !== want) { batch.update(d.ref, { Washer_count: want, updated_at: admin.firestore.FieldValue.serverTimestamp() }); n++; }
  }
  if (!APPLY || n === 0) { console.log(n ? `\nจะแก้ ${n} หอ — รัน: node washer_count.js --apply` : '\nไม่มีอะไรต้องแก้'); return; }
  await batch.commit();
  console.log(`✅ แก้ ${n} หอแล้ว`);
}
main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

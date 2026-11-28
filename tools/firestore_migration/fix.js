/**
 * fix.js — แก้ข้อมูลตามผล audit (28 พ.ย. 2026)
 *
 *   node fix.js            ดูก่อน (dry-run) ยังไม่เขียนอะไร
 *   node fix.js --apply    เขียนจริง + สำรองไว้ที่ backup-fix-<เวลา>.json
 *
 * สิ่งที่ทำ (ตามที่ตกลงแล้ว)
 *   1. ลบ USAGE_HISTORY ที่ชี้ไปเครื่องที่ไม่มีแล้ว / ข้อมูลเสีย (ไม่มี User_ID, created_at, Washer_ID ไม่ใช่ string)
 *   2. ลบ subcollection ตกค้าง USER/{id}/USAGE_HISTORY
 *   3. ลบ OWNER/{id}/NOTIFICATION ที่เป็นเอกสารเปล่า (ไม่มี type และ created_at)
 *   4. ลบหอทดสอบ (ไม่มีใน OWNER_SHIP และไม่มีเครื่องซักผ้า)
 *   5. WASHER_TYPE ที่เครื่องใช้ → "ฝาบน" 14 kg · ลบ WASHER_TYPE / WASHER_BRAND ที่ไม่มีเครื่องใช้
 *   6. แก้ชนิดข้อมูล: Warranty_months, UsageHistory_price → number
 *   7. USER/NOTIFICATION: created_up/updated_up → created_at/updated_at · เติม Notification_ID
 *   8. เติม created_at / updated_at ที่ขาด · OWNER_SHIP: role ว่าง → "owner", share_percentage ขาด → 100
 *   9. ลบ USER.User_eco_points
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const APPLY = process.argv.includes('--apply');
const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();
const FV = admin.firestore.FieldValue;
const NOW = admin.firestore.Timestamp.now();

const TOP_LOAD = { Type_name: 'ฝาบน', Capacity_kg: 14 };

const backup = {};
const ops = new Map();    // path → { kind, ref, data }
const stats = {};
const bump = (k, n = 1) => { stats[k] = (stats[k] || 0) + n; };

function del(doc, why) {
  backup[doc.ref.path] = doc.data();
  ops.set(doc.ref.path, { kind: 'delete', ref: doc.ref });
  bump(why);
}
function upd(doc, data, why) {
  const p = doc.ref.path;
  const cur = ops.get(p);
  if (cur && cur.kind === 'delete') return;
  backup[p] = doc.data();
  if (cur) Object.assign(cur.data, data); else ops.set(p, { kind: 'update', ref: doc.ref, data: { ...data } });
  bump(why);
}
const toNum = v => (typeof v === 'string' && v.trim() !== '' && !isNaN(Number(v))) ? Number(v) : null;

async function main() {
  console.log(`Project: ${serviceAccount.project_id}`);
  console.log(APPLY ? '✍️  โหมด APPLY — เขียนจริง' : '🔍 โหมด DRY-RUN — ยังไม่เขียนอะไร (ใส่ --apply เพื่อเขียนจริง)');
  console.log('🔎 กำลังอ่านข้อมูล...');

  const [washers, types, brands, dorms, ownerships, usage, users, owners, admins, reports, topups] = await Promise.all(
    ['WASHER', 'WASHER_TYPE', 'WASHER_BRAND', 'DORMITORY', 'OWNER_SHIP', 'USAGE_HISTORY', 'USER', 'OWNER', 'ADMIN', 'REPORT', 'TOPUP_HISTORY']
      .map(c => db.collection(c).get()));
  const userNotis = await db.collectionGroup('NOTIFICATION').get();
  const nestedUsage = await db.collectionGroup('USAGE_HISTORY').get();

  const washerIds = new Set(washers.docs.map(d => d.id));
  const usedTypes = new Set(washers.docs.map(d => d.get('Washer_Type_ID')).filter(Boolean));
  const usedBrands = new Set(washers.docs.map(d => d.get('Washer_Brand_ID')).filter(Boolean));
  const ownedDorms = new Set(ownerships.docs.map(d => d.get('Dormitory_ID')).filter(Boolean));
  const washerDorms = new Set(washers.docs.map(d => d.get('Dormitory_ID')).filter(Boolean));

  // 1) USAGE_HISTORY
  for (const d of usage.docs) {
    const x = d.data();
    if (typeof x.Washer_ID !== 'string' || !x.User_ID || !x.created_at) { del(d, 'USAGE_HISTORY: ลบ (ข้อมูลเสีย)'); continue; }
    if (!washerIds.has(x.Washer_ID)) { del(d, 'USAGE_HISTORY: ลบ (เครื่องไม่มีแล้ว)'); continue; }
    const p = toNum(x.UsageHistory_price);
    if (p !== null) upd(d, { UsageHistory_price: p }, 'USAGE_HISTORY: UsageHistory_price → number');
    if (!x.updated_at) upd(d, { updated_at: x.created_at }, 'USAGE_HISTORY: เติม updated_at');
  }

  // 2) USER/{id}/USAGE_HISTORY (ตกค้าง)
  for (const d of nestedUsage.docs) if (d.ref.parent.parent) del(d, 'USER/*/USAGE_HISTORY: ลบ (ตกค้าง)');

  // 3, 7) NOTIFICATION
  for (const d of userNotis.docs) {
    const x = d.data();
    const parentCol = d.ref.parent.parent && d.ref.parent.parent.parent.id;
    if (parentCol === 'OWNER' && !x.type && !x.created_at) { del(d, 'OWNER/*/NOTIFICATION: ลบ (เอกสารเปล่า)'); continue; }
    const data = {};
    if ('created_up' in x) { if (!x.created_at) data.created_at = x.created_up; data.created_up = FV.delete(); }
    if ('updated_up' in x) { if (!x.updated_at) data.updated_at = x.updated_up; data.updated_up = FV.delete(); }
    if (!x.Notification_ID) data.Notification_ID = d.id;
    const created = data.created_at || x.created_at;
    if (!x.updated_at && !data.updated_at && created) data.updated_at = created;
    if (Object.keys(data).length) upd(d, data, `${parentCol}/NOTIFICATION: แก้/เติมฟิลด์`);
  }

  // 4) หอทดสอบ
  for (const d of dorms.docs) {
    if (!ownedDorms.has(d.id) && !washerDorms.has(d.id)) { del(d, 'DORMITORY: ลบ (หอทดสอบ)'); console.log(`   🗑️  DORMITORY/${d.id} (${d.get('Dormitory_name')})`); }
  }

  // 5) WASHER_TYPE / WASHER_BRAND
  for (const d of types.docs) {
    if (!usedTypes.has(d.id)) { del(d, 'WASHER_TYPE: ลบ (ไม่มีเครื่องใช้)'); console.log(`   🗑️  WASHER_TYPE/${d.id} (${d.get('Type_name')})`); continue; }
    const data = {};
    for (const [k, v] of Object.entries(TOP_LOAD)) if (d.get(k) !== v) data[k] = v;
    if (Object.keys(data).length) { data.updated_at = NOW; upd(d, data, 'WASHER_TYPE: → ฝาบน 14 kg'); }
  }
  for (const d of brands.docs) {
    if (!usedBrands.has(d.id)) { del(d, 'WASHER_BRAND: ลบ (ไม่มีเครื่องใช้)'); console.log(`   🗑️  WASHER_BRAND/${d.id} (${d.get('Brand_name')})`); continue; }
    const w = toNum(d.get('Warranty_months'));
    if (w !== null) upd(d, { Warranty_months: w }, 'WASHER_BRAND: Warranty_months → number');
  }

  // 8) เวลาที่ขาด + OWNER_SHIP
  for (const snap of [admins, owners, dorms, ownerships, users]) for (const d of snap.docs) {
    const x = d.data(), data = {};
    if (!x.created_at) data.created_at = x.updated_at || NOW;
    if (!x.updated_at) data.updated_at = x.created_at || data.created_at;
    if (Object.keys(data).length) upd(d, data, `${d.ref.parent.id}: เติม created_at/updated_at`);
  }
  for (const d of ownerships.docs) {
    const data = {};
    if (!d.get('role')) data.role = 'owner';
    if (d.get('share_percentage') == null) data.share_percentage = 100;
    if (Object.keys(data).length) upd(d, data, 'OWNER_SHIP: เติม role/share_percentage');
  }
  for (const snap of [reports, topups]) for (const d of snap.docs) {
    if (!d.get('updated_at') && d.get('created_at')) upd(d, { updated_at: d.get('created_at') }, `${d.ref.parent.id}: เติม updated_at`);
  }

  // 9) USER.User_eco_points
  for (const d of users.docs) if ('User_eco_points' in d.data()) upd(d, { User_eco_points: FV.delete() }, 'USER: ลบ User_eco_points');

  // 10) REPORT ที่อ้างถึงเครื่องที่ไม่มีแล้ว → ลบ
  for (const d of reports.docs) {
    if (d.get('Washer_ID') && !washerIds.has(d.get('Washer_ID'))) del(d, 'REPORT: ลบ (เครื่องไม่มีแล้ว)');
  }

  // 11) OWNER ที่ไม่มีหอใน OWNER_SHIP → ลบ (รวม NOTIFICATION ใต้เจ้าของคนนั้น)
  const ownerIds = new Set(ownerships.docs.map(d => d.get('Owner_ID')));
  for (const d of owners.docs) {
    if (ownerIds.has(d.id)) continue;
    console.log(`   🗑️  OWNER/${d.id} (${d.get('Owner_name') || '-'})`);
    for (const n of userNotis.docs.filter(n => n.ref.path.startsWith(`OWNER/${d.id}/`))) del(n, 'OWNER/*/NOTIFICATION: ลบ (เจ้าของถูกลบ)');
    del(d, 'OWNER: ลบ (ไม่มีหอ)');
  }

  // ── สรุป ──
  const all = [...ops.values()];
  console.log('\n── สรุป ──');
  for (const [k, v] of Object.entries(stats).sort()) console.log(`  ${k}: ${v}`);
  console.log(`  รวม: ลบ ${all.filter(o => o.kind === 'delete').length} เอกสาร · แก้ ${all.filter(o => o.kind === 'update').length} เอกสาร`);

  if (!APPLY) { console.log('\nยังไม่ได้เขียนอะไร — ถ้าถูกต้อง รัน: node fix.js --apply'); return; }

  const file = `backup-fix-${new Date().toISOString().replace(/[:.]/g, '-')}.json`;
  fs.writeFileSync(file, JSON.stringify(backup, null, 1));
  console.log(`\n💾 สำรองข้อมูลเดิม → ${file}`);
  console.log(`✍️  กำลังเขียน ${all.length} รายการ...`);
  const bw = db.bulkWriter();
  for (const op of all) op.kind === 'delete' ? bw.delete(op.ref) : bw.update(op.ref, op.data);
  await bw.close();
  console.log('✅ เสร็จแล้ว');
}

main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

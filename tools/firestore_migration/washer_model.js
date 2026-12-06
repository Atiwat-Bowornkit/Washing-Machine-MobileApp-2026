/**
 * washer_model.js — ตั้งยี่ห้อ + ประเภท/ความจุ ของเครื่องซักผ้า 1 เครื่องให้ตรงกับเครื่องจริง
 *
 *   node washer_model.js                 ดูก่อน (dry-run) — ค่าเริ่มต้น = เครื่องที่ 1 (ต่อ ESP32) · Hitachi SF-100HJ ฝาบน 10 กก.
 *   node washer_model.js --apply         เขียนจริง
 *
 * ตัวเลือก: --washer <Washer_ID> --brand <ชื่อยี่ห้อ> --type <ชื่อประเภท> --capacity <kg> --price <บาท>
 *
 * - ยี่ห้อ/ประเภทที่ชื่อตรงกันมีอยู่แล้ว → ใช้ของเดิม · ไม่มี → สร้างใหม่ (ไม่แก้/ไม่ลบ Samsung · ฝาบน 14 กก. เดิม
 *   เพราะเครื่อง "test 1" ยังใช้อยู่)
 * - แก้เฉพาะ WASHER.Washer_Brand_ID / Washer_Type_ID ของเครื่องที่ระบุ
 * - แอปอ่านความจุจาก WASHER_TYPE.Capacity_kg (การ์ดผ้าในเครื่อง "X / 10 กก." · หน้าซักผ้า)
 */
const path = require('path');
const admin = require('firebase-admin');

const arg = (name, def) => {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 && process.argv[i + 1] ? process.argv[i + 1] : def;
};
const APPLY = process.argv.includes('--apply');
const WASHER_ID = arg('washer', '9RQXPbPJWmp9GGpsFQUw'); // เครื่องที่ 1 · ชั้น 2
const BRAND = arg('brand', 'Hitachi');
const TYPE = arg('type', 'ฝาบน 10 กก.');
const CAPACITY = Number(arg('capacity', '10'));
const PRICE = Number(arg('price', '30'));

const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();
const now = admin.firestore.FieldValue.serverTimestamp();

async function findOrPlan(col, nameField, name, idField, extra) {
  const snap = await db.collection(col).where(nameField, '==', name).limit(1).get();
  if (!snap.empty) return { ref: snap.docs[0].ref, exists: true };
  const ref = db.collection(col).doc();
  return { ref, exists: false, data: { [nameField]: name, [idField]: ref.id, ...extra, created_at: now, updated_at: now } };
}

async function main() {
  console.log(APPLY ? '✍️  APPLY' : '🔍 DRY-RUN (ใส่ --apply เพื่อเขียนจริง)');
  const washerRef = db.collection('WASHER').doc(WASHER_ID);
  const washer = await washerRef.get();
  if (!washer.exists) throw new Error(`ไม่พบ WASHER/${WASHER_ID}`);
  console.log(`เครื่อง: ${washer.get('Washer_name')} (${washer.get('Washer_location') || '-'}) · ${WASHER_ID}`);

  const brand = await findOrPlan('WASHER_BRAND', 'Brand_name', BRAND, 'Washer_Brand_ID', { Service_contact: '', Warranty_months: 3 });
  const type = await findOrPlan('WASHER_TYPE', 'Type_name', TYPE, 'Washer_Type_ID', { Capacity_kg: CAPACITY, Default_price: PRICE });

  console.log(`  ยี่ห้อ  : ${washer.get('Washer_Brand_ID') ?? '-'} → ${brand.ref.id} "${BRAND}"${brand.exists ? ' (มีอยู่แล้ว)' : ' (สร้างใหม่)'}`);
  console.log(`  ประเภท : ${washer.get('Washer_Type_ID') ?? '-'} → ${type.ref.id} "${TYPE}" ${CAPACITY} กก.${type.exists ? ' (มีอยู่แล้ว)' : ' (สร้างใหม่)'}`);
  if (type.exists) {
    const cur = (await type.ref.get()).get('Capacity_kg');
    if (cur !== CAPACITY) console.log(`  ⚠️ ประเภท "${TYPE}" ที่มีอยู่มี Capacity_kg = ${cur} (ไม่แก้ให้)`);
  }
  if (!APPLY) { console.log('\nรัน: node washer_model.js --apply'); return; }

  const batch = db.batch();
  if (!brand.exists) batch.set(brand.ref, brand.data);
  if (!type.exists) batch.set(type.ref, type.data);
  batch.update(washerRef, { Washer_Brand_ID: brand.ref.id, Washer_Type_ID: type.ref.id, updated_at: now });
  await batch.commit();
  console.log('✅ บันทึกแล้ว');
}
main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

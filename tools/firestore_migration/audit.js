/**
 * audit.js — ตรวจฟิลด์ทุก collection เทียบกับ Firebase_Structure (อ่านอย่างเดียว ไม่เขียนอะไร)
 *
 *   node audit.js
 *
 * ผลลัพธ์: แสดงสรุปบนหน้าจอ + บันทึกละเอียดที่ audit-report.json
 *   - ขาด     : ฟิลด์ที่มีในเอกสารโครงสร้าง แต่บางเอกสาร/ทุกเอกสารไม่มี
 *   - เกิน    : ฟิลด์ที่ไม่อยู่ในเอกสารโครงสร้าง
 *   - ชนิดไม่ตรง: เช่น โครงสร้างบอก number แต่ข้อมูลเป็น string
 *   - null    : ฟิลด์ที่มีแต่ค่าเป็น null
 */
const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const serviceAccount = require(path.resolve('./serviceAccountKey.json'));
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();
const { Timestamp, GeoPoint, DocumentReference } = admin.firestore;

// ── อ่านโครงสร้างจาก Firebase_Structure ──  key = "WASHER", "WASHER/QUEUE", "USER/NOTIFICATION" ...
function parseStructure() {
  const txt = fs.readFileSync(path.resolve(__dirname, '../../Firebase_Structure'), 'utf8').split('\n');
  const out = {};
  let top = null, cur = null, depth = 0, mapField = null;
  for (const raw of txt) {
    const line = raw.replace(/\/\/(?!\s*"?\w+"?\s*:).*$/, '');      // ตัดคอมเมนต์ท้ายบรรทัด
    let m;
    if ((m = raw.match(/^Collection:\s*(\w+)/))) { top = m[1]; cur = top; out[cur] = {}; mapField = null; continue; }
    if ((m = raw.match(/^\s+Subcollection:\s*(\w+)/))) { cur = `${top}/${m[1]}`; out[cur] = {}; mapField = null; continue; }
    if ((m = raw.match(/^\/\/\s*WASHER\/\{Washer_ID\}\/(\w+)\//))) { cur = `WASHER/${m[1]}`; out[cur] = {}; continue; }
    if (/^\/\/ ={5,}/.test(raw) && cur && cur.startsWith('WASHER/SENSOR')) { /* จบบล็อก */ }
    if (!cur) continue;
    const f = raw.match(/^\s*(?:\/\/\s*)?"(\w+)"\s*:\s*(?:"(\w+)"|(\{))/);
    if (!f) { if (/^\s*\},?\s*$/.test(line) && mapField) mapField = null; continue; }
    if (mapField && raw.match(/^\s{4,}"(lat|lng)"/)) continue;          // ฟิลด์ย่อยของ map
    if (f[3]) { out[cur][f[1]] = 'map'; mapField = f[1]; continue; }
    out[cur][f[1]] = f[2];
    if (raw.includes('[ไม่บังคับ]')) OPTIONAL.add(`${cur}.${f[1]}`);
  }
  return out;
}
const OPTIONAL = new Set();
const STRUCT = parseStructure();

function typeOf(v) {
  if (v === null) return 'null';
  if (v instanceof Timestamp) return 'timestamp';
  if (v instanceof GeoPoint) return 'geopoint';
  if (v instanceof DocumentReference) return 'reference';
  if (Array.isArray(v)) return 'array';
  if (typeof v === 'object') return 'map';
  return typeof v;   // string | number | boolean
}

const report = {};   // key → { docs, fields: { name: { count, types: {t: n}, examples: [] } } }

function record(key, doc) {
  const r = report[key] = report[key] || { docs: 0, sampleIds: [], fields: {} };
  r.docs++;
  if (r.sampleIds.length < 3) r.sampleIds.push(doc.ref.path);
  const data = doc.data();
  for (const [k, v] of Object.entries(data)) {
    const f = r.fields[k] = r.fields[k] || { count: 0, types: {}, examples: [] };
    f.count++;
    const t = typeOf(v);
    f.types[t] = (f.types[t] || 0) + 1;
    if (f.examples.length < 3) {
      let ex = v;
      if (t === 'timestamp') ex = v.toDate().toISOString();
      else if (t === 'map' || t === 'array') ex = JSON.stringify(v).slice(0, 80);
      else if (t === 'string') ex = v.slice(0, 60);
      if (!f.examples.includes(ex)) f.examples.push(ex);
    }
  }
}

async function main() {
  console.log(`Project: ${serviceAccount.project_id} · อ่านอย่างเดียว\n`);
  const tops = await db.listCollections();
  const subNames = new Set();
  for (const col of tops) {
    const snap = await col.get();
    console.log(`⏳ ${col.id}: ${snap.size}`);
    for (const d of snap.docs) record(col.id, d);
  }
  // หา subcollection ทุกชื่อจากโครงสร้าง + ชื่อที่รู้จัก แล้วอ่านด้วย collectionGroup
  for (const k of Object.keys(STRUCT)) if (k.includes('/')) subNames.add(k.split('/')[1]);
  ['NOTIFICATION', 'QUEUE', 'SENSOR_HISTORY', 'USAGE_HISTORY'].forEach(n => subNames.add(n));
  for (const name of subNames) {
    const snap = await db.collectionGroup(name).get();
    const sub = snap.docs.filter(d => d.ref.parent.parent);     // เอาเฉพาะที่เป็น subcollection
    console.log(`⏳ */${name}: ${sub.length}`);
    for (const d of sub) record(`${d.ref.parent.parent.parent.id}/${name}`, d);
  }

  // ── เทียบกับโครงสร้าง ──
  const summary = {};
  const allKeys = new Set([...Object.keys(STRUCT), ...Object.keys(report)]);
  for (const key of [...allKeys].sort()) {
    const exp = STRUCT[key];
    const got = report[key];
    const s = summary[key] = { docs: got ? got.docs : 0, inStructure: !!exp, missing: [], extra: [], typeMismatch: [], nulls: [] };
    if (!got) continue;
    if (exp) for (const [f, t] of Object.entries(exp)) {
      const g = got.fields[f];
      const opt = OPTIONAL.has(`${key.includes('/') ? key : key}.${f}`) || OPTIONAL.has(`${key.split('/')[0] === 'USER' || key.split('/')[0] === 'OWNER' ? key : key}.${f}`);
      if (!opt) {
        if (!g) s.missing.push({ field: f, missingIn: got.docs });
        else if (g.count < got.docs) s.missing.push({ field: f, missingIn: got.docs - g.count });
      }
      if (g) {
        const actual = Object.keys(g.types).filter(x => x !== 'null');
        const bad = actual.filter(x => x !== t);
        if (bad.length) s.typeMismatch.push({ field: f, expected: t, actual: g.types, examples: g.examples });
        if (g.types.null) s.nulls.push({ field: f, count: g.types.null });
      }
    }
    for (const [f, g] of Object.entries(got.fields)) {
      if (!exp || !(f in exp)) s.extra.push({ field: f, count: g.count, types: g.types, examples: g.examples });
    }
  }

  fs.writeFileSync('audit-report.json', JSON.stringify({ generatedAt: new Date().toISOString(), structure: STRUCT, summary, raw: report }, null, 1));

  console.log('\n══════════ สรุป ══════════');
  for (const [key, s] of Object.entries(summary)) {
    const flag = !s.inStructure ? '❓ ไม่อยู่ในโครงสร้าง' : (s.missing.length || s.extra.length || s.typeMismatch.length) ? '⚠️' : '✅';
    console.log(`\n${flag} ${key} (${s.docs} เอกสาร)`);
    s.missing.forEach(m => console.log(`   ขาด   ${m.field} (ไม่มีใน ${m.missingIn} เอกสาร)`));
    s.extra.forEach(e => console.log(`   เกิน   ${e.field} (${e.count}) ${JSON.stringify(e.types)}`));
    s.typeMismatch.forEach(t => console.log(`   ชนิด   ${t.field}: ควรเป็น ${t.expected} แต่พบ ${JSON.stringify(t.actual)}`));
    s.nulls.forEach(n => console.log(`   null   ${n.field} (${n.count})`));
  }
  console.log('\n📄 รายละเอียดเต็ม: audit-report.json');
}

main().catch(e => { console.error('❌', e.message || e); process.exit(1); });

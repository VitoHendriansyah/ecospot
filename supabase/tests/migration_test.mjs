// Local PostgreSQL/PostGIS execution. Supabase auth/storage schemas are minimal
// fixtures; this does not replace testing the hosted Auth and Storage APIs.
import { PGlite } from '@electric-sql/pglite';
import { postgis } from '@electric-sql/pglite-postgis';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';

const migrations = process.argv[2] ?? fileURLToPath(new URL('../migrations', import.meta.url));
const db = new PGlite({ extensions: { postgis } });
let checks = 0;
async function ok(label, action) {
  await action(); checks++; console.log(`PASS ${label}`);
}
async function denied(sql, pattern) {
  await assert.rejects(db.exec(sql), pattern);
}
async function value(sql) { return Object.values((await db.query(sql)).rows[0])[0]; }
const w = '00000000-0000-0000-0000-000000000001';
const w2 = '00000000-0000-0000-0000-000000000002';
const officer = '00000000-0000-0000-0000-000000000003';
const admin = '00000000-0000-0000-0000-000000000004';
const report = '10000000-0000-0000-0000-000000000001';
const rejected = '10000000-0000-0000-0000-000000000002';
async function asUser(id) {
  await db.exec(`reset role; select set_config('request.jwt.claim.sub','${id}',false); set role authenticated;`);
}
try {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.uid() to anon, authenticated;
    create schema storage;
    create table storage.buckets(id text primary key, name text, public boolean);
    create table storage.objects(id uuid default gen_random_uuid(), bucket_id text references storage.buckets(id), name text);
    alter table storage.objects enable row level security;
    create function storage.foldername(name text) returns text[] language sql immutable as
      $$ select (string_to_array(name,'/'))[1:array_length(string_to_array(name,'/'),1)-1] $$;
    grant usage on schema storage to anon, authenticated;
    grant select,insert,update,delete on storage.objects to anon, authenticated;
  `);
  // PGlite has no pg_net/Vault extensions. Test their boundary with explicit
  // fixtures; the webhook trigger/function SQL below is otherwise unmodified.
  await db.exec(`
    create schema vault;
    create table vault.decrypted_secrets(name text primary key, decrypted_secret text);
    create schema net;
    create table net.requests(id bigserial primary key, url text, headers jsonb, body jsonb, timeout_milliseconds int);
    create function net.http_post(url text, headers jsonb, body jsonb, timeout_milliseconds int)
      returns bigint language sql as $$
      insert into net.requests(url,headers,body,timeout_milliseconds)
        values ($1,$2,$3,$4) returning id $$;
  `);
  const routingFiles = readdirSync(migrations).filter(f => /^2026112400000[23]_/.test(f)).sort();
  const recapFiles = readdirSync(migrations).filter(f => /^2026112500000[01]_region_.*[.]sql$/.test(f)).sort();
  for (const file of readdirSync(migrations).filter(f => f.endsWith('.sql') && !routingFiles.includes(f) && !recapFiles.includes(f) && f !== '20261218000000_guest_mode.sql').sort()) {
    let sql = readFileSync(resolve(migrations, file), 'utf8');
    if (file === '20261025000000_push_webhooks.sql') {
      sql = sql.replace(/^create extension if not exists (pg_net|supabase_vault).*;$/gm, '-- pg_net/Vault boundary fixtures above');
    }
    await ok(`migration ${file}`, () => db.exec(sql));
  }
  const {loadSources,generateSql}=await import(pathToFileURL(resolve(migrations,'../../scripts/import-wilayah.mjs')));
  let {rows}=loadSources();
  if(process.argv.includes('--wilayah-fixture')) {
    // Isolated geometry fixtures, never an import output or replacement source.
    console.log('WILAYAH: controlled rectangular test polygons; source import is tested separately.');
    rows=rows.map((row,i)=>({...row,geometry:{type:'Polygon',coordinates:[i===0
      ? [[103,-1],[105,-1],[105,2],[103,2],[103,-1]]
      : [[110+i*.1,3],[110+i*.1+.05,3],[110+i*.1+.05,3.05],[110+i*.1,3.05],[110+i*.1,3]]]}}));
  }
  await ok('import source wilayah',()=>db.exec(generateSql(rows)));
  const {wilayahChecks,wilayahAccessChecks}=await import(pathToFileURL(resolve(migrations,'../tests/wilayah_checks.mjs')));
  await wilayahChecks(db,ok,generateSql,rows);
  // Explicit region default for older regression fixtures whose locations are global.
  // This exists only in the isolated test database, never in a migration.
  const fixtureWilayah=(await db.query("select id from wilayah where kode_kemendagri='21.72.01.1001'")).rows[0].id;
  await db.exec(`alter table reports alter column wilayah_id set default '${fixtureWilayah}'::uuid`);
  await db.exec(`insert into auth.users values
    ('${w}','{"nama":"Warga","peran":"admin"}'),
    ('${w2}','{"nama":"Warga lain"}'),
    ('${officer}','{"nama":"Petugas"}'),
    ('${admin}','{"nama":"Admin"}');`);
  await ok('signup metadata cannot promote user', async () => {
    assert.equal(await value(`select peran from profiles where id='${w}'`), 'warga');
  });
  await db.exec(`update profiles set peran='admin' where id='${admin}';
    update profiles set peran='petugas' where id='${officer}';`);
  await asUser(w);
  await ok('profiles public fields readable, token hidden', async () => {
    assert.equal((await db.query('select id,nama,peran from profiles')).rows.length, 4);
    await denied('select fcm_token from profiles', /permission denied/);
    await db.exec("update profiles set fcm_token='owner-token' where id=auth.uid()");
    assert.equal(await value('select get_my_fcm_token()'), 'owner-token');
  });
  await ok('warga cannot promote own role', () => denied("update profiles set peran='admin' where id=auth.uid()", /Hanya admin/));
  await ok('report insertion and initial log', async () => {
    await db.exec(`insert into reports (id,reporter_id,lokasi,jenis_sampah,volume) values
      ('${report}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'plastik','kecil'),
      ('${rejected}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'organik','sedang');`);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${report}'`), 1);
  });
  await ok('cannot insert report on behalf of another user', () => denied(
    `insert into reports(reporter_id,lokasi,jenis_sampah,volume) values ('${w2}',extensions.st_setsrid(extensions.st_makepoint(104,1),4326),'plastik','kecil')`, /row-level security/));
  await ok('status logs cannot be forged', () => denied(
    `insert into status_logs(report_id,status) values ('${report}','selesai')`, /permission denied/));
  await ok('support count increments, duplicate fails, delete decrements', async () => {
    await db.exec(`insert into report_supports(report_id,user_id) values ('${report}','${w}')`);
    assert.equal(await value(`select support_count from reports where id='${report}'`), 1);
    await denied(`insert into report_supports(report_id,user_id) values ('${report}','${w}')`, /unique constraint/);
    await db.exec(`delete from report_supports where report_id='${report}'`);
    assert.equal(await value(`select support_count from reports where id='${report}'`), 0);
  });
  await asUser(admin);
  await ok('admin cannot demote self', () => denied("update profiles set peran='warga' where id=auth.uid()", /menurunkan/));
  await ok('admin cannot read another FCM token', async () => {
    assert.equal(await value('select get_my_fcm_token()'), null);
    await denied('select fcm_token from profiles', /permission denied/);
  });
  await ok('illegal transition rejected', () => denied(`update reports set status='selesai' where id='${report}'`, /tidak diizinkan/));
  await ok('rejection requires reason', () => denied(`update reports set status='ditolak' where id='${rejected}'`, /Alasan penolakan/));
  await db.exec(`update reports set status='ditolak',alasan_penolakan='Bukan titik sampah' where id='${rejected}';
    update reports set status='diverifikasi' where id='${report}';`);
  await ok('verification timestamp and actor recorded', async () => {
    assert.equal(await value(`select verified_by from reports where id='${report}'`), admin);
    assert.equal(await value(`select verified_at is not null from reports where id='${report}'`), true);
  });
  await asUser(officer);
  await ok('officer reads public report but cannot change unassigned report', async () => {
    assert.equal(await value(`select count(*)::int from reports where id='${report}'`), 1);
    const result = await db.query(`update reports set status='diproses' where id='${report}' returning id`);
    assert.equal(result.rows.length, 0);
  });
  await ok('rejected report and photos hidden from officer', async () => {
    assert.equal(await value(`select count(*)::int from reports where id='${rejected}'`), 0);
  });
  await asUser(admin);
  await ok('assignment keeps verified status and does not add status log', async () => {
    await db.exec(`update reports set assigned_to='${officer}' where id='${report}'`);
    assert.equal(await value(`select status from reports where id='${report}'`), 'diverifikasi');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${report}'`), 2);
  });
  await asUser(officer);
  await ok('officer cannot rewrite report fields or assignment', () => denied(
    `update reports set reporter_id='${w2}' where id='${report}'`, /Kolom otomatis/));
  await db.exec(`update reports set status='diproses' where id='${report}'`);
  await ok('completion requires evidence', () => denied(`update reports set status='selesai' where id='${report}'`, /foto bukti/));
  await db.exec(`insert into report_photos(report_id,url,tipe) values ('${report}','https://example.invalid/evidence.jpg','sesudah');
    update reports set status='selesai' where id='${report}';`);
  await ok('completion timestamp and four logs', async () => {
    assert.equal(await value(`select resolved_at is not null from reports where id='${report}'`), true);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${report}'`), 4);
  });
  await ok('completed status cannot be reverted', () => denied(`update reports set status='diproses' where id='${report}'`, /tidak diizinkan/));
  await asUser(w);
  await ok('reporter still reads rejected report', async () => {
    assert.equal(await value(`select count(*)::int from reports where id='${rejected}'`), 1);
  });
  await ok('nearby RPC excludes rejected and completed reports', async () => {
    assert.equal(await value('select count(*)::int from nearby_reports(0.92,104.45,50)'), 0);
  });
  await db.exec(`insert into reports(reporter_id,lokasi,jenis_sampah,volume,deskripsi) values
    ('${w}',extensions.st_project(extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326)::extensions.geography,49,0),'plastik','kecil','49m'),
    ('${w}',extensions.st_project(extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326)::extensions.geography,51,0),'plastik','kecil','51m');`);
  await ok('PostGIS 50m boundary includes 49m and excludes 51m', async () => {
    const rows = (await db.query('select deskripsi from nearby_reports(0.92,104.45,50)')).rows;
    assert.deepEqual(rows, [{ deskripsi: '49m' }]);
  });
  await ok('invalid radius rejected', () => denied('select * from nearby_reports(0.92,104.45,-1)', /tidak valid/));
  await ok('storage upload restricted to owner folder', async () => {
    await db.exec(`insert into storage.objects(bucket_id,name) values ('report-photos','${w}/sample.jpg')`);
    await denied(`insert into storage.objects(bucket_id,name) values ('report-photos','${w2}/sample.jpg')`, /row-level security/);
  });
  await db.exec('reset role; set role anon;');
  await ok('anonymous cannot read reports or execute nearby RPC', async () => {
    await denied('select * from reports', /permission denied/);
    await denied('select * from nearby_reports(0.92,104.45,50)', /permission denied/);
  });
  await ok('public bucket allows anonymous reads, not uploads', async () => {
    assert.equal(await value('select count(*)::int from storage.objects'), 1);
    await denied(`insert into storage.objects(bucket_id,name) values ('report-photos','${w}/anon.jpg')`, /row-level security/);
  });
  await db.exec("reset role; select set_config('request.jwt.claim.sub','',false);");
  const seedPath = resolve(migrations, '../seed_phase2.sql');
  const seedSql = readFileSync(seedPath, 'utf8');
  await ok('phase2 seed follows transitions and is repeatable', async () => {
    await db.exec(seedSql);
    await db.exec(seedSql);
    const rows = (await db.query("select status::text, support_count from reports where id::text like '20000000-%' order by id")).rows;
    assert.deepEqual(rows.map(r => r.status), ['baru','diverifikasi','diproses','selesai','ditolak']);
    assert.equal(rows[0].support_count, 2);
    const point = await value("select lokasi::text from reports where id='20000000-0000-0000-0000-000000000001'");
    assert.match(point, /^0101000020E6100000/i);
    console.log('PostGIS geography encoding: EWKB, SRID 4326');
  });
  const submission = '30000000-0000-0000-0000-000000000001';
  const photoIds = [1,2,3].map(n => `40000000-0000-0000-0000-00000000000${n}`);
  const photosFor = (id, owner = w) => photoIds.map(photoId => {
    const path = `${owner}/${id}/${photoId}.jpg`;
    return { id: photoId, path, url: `https://example.supabase.co/storage/v1/object/public/report-photos/${path}` };
  });
  function rpc(id = submission, photos = photosFor(id), description = 'Uji Fase 3', lat = 0.9187) {
    return `select create_report_with_photos('${id}',${lat},104.4553,'plastik','sedang',
      '${description}','${JSON.stringify(photos)}'::jsonb)`;
  }
  async function uploadFixtures(id, owner = w) {
    for (const p of photosFor(id, owner)) {
      await db.exec(`insert into storage.objects(bucket_id,name) values ('report-photos','${p.path}')`);
    }
  }
  await asUser(w);
  await ok('phase3 rejects missing photos/location and excessive description', async () => {
    await denied(rpc(submission, []), /1–3 foto/);
    await denied(rpc(submission, photosFor(submission), 'x'.repeat(301)), /tidak valid/);
    await denied(rpc(submission, photosFor(submission), '', 100), /tidak valid/);
    await denied(rpc(submission, photosFor(submission), '', 'NULL'), /tidak valid/);
    await denied(rpc(submission, [...photosFor(submission), photosFor(submission)[0]]), /1–3 foto/);
  });
  await ok('phase3 requires uploaded files and own storage prefix', async () => {
    await denied(rpc(), /belum berhasil/);
    await denied(rpc(submission, photosFor(submission, w2)), /belum berhasil/);
  });
  await uploadFixtures(submission);
  await ok('phase3 atomic report with 3 before photos and initial Baru log', async () => {
    const result = await value(rpc());
    assert.equal(result.id, submission);
    assert.equal(result.status, 'baru');
    assert.deepEqual(result.lokasi.coordinates, [104.4553, 0.9187]);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${submission}' and tipe='sebelum'`), 3);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${submission}'`), 1);
  });
  await ok('phase3 repeated request returns same report, no duplicate photos or logs', async () => {
    await db.exec(rpc());
    assert.equal(await value(`select count(*)::int from reports where id='${submission}'`), 1);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${submission}'`), 3);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${submission}'`), 1);
    await denied(rpc(submission, photosFor(submission), 'Changed payload'), /berbeda/);
  });
  await ok('phase3 photo insert failure rolls back report and status log', async () => {
    const failed = '30000000-0000-0000-0000-000000000002';
    await uploadFixtures(failed);
    // Reusing the existing photo UUID causes a PK conflict after the report insert.
    await denied(rpc(failed), /unique constraint/);
    assert.equal(await value(`select count(*)::int from reports where id='${failed}'`), 0);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${failed}'`), 0);
  });
  await asUser(w2);
  await ok('phase3 another warga cannot reuse report or photo paths', () => denied(rpc(), /belum berhasil/));
  await asUser(officer);
  await ok('phase3 officer cannot create report via RPC', () => denied(rpc(), /Hanya warga/));
  await asUser(admin);
  await ok('phase3 admin cannot create report via RPC', () => denied(rpc(), /Hanya warga/));
  await db.exec('reset role; set role anon;');
  await ok('phase3 anonymous cannot execute RPC', () => denied(rpc(), /permission denied/));
  await asUser(w);
  await ok('phase4 own history includes rejection and timeline rows come from trigger', async () => {
    assert.equal(await value(`select count(*)::int from reports where reporter_id=auth.uid() and id='${rejected}'`), 1);
    const logs = (await db.query(`select status::text,created_at,diubah_oleh from status_logs where report_id='${report}'`)).rows;
    assert.equal(logs.length, 4);
    assert.deepEqual(logs.map(r => r.status).sort(), ['baru','diverifikasi','diproses','selesai'].sort());
    assert.ok(logs.every(r => r.created_at));
  });
  await asUser(w2);
  await ok('phase4 unrelated warga can read general detail but not its timeline or rejected history', async () => {
    assert.equal(await value(`select count(*)::int from reports where id='${report}'`), 1);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${report}'`), 0);
    assert.equal(await value(`select count(*)::int from reports where id='${rejected}'`), 0);
  });
  await asUser(officer);
  await ok('phase4 assigned officer reads actual timeline', async () => {
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${report}'`), 4);
  });
  await asUser(admin);
  await ok('phase4 admin reads rejection reason and timeline', async () => {
    assert.equal(await value(`select alasan_penolakan from reports where id='${rejected}'`), 'Bukan titik sampah');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${rejected}'`), 2);
  });
  await asUser(w);
  await db.exec(`insert into report_photos(report_id,url,tipe)
    values ('${rejected}','https://example.invalid/rejected-before.jpg','sebelum')`);
  for (const [id, role, allowed] of [[w, 'reporter', true], [admin, 'admin', true],
    [w2, 'unrelated warga', false], [officer, 'officer', false]]) {
    await asUser(id);
    await ok(`rejected access: ${role} ${allowed ? 'can read' : 'cannot read'} report, photos and timeline`, async () => {
      const rows = (await db.query(`select alasan_penolakan from reports where id='${rejected}'`)).rows;
      assert.equal(rows.length, allowed ? 1 : 0);
      if (allowed) assert.equal(rows[0].alasan_penolakan, 'Bukan titik sampah');
      assert.equal(await value(`select count(*)::int from report_photos where report_id='${rejected}'`), allowed ? 1 : 0);
      assert.equal(await value(`select count(*)::int from status_logs where report_id='${rejected}'`), allowed ? 2 : 0);
      // Same exclusion as the public map query, even for admin/reporter.
      assert.equal(await value(`select count(*)::int from reports where id='${rejected}' and status <> 'ditolak'`), 0);
    });
  }
  const adminVerify = '50000000-0000-0000-0000-000000000001';
  const adminReject = '50000000-0000-0000-0000-000000000002';
  await asUser(w);
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume) values
    ('${adminVerify}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'plastik','kecil'),
    ('${adminReject}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'organik','sedang');`);
  await asUser(admin);
  await ok('phase5 verify conditional update uses trigger actor, timestamp and status log', async () => {
    const rows = (await db.query(`update reports set status='diverifikasi' where id='${adminVerify}' and status='baru' returning status,verified_by,verified_at`)).rows;
    assert.equal(rows[0].status, 'diverifikasi');
    assert.equal(rows[0].verified_by, admin);
    assert.ok(rows[0].verified_at);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 2);
    assert.equal(await value(`select diubah_oleh from status_logs where report_id='${adminVerify}' and status='diverifikasi'`), admin);
  });
  await ok('phase5 stale competing admin action cannot overwrite verified report or add logs', async () => {
    const rows = (await db.query(`update reports set status='ditolak',alasan_penolakan='Stale action' where id='${adminVerify}' and status='baru' returning id`)).rows;
    assert.equal(rows.length, 0);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 2);
  });
  await ok('phase5 blank rejection is rolled back without extra log', async () => {
    await denied(`update reports set status='ditolak',alasan_penolakan='   ' where id='${adminReject}' and status='baru'`, /Alasan penolakan/);
    assert.equal(await value(`select status from reports where id='${adminReject}'`), 'baru');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminReject}'`), 1);
  });
  await ok('phase5 assignment refuses Baru report and non-officer target', async () => {
    await denied(`update reports set assigned_to='${officer}' where id='${adminReject}'`, /Penugasan hanya/);
    await denied(`update reports set assigned_to='${w2}' where id='${adminVerify}'`, /peran Petugas/);
  });
  await ok('phase5 rejection stores reason and automatic log note with actor', async () => {
    await db.exec(`update reports set status='ditolak',alasan_penolakan='Bukan pembuangan liar' where id='${adminReject}' and status='baru'`);
    const log = (await db.query(`select catatan,diubah_oleh from status_logs where report_id='${adminReject}' and status='ditolak'`)).rows[0];
    assert.equal(log.catatan, 'Bukan pembuangan liar');
    assert.equal(log.diubah_oleh, admin);
  });
  await ok('phase5 assignment preserves Diverifikasi and does not fabricate a status log', async () => {
    const rows = (await db.query(`update reports set assigned_to='${officer}' where id='${adminVerify}' and status='diverifikasi' and assigned_to is null returning status,assigned_to`)).rows;
    assert.equal(rows[0].status, 'diverifikasi');
    assert.equal(rows[0].assigned_to, officer);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 2);
    const stale = (await db.query(`update reports set assigned_to='${officer}' where id='${adminVerify}' and assigned_to is null returning id`)).rows;
    assert.equal(stale.length, 0);
  });
  await asUser(officer);
  await ok('phase6 assigned tasks use own assignment; start creates one Diproses log', async () => {
    const rows = (await db.query(`update reports set status='diproses' where id='${adminVerify}' and assigned_to=auth.uid() and status='diverifikasi' returning status`)).rows;
    assert.equal(rows[0].status, 'diproses');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 3);
    assert.equal(await value(`select diubah_oleh from status_logs where report_id='${adminVerify}' and status='diproses'`), officer);
  });
  await ok('phase6 no evidence means completion rolls back and status stays Diproses', async () => {
    await denied(`update reports set status='selesai' where id='${adminVerify}' and assigned_to=auth.uid() and status='diproses'`, /foto bukti/);
    assert.equal(await value(`select status from reports where id='${adminVerify}'`), 'diproses');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 3);
  });
  await asUser(w2);
  await ok('phase6 unrelated user cannot change status or append after evidence', async () => {
    assert.equal((await db.query(`update reports set status='selesai' where id='${adminVerify}' returning id`)).rows.length, 0);
    await denied(`insert into report_photos(report_id,url,tipe) values ('${adminVerify}','https://example.test/no.jpg','sesudah')`, /row-level security/);
  });
  await asUser(officer);
  await ok('phase6 storage upload and after evidence precede completion; actor and resolved time are automatic', async () => {
    const path = `${officer}/${adminVerify}/sesudah-proof.jpg`;
    await db.exec(`insert into storage.objects(bucket_id,name) values ('report-photos','${path}')`);
    await db.exec(`insert into report_photos(report_id,url,tipe) values ('${adminVerify}','https://example.test/${path}','sesudah')`);
    const result = (await db.query(`update reports set status='selesai' where id='${adminVerify}' and assigned_to=auth.uid() and status='diproses' returning status,resolved_at`)).rows[0];
    assert.equal(result.status, 'selesai');
    assert.ok(result.resolved_at);
    assert.equal(await value(`select diubah_oleh from status_logs where report_id='${adminVerify}' and status='selesai'`), officer);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 4);
    assert.equal((await db.query(`update reports set status='selesai' where id='${adminVerify}' and status='diproses' returning id`)).rows.length, 0);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${adminVerify}'`), 4);
  });
  await asUser(w);
  await ok('phase6 reporter sees full three-account timeline and after photo', async () => {
    const logs = (await db.query(`select status::text,diubah_oleh from status_logs where report_id='${adminVerify}'`)).rows;
    assert.equal(logs.find(r => r.status === 'baru').diubah_oleh, w);
    assert.equal(logs.find(r => r.status === 'diverifikasi').diubah_oleh, admin);
    assert.equal(logs.find(r => r.status === 'diproses').diubah_oleh, officer);
    assert.equal(logs.find(r => r.status === 'selesai').diubah_oleh, officer);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${adminVerify}' and tipe='sesudah'`), 1);
  });
  const interactionReport = '70000000-0000-0000-0000-000000000001';
  const interactionComment = '71000000-0000-0000-0000-000000000001';
  await asUser(w);
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume) values
    ('${interactionReport}','${w}',extensions.st_setsrid(extensions.st_makepoint(105,1),4326),'plastik','kecil')`);
  await asUser(w2);
  await ok('phase7 support unique pair updates count once and never changes status/logs', async () => {
    await db.exec(`insert into report_supports(report_id,user_id) values ('${interactionReport}','${w2}')`);
    assert.equal(await value(`select support_count from reports where id='${interactionReport}'`), 1);
    await denied(`insert into report_supports(report_id,user_id) values ('${interactionReport}','${w2}')`, /unique constraint/);
    assert.equal(await value(`select support_count from reports where id='${interactionReport}'`), 1);
    assert.equal(await value(`select status from reports where id='${interactionReport}'`), 'baru');
  });
  await ok('phase7 support cannot spoof another user', async () => {
    await denied(`insert into report_supports(report_id,user_id) values ('${interactionReport}','${w}')`, /row-level security/);
  });
  await ok('phase7 comments enforce 1-500 characters and own author with RLS', async () => {
    await denied(`insert into comments(report_id,user_id,isi) values ('${interactionReport}','${w2}','')`, /check constraint/);
    await denied(`insert into comments(report_id,user_id,isi) values ('${interactionReport}','${w2}',repeat('a',501))`, /check constraint/);
    await denied(`insert into comments(report_id,user_id,isi) values ('${interactionReport}','${w}','Spoof')`, /row-level security/);
    await db.exec(`insert into comments(id,report_id,user_id,isi) values ('${interactionComment}','${interactionReport}','${w2}',repeat('a',500))`);
    assert.equal(await value(`select char_length(isi)::int from comments where id='${interactionComment}'`), 500);
  });
  await ok('phase7 retrying same comment primary key cannot duplicate it', async () => {
    await denied(`insert into comments(id,report_id,user_id,isi) values ('${interactionComment}','${interactionReport}','${w2}',repeat('a',500))`, /unique constraint/);
    assert.equal(await value(`select count(*)::int from comments where id='${interactionComment}'`), 1);
  });
  await asUser(officer);
  await ok('phase7 another signed-in role can read comments with public author name and support once', async () => {
    assert.equal(await value(`select p.nama from comments c join profiles p on p.id=c.user_id where c.id='${interactionComment}'`), 'Warga lain');
    await db.exec(`insert into report_supports(report_id,user_id) values ('${interactionReport}','${officer}')`);
    assert.equal(await value(`select support_count from reports where id='${interactionReport}'`), 2);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${interactionReport}'`), 0);
  });
  await asUser(w);
  await ok('phase7 nearby warning uses active reports and original report remains unchanged when supported', async () => {
    const nearby = (await db.query('select id,support_count from nearby_reports(1,105,50)')).rows;
    assert.equal(nearby.length, 1);
    assert.equal(nearby[0].id, interactionReport);
    assert.equal(nearby[0].support_count, 2);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${interactionReport}'`), 1);
  });
  await db.exec('reset role');
  await ok('phase9 server can read push columns and clear expired tokens without user identity', async () => {
    await db.exec("select set_config('request.jwt.claim.sub','',false); set role service_role");
    assert.ok((await db.query('select id,reporter_id,assigned_to,status,updated_at from reports limit 1')).rows.length > 0);
    assert.ok((await db.query('select id,report_id,status from status_logs limit 1')).rows.length > 0);
    assert.equal((await db.query(`select id,peran,fcm_token from profiles where id='${w}'`)).rows.length, 1);
    await db.exec(`update profiles set fcm_token=null where id='${w}'`);
    assert.equal(await value(`select fcm_token is null from profiles where id='${w}'`), true);
  });
  await ok('phase9 server grant cannot edit reports/logs, rename users or read unnecessary columns', async () => {
    await denied(`update reports set status='selesai' where id='${report}'`, /permission denied/);
    await denied(`update profiles set nama='Changed' where id='${w}'`, /permission denied/);
    await denied('select nama from profiles', /permission denied/);
    await denied('delete from status_logs', /permission denied/);
  });
  await db.exec('reset role');
  await ok('phase9 trigger function cannot be called by authenticated clients', async () => {
    assert.equal(await value("select has_function_privilege('authenticated','public.dispatch_report_push()','EXECUTE')"), false);
    assert.equal(await value("select has_function_privilege('anon','public.dispatch_report_push()','EXECUTE')"), false);
  });
  await ok('phase9 missing Vault config leaves reporting unchanged and makes no HTTP request', async () => {
    assert.equal(await value('select count(*)::int from net.requests'), 0);
  });
  await db.exec(`insert into vault.decrypted_secrets values
    ('ecospot_push_url','https://example.supabase.co/functions/v1/send-push'),
    ('ecospot_push_webhook_secret','fixture-only-secret');`);
  const pushReport = '10000000-0000-0000-0000-000000000090';
  await asUser(w);
  await ok('phase9 new report enqueues only admin event, not duplicate initial Baru log', async () => {
    await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume) values
      ('${pushReport}','${w}',extensions.st_setsrid(extensions.st_makepoint(104,1),4326),'plastik','kecil')`);
    await db.exec('reset role');
    assert.equal(await value('select count(*)::int from net.requests'), 1);
    assert.equal(await value("select body->>'table' from net.requests order by id desc limit 1"), 'reports');
    assert.equal(await value("select body->>'type' from net.requests order by id desc limit 1"), 'INSERT');
    assert.equal(await value('select timeout_milliseconds from net.requests order by id desc limit 1'), 30000);
  });
  await asUser(admin);
  await ok('phase9 verified log enqueues status notification with actual stored log ID', async () => {
    await db.exec(`update reports set status='diverifikasi' where id='${pushReport}'`);
    await db.exec('reset role');
    assert.equal(await value('select count(*)::int from net.requests'), 2);
    assert.equal(await value("select body->>'table' from net.requests order by id desc limit 1"), 'status_logs');
    assert.equal(await value(`select (select body->'record'->>'id' from net.requests order by id desc limit 1) =
      (select id::text from status_logs where report_id='${pushReport}' and status='diverifikasi')`), true);
  });
  await asUser(admin);
  await ok('phase9 assignment enqueues old/new assignee without another status log', async () => {
    await db.exec(`update reports set assigned_to='${officer}' where id='${pushReport}'`);
    await db.exec('reset role');
    assert.equal(await value('select count(*)::int from net.requests'), 3);
    assert.equal(await value("select body->'record'->>'assigned_to' from net.requests order by id desc limit 1"), officer);
    assert.equal(await value("select body->'old_record'->>'assigned_to' from net.requests order by id desc limit 1"), null);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${pushReport}'`), 2);
  });
  await asUser(admin);
  await ok('phase9 assigning same officer does not enqueue again', async () => {
    await db.exec(`update reports set assigned_to='${officer}' where id='${pushReport}'`);
    await db.exec('reset role');
    assert.equal(await value('select count(*)::int from net.requests'), 3);
  });
  await db.exec(`create or replace function net.http_post(url text, headers jsonb, body jsonb, timeout_milliseconds int)
    returns bigint language plpgsql as $$ begin raise exception 'fixture transport failure'; end $$;`);
  await asUser(officer);
  await ok('phase9 enqueue failure never rolls back valid status/log', async () => {
    await db.exec(`update reports set status='diproses' where id='${pushReport}'`);
    assert.equal(await value(`select status from reports where id='${pushReport}'`), 'diproses');
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${pushReport}' and status='diproses'`), 1);
  });
  await db.exec("reset role; select set_config('request.jwt.claim.sub','',false)");
  await ok('phase11 Google metadata names and roles stay controlled by signup trigger', async () => {
    const google = '00000000-0000-0000-0000-000000000011';
    await db.exec(`insert into auth.users values ('${google}', '{"full_name":"Google Warga","peran":"admin"}')`);
    assert.equal(await value(`select nama from profiles where id='${google}'`), 'Google Warga');
    assert.equal(await value(`select peran from profiles where id='${google}'`), 'warga');
  });
  await ok('phase11 nama takes precedence and name fallback supports other Google metadata', async () => {
    await db.exec(`insert into auth.users values
      ('00000000-0000-0000-0000-000000000012','{"nama":"Email Warga","full_name":"Other"}'),
      ('00000000-0000-0000-0000-000000000013','{"nama":" ","full_name":" ","name":"Google Name"}')`);
    assert.equal(await value("select nama from profiles where id='00000000-0000-0000-0000-000000000012'"), 'Email Warga');
    assert.equal(await value("select nama from profiles where id='00000000-0000-0000-0000-000000000013'"), 'Google Name');
  });
  await asUser(admin);
  await ok('phase11 admin changes another role and public role read reflects new value', async () => {
    await db.exec(`update profiles set peran='petugas' where id='${w2}'`);
    assert.equal(await value(`select peran from profiles where id='${w2}'`), 'petugas');
    await db.exec(`update profiles set peran='admin' where id='${w2}'`);
    assert.equal(await value(`select peran from profiles where id='${w2}'`), 'admin');
  });
  await asUser(w);
  await ok('phase11 warga cannot change another user role through direct SQL API role', async () => {
    assert.equal((await db.query(`update profiles set peran='admin' where id='${officer}' returning id`)).rows.length, 0);
    assert.equal(await value(`select peran from profiles where id='${officer}'`), 'petugas');
  });
  await asUser(admin);
  await db.exec(`update reports set status='diverifikasi' where id='${submission}';
    update reports set assigned_to='${officer}' where id='${submission}';`);
  await asUser(officer);
  await db.exec(`update reports set status='diproses' where id='${submission}';
    insert into report_photos(id,report_id,url,tipe) values
      ('90000000-0000-0000-0000-000000000001','${submission}','https://example.supabase.co/after-proof.jpg','sesudah');
    update reports set status='selesai' where id='${submission}';`);
  await asUser(w);
  await ok('phase12 retry after completion returns original report without losing after-proof or adding logs', async () => {
    const before = await value(`select to_jsonb(r) from reports r where id='${submission}'`);
    const result = await value(rpc());
    assert.equal(result.id, submission);
    assert.equal(result.status, 'selesai');
    assert.equal(result.assigned_to, officer);
    assert.deepEqual(await value(`select to_jsonb(r) from reports r where id='${submission}'`), before);
    assert.equal(await value(`select count(*)::int from reports where id='${submission}'`), 1);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${submission}' and tipe='sebelum'`), 3);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${submission}' and tipe='sesudah'`), 1);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${submission}'`), 4);
  });
  await ok('phase12 completed-report retry still rejects incomplete before-photos or changed payload', async () => {
    await denied(rpc(submission, photosFor(submission).slice(0,2)), /berbeda/);
    await denied(rpc(submission, photosFor(submission), 'Changed after completion'), /berbeda/);
    assert.equal(await value(`select count(*)::int from report_photos where report_id='${submission}'`), 4);
    assert.equal(await value(`select count(*)::int from status_logs where report_id='${submission}'`), 4);
  });
  // P2 reporter achievements: fixtures isolated from all preceding phase data.
  const scoreOwner = 'b0000000-0000-0000-0000-000000000001';
  const scoreReport = (n) => `b2000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
  const supporter = (n) => `b1000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
  const getStats = async () => (await db.query('select * from public.reporter_stats()')).rows[0];
  await db.exec('reset role');
  await db.exec(`insert into auth.users values ('${scoreOwner}','{"nama":"Pelapor poin"}')`);
  for (let n = 1; n <= 25; n++) {
    await db.exec(`insert into auth.users values ('${supporter(n)}','{"nama":"Pendukung ${n}"}')`);
  }
  await asUser(scoreOwner);
  await ok('P2 stats begin at zero with no reports and progress to first badge', async () => {
    const stats = await getStats();
    assert.equal(stats.reporter_id, scoreOwner);
    assert.equal(Number(stats.total_points), 0);
    assert.equal(Number(stats.verified_reports), 0);
    assert.deepEqual(stats.earned_badges, []);
    assert.equal(stats.next_badge, 'pelapor_pertama');
    assert.equal(Number(stats.remaining_reports), 1);
  });
  for (let n = 1; n <= 18; n++) {
    await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume)
      values ('${scoreReport(n)}','${scoreOwner}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'plastik','kecil')`);
  }
  await ok('P2 new reports give no verification points; own support gives zero', async () => {
    await db.exec(`insert into report_supports(report_id,user_id) values ('${scoreReport(16)}','${scoreOwner}')`);
    assert.equal(Number((await getStats()).total_points), 0);
  });
  await asUser(supporter(1));
  await db.exec(`insert into report_supports(report_id,user_id) values ('${scoreReport(16)}',auth.uid())`);
  await asUser(scoreOwner);
  await ok('P2 other-user support gives one point on Baru; duplicate support cannot inflate', async () => {
    assert.equal(Number((await getStats()).total_points), 1);
    await db.exec('reset role');
    await denied(`insert into report_supports(report_id,user_id) values ('${scoreReport(16)}','${supporter(1)}')`, /unique constraint/);
  });
  for (let n = 2; n <= 25; n++) {
    await db.exec(`insert into report_supports(report_id,user_id) values ('${scoreReport(16)}','${supporter(n)}')`);
  }
  await asUser(scoreOwner);
  await ok('P2 support points capped at20 per report, excluding own support', async () => {
    assert.equal(Number((await getStats()).total_points), 20);
    assert.equal(await value(`select support_count from reports where id='${scoreReport(16)}'`), 26);
  });
  await asUser(admin);
  await db.exec(`update reports set status='ditolak',alasan_penolakan='Data uji ditolak' where id='${scoreReport(17)}'`);
  await asUser(supporter(1));
  await db.exec(`insert into report_supports(report_id,user_id) values ('${scoreReport(17)}',auth.uid())`);
  await asUser(scoreOwner);
  await ok('P2 rejected reports and their supports never earn points or badges', async () => {
    const stats = await getStats();
    assert.equal(Number(stats.total_points), 20);
    assert.equal(Number(stats.verified_reports), 0);
    assert.deepEqual(stats.earned_badges, []);
  });
  let previous = 0;
  for (const n of [1,4,5,14,15]) {
    await asUser(admin);
    for (let i = previous + 1; i <= n; i++) {
      await db.exec(`update reports set status='diverifikasi' where id='${scoreReport(i)}'`);
    }
    previous = n;
    await asUser(scoreOwner);
    await ok(`P2 badge/progress boundary at ${n} verified reports`, async () => {
      const stats = await getStats();
      assert.equal(Number(stats.total_points), 20 + 10*n);
      assert.equal(Number(stats.verified_reports), n);
      assert.deepEqual(stats.earned_badges, n < 5 ? ['pelapor_pertama'] : n < 15
        ? ['pelapor_pertama','pelapor_aktif'] : ['pelapor_pertama','pelapor_aktif','penjaga_lingkungan']);
      assert.equal(stats.next_badge, n < 5 ? 'pelapor_aktif' : n < 15 ? 'penjaga_lingkungan' : null);
      assert.equal(Number(stats.remaining_reports), n < 5 ? 5-n : n < 15 ? 15-n : 0);
    });
  }
  await asUser(admin);
  await db.exec(`update reports set assigned_to='${officer}' where id='${scoreReport(1)}'`);
  await asUser(officer);
  await db.exec(`update reports set status='diproses' where id='${scoreReport(1)}'`);
  await asUser(scoreOwner);
  await ok('P2 processing retains10 without double awarding verification', async () => {
    assert.equal(Number((await getStats()).total_points), 170);
    assert.equal(Number((await getStats()).verified_reports), 15);
  });
  await asUser(officer);
  await db.exec(`insert into report_photos(report_id,url,tipe) values ('${scoreReport(1)}','https://example.invalid/p2-proof.jpg','sesudah');
    update reports set status='selesai' where id='${scoreReport(1)}'`);
  await asUser(scoreOwner);
  await ok('P2 completion adds exactly5 and repeated reads never award again', async () => {
    const first = await getStats();
    assert.equal(Number(first.total_points), 175);
    assert.equal(Number(first.verified_reports), 15);
    assert.deepEqual(await getStats(), first);
  });
  await asUser(supporter(1));
  await db.exec(`insert into report_supports(report_id,user_id) values ('${scoreReport(18)}',auth.uid());
    delete from report_supports where report_id='${scoreReport(16)}' and user_id=auth.uid()`);
  await asUser(scoreOwner);
  await ok('P2 support cap is per-report; deleting one over cap does not reduce20', async () => {
    assert.equal(Number((await getStats()).total_points), 176);
  });
  await db.exec('reset role');
  for (let n = 2; n <= 6; n++) {
    await db.exec(`delete from report_supports where report_id='${scoreReport(16)}' and user_id='${supporter(n)}'`);
  }
  await asUser(scoreOwner);
  await ok('P2 stats recalculate from live supports when count drops below cap', async () => {
    assert.equal(Number((await getStats()).total_points), 175);
    await db.exec(`delete from report_supports where report_id='${scoreReport(16)}' and user_id=auth.uid()`);
    assert.equal(Number((await getStats()).total_points), 175);
  });
  for (const id of [w2,officer,admin]) {
    await asUser(id);
    await ok(`P2 stats access returns only caller ${id}; no other-user argument`, async () => {
      assert.equal((await getStats()).reporter_id, id);
      assert.equal(Number((await getStats()).verified_reports), Number(await value(`select count(*) from reports where reporter_id=auth.uid() and status in ('diverifikasi','diproses','selesai')`)));
      await denied(`select * from public.reporter_stats('${scoreOwner}'::uuid)`, /does not exist/);
    });
  }
  await db.exec('reset role; set role anon;');
  await ok('P2 anonymous cannot execute stats even with stale UID', () => denied('select * from public.reporter_stats()', /permission denied/));
  await db.exec("reset role; select set_config('request.jwt.claim.sub','',false); set role authenticated;");
  await ok('P2 missing JWT subject returns no row', async () => {
    assert.equal((await db.query('select * from public.reporter_stats()')).rows.length, 0);
  });
  await db.exec('reset role');
  await ok('P2 aggregate is stable invoker; no writable points column added', async () => {
    const fn = (await db.query("select prosecdef,provolatile from pg_proc where oid='public.reporter_stats()'::regprocedure")).rows[0];
    assert.equal(fn.prosecdef, false);
    assert.equal(fn.provolatile, 's');
    assert.equal(await value("select count(*)::int from information_schema.columns where table_schema='public' and column_name in ('points','total_points','poin')"), 0);
  });
  const radiusReport = (n) => `c0000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
  const distances = [999,1001,2999,3001,4999,5001,40,30,49,51];
  await asUser(w);
  for (let n=1;n<=distances.length;n++) {
    await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume)
      values ('${radiusReport(n)}','${w}',extensions.st_project(
        extensions.st_setsrid(extensions.st_makepoint(-70,-20),4326)::extensions.geography,
        ${distances[n-1]},0),'plastik','kecil')`);
  }
  await asUser(admin);
  await db.exec(`update reports set status='diverifikasi' where id='${radiusReport(7)}';
    update reports set assigned_to='${officer}' where id='${radiusReport(7)}';
    update reports set status='ditolak',alasan_penolakan='Radius fixture' where id='${radiusReport(8)}'`);
  await asUser(officer);
  await db.exec(`update reports set status='diproses' where id='${radiusReport(7)}';
    insert into report_photos(report_id,url,tipe) values ('${radiusReport(7)}','https://example.invalid/radius-proof.jpg','sesudah');
    update reports set status='selesai' where id='${radiusReport(7)}'`);
  for (const actor of [w,officer,admin]) {
    await asUser(actor);
    await ok(`radius map includes Selesai but excludes Ditolak for ${actor}`,async()=>{
      for (const [meters,expected] of [[1000,[7,9,10,1]],[3000,[7,9,10,1,2,3]],[5000,[7,9,10,1,2,3,4,5]]]) {
        const rows=(await db.query(`select id,status from public.nearby_reports(-20,-70,${meters},true)`)).rows;
        assert.deepEqual(rows.map(r=>r.id),expected.map(radiusReport));
        assert.ok(rows.every(r=>r.status!=='ditolak'));
      }
    });
  }
  await asUser(w);
  await ok('radius overload leaves original50m duplicate behavior unchanged',async()=>{
    const original=(await db.query('select id,status from public.nearby_reports(-20,-70,50)')).rows;
    const activeOnly=(await db.query('select id,status from public.nearby_reports(-20,-70,50,false)')).rows;
    assert.deepEqual(original,activeOnly);
    assert.deepEqual(original.map(r=>r.id),[radiusReport(9)]);
    const full=(await db.query('select id from public.nearby_reports(-20,-70,50,true)')).rows;
    assert.deepEqual(full.map(r=>r.id),[radiusReport(7),radiusReport(9)]);
  });
  await ok('radius overload rejects invalid coordinates/radius/null mode',async()=>{
    for (const args of ['91,0,1000,true','0,181,1000,true','0,0,0,true',"0,0,'Infinity'::double precision,true",'0,0,1000,null']) {
      await denied(`select * from public.nearby_reports(${args})`,/tidak valid/);
    }
  });
  await db.exec('reset role; set role anon;');
  await ok('anonymous cannot execute radius overload',()=>denied('select * from public.nearby_reports(-20,-70,1000,true)',/permission denied/));
  const liveReport='d0000000-0000-0000-0000-000000000001';
  const liveRejected='d0000000-0000-0000-0000-000000000002';
  await asUser(w);
  let liveRevision=Number(await value('select revision from public.realtime_revision'));
  await ok('Realtime revision has only singleton id and revision; authenticated cannot forge it',async()=>{
    const columns=(await db.query("select column_name from information_schema.columns where table_schema='public' and table_name='realtime_revision' order by ordinal_position")).rows.map(r=>r.column_name);
    assert.deepEqual(columns,['id','revision']);
    assert.equal(await value('select count(*)::int from public.realtime_revision'),1);
    for(const sql of ["insert into public.realtime_revision values(false,999)",
      'update public.realtime_revision set revision=999','delete from public.realtime_revision',
      'select public.bump_realtime_revision()']){
      await denied(sql,/permission denied/);
    }
  });
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume) values
    ('${liveReport}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'plastik','kecil')`);
  await ok('Realtime report insert increments safe revision',async()=>{
    assert.equal(Number(await value('select revision from public.realtime_revision')),++liveRevision);
  });
  await asUser(admin);
  await ok('Realtime status, assignment and unassignment increment revision',async()=>{
    for(const change of ["status='diverifikasi'",`assigned_to='${officer}'`,'assigned_to=null']){
      await db.exec(`update reports set ${change} where id='${liveReport}'`);
      assert.equal(Number(await value('select revision from public.realtime_revision')),++liveRevision);
    }
    await db.exec(`update reports set status=status where id='${liveReport}'`);
    assert.equal(Number(await value('select revision from public.realtime_revision')),liveRevision);
  });
  await asUser(w);
  await ok('Realtime signal ignores support counter-only updates',async()=>{
    await db.exec(`insert into report_supports(report_id,user_id) values ('${liveReport}','${w}')`);
    assert.equal(Number(await value('select revision from public.realtime_revision')),liveRevision);
  });
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume) values
    ('${liveRejected}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,0.92),4326),'plastik','kecil')`);
  liveRevision++;
  await asUser(admin);
  await db.exec(`update reports set status='ditolak',alasan_penolakan='Private rejection' where id='${liveRejected}'`);
  liveRevision++;
  await asUser(supporter(25));
  await ok('Realtime safe signal visible while rejected row/photos/logs remain denied',async()=>{
    assert.equal(Number(await value('select revision from public.realtime_revision')),liveRevision);
    for(const [table,column] of [['reports','id'],['report_photos','report_id'],['status_logs','report_id']]){
      assert.equal(await value(`select count(*)::int from ${table} where ${column}='${liveRejected}'`),0);
    }
  });
  await asUser(w);
  await db.exec(`insert into comments(report_id,user_id,isi) values ('${liveReport}',auth.uid(),'Comment delete signal')`);
  await ok('Realtime comment deletion emits revision without DELETE row payload',async()=>{
    await db.exec(`delete from comments where report_id='${liveReport}' and user_id=auth.uid()`);
    assert.equal(Number(await value('select revision from public.realtime_revision')),++liveRevision);
  });
  await db.exec('reset role; set role anon;');
  await ok('Realtime anonymous cannot read safe revision',()=>denied('select * from public.realtime_revision',/permission denied/));
  await db.exec('reset role');
  await ok('Realtime publication includes all required tables without full replica identity',async()=>{
    const tables=(await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public'")).rows.map(r=>r.tablename);
    for(const table of ['reports','status_logs','comments','realtime_revision']) assert.ok(tables.includes(table));
    const identities=(await db.query("select relreplident from pg_class where oid in ('public.reports'::regclass,'public.comments'::regclass,'public.status_logs'::regclass)")).rows;
    assert.ok(identities.every(r=>r.relreplident==='d'));
  });
  await wilayahAccessChecks(db,ok,{admin,w,officer});
  // Historical regression runs first; scoped rules intentionally replace global admin rights.
  const beforeReports=(await db.query('select id,status,assigned_to,created_at,verified_at,resolved_at,wilayah_id from reports order by id')).rows;
  const beforeAdmin=(await db.query(`select id,peran,wilayah_id from profiles where id='${admin}'`)).rows;
  for (const file of routingFiles) await ok(`migration ${file}`,()=>db.exec(readFileSync(resolve(migrations,file),'utf8')));
  await ok('scoped upgrade preserves existing city admin, reports, status dates and assignments',async()=>{
    assert.deepEqual((await db.query('select id,status,assigned_to,created_at,verified_at,resolved_at,wilayah_id from reports order by id')).rows,beforeReports);
    assert.deepEqual((await db.query(`select id,peran,wilayah_id from profiles where id='${admin}'`)).rows,beforeAdmin);
  });
  const {routingChecks}=await import(pathToFileURL(resolve(migrations,'../tests/routing_checks.mjs')));
  await routingChecks(db,ok,{admin,w,officer});
  for (const file of recapFiles) await ok(`migration ${file}`,()=>db.exec(readFileSync(resolve(migrations,file),'utf8')));
  const {regionRecapChecks}=await import(pathToFileURL(resolve(migrations,'../tests/region_recap_checks.mjs')));
  await regionRecapChecks(db,ok,{admin,w,officer});
  await ok('migration guest mode',()=>db.exec(readFileSync(resolve(migrations,'20261218000000_guest_mode.sql'),'utf8')));
  await db.exec("reset role; select set_config('request.jwt.claim.sub','',false);");
  const guestPhoto = await value("select id from report_photos where report_id='"+report+"' limit 1");
  await db.exec("set role anon");
  await ok('guest public projections redact identities and rejected reports', async () => {
    const map = await value("select guest_map_reports()");
    assert.ok(map.length > 0);
    assert.ok(map.every(row => row.status !== 'ditolak' && !('reporter_id' in row) && !('assigned_to' in row)));
    const detail = await value("select guest_report_detail('"+report+"')");
    assert.ok(detail);
    assert.ok(!('reporter_id' in detail.report));
    assert.ok(detail.logs.every(row => !('diubah_oleh' in row) && !('catatan' in row)));
    assert.ok(detail.photos.every(row => !('url' in row)));
    assert.ok(detail.comments.every(row => !('user_id' in row)));
    assert.equal(await value("select guest_report_detail('"+rejected+"')"), null);
    await denied("select guest_photo_source('"+guestPhoto+"')", /permission denied/);
  });
  await ok('guest statistics expose aggregates only, private tables and admin RPC denied', async () => {
    const recap = await value('select guest_region_recap()');
    assert.ok(recap.total > 0);
    assert.equal(recap.durations.length, 1);
    assert.equal(recap.durations[0].key, 'created_completed');
    assert.equal(recap.durations[0].median_seconds, null);
    assert.equal(recap.forwarded_count, 0);
    assert.equal(recap.waiting_verification_count, 0);
    await denied('select * from reports', /permission denied/);
    await denied('select * from profiles', /permission denied/);
    await denied('select admin_region_recap()', /permission denied/);
    await denied("update reports set status='selesai'", /permission denied/);
    assert.equal(await value("select count(*)::int from storage.objects where bucket_id='report-photos'"), 0);
  });
  await db.exec('reset role');
  await ok('guest photo proxy only resolves existing public report photos', async () => {
    const rejectedPhoto = await value("select id from report_photos where report_id='"+rejected+"' limit 1");
    assert.ok(guestPhoto && rejectedPhoto);
    await db.exec('set role service_role');
    assert.ok(await value("select guest_photo_source('"+guestPhoto+"')"));
    assert.equal(await value("select guest_photo_source('"+rejectedPhoto+"')"), null);
    await db.exec('reset role');
  });
  console.log(`\n${checks} SQL checks passed. pg_net/Vault transport uses fixtures, not live services.`);
} catch (error) {
  console.error(error.message);
  if (error.query) console.error(error.query.slice(0,500));
  process.exitCode = 1;
} finally {
  await db.close();
}

import assert from 'node:assert/strict';
export async function routingChecks(db,ok,{admin,w,officer}) {
 const ids={va:'a0000000-0000-0000-0000-000000000001',vb:'a0000000-0000-0000-0000-000000000002',da:'a0000000-0000-0000-0000-000000000003',ob:'a0000000-0000-0000-0000-000000000004'};
 const reports={a:'b0000000-0000-0000-0000-000000000001',b:'b0000000-0000-0000-0000-000000000002',x:'b0000000-0000-0000-0000-000000000003'};
 const request='f0000000-0000-0000-0000-000000000001';
 const value=async sql=>Object.values((await db.query(sql)).rows[0])[0];
 const as=async id=>db.exec(`reset role;select set_config('request.jwt.claim.sub','${id}',false);set role authenticated;`);
 const root=async()=>db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);`);
 await root();
 const regions=Object.fromEntries((await db.query('select kode_kemendagri,id from wilayah')).rows.map(r=>[r.kode_kemendagri,r.id]));
 const a=regions['21.72.01.1001'],b=regions['21.72.01.1002'],x=regions['21.72.02.1001'],district=regions['21.72.01'],city=regions['21.72'];
 for(const [key,id]of Object.entries(ids))await db.exec(`insert into auth.users values('${id}','{"nama":"Scope ${key}"}')`);
 await db.exec(`update profiles set peran='verifikator',wilayah_id='${a}' where id='${ids.va}';
 update profiles set peran='verifikator',wilayah_id='${b}' where id='${ids.vb}';
 update profiles set peran='admin',wilayah_id='${district}' where id='${ids.da}';
 update profiles set peran='petugas',wilayah_id='${b}' where id='${ids.ob}';
 update profiles set wilayah_id='${city}' where id='${officer}';`);
 for(const [key,id]of Object.entries(reports)) await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
 values('${id}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'plastik','kecil','${{a,b,x}[key]}')`);
 await db.exec(`insert into report_photos(report_id,url,tipe) values('${reports.b}','https://example.test/b.jpg','sebelum');
  insert into comments(report_id,user_id,isi) values('${reports.b}','${w}','Private to verifier B');
  insert into report_supports(report_id,user_id) values('${reports.b}','${w}');`);
 await ok('verifier reads only assigned kelurahan, including reports child tables',async()=>{
  await as(ids.va);
  assert.equal(Number(await value(`select count(*) from reports where id='${reports.a}'`)),1);
  assert.equal(Number(await value(`select count(*) from reports where id='${reports.b}'`)),0);
  for(const table of ['status_logs','report_photos','comments','report_supports','report_routing_logs'])
   assert.equal(Number(await value(`select count(*) from ${table} where report_id='${reports.b}'`)),0);
  await assert.rejects(db.exec(`select review_report('${reports.b}',false,null)`),/luar cakupan/);
  await db.exec(`update reports set status='diverifikasi' where id='${reports.b}'`);
 });
 await ok('forward requires reason and cannot escalate beyond its district',async()=>{
  await as(ids.va);
  await assert.rejects(db.exec(`select route_report('${reports.a}','teruskan',null,'','${request}',0)`),/Alasan wajib/);
  await assert.rejects(db.exec(`select route_report('${reports.a}','teruskan','${city}','Bukan wilayah saya','${request}',0)`),/Tujuan penerusan/);
  await db.exec(`select route_report('${reports.a}','teruskan',null,'Bukan wilayah saya','${request}',0)`);
  // Minimal retry is allowed, but never returns the report after permission loss.
  await db.exec(`select route_report('${reports.a}','teruskan',null,'Bukan wilayah saya','${request}',0)`);
  assert.equal(Number(await value(`select count(*) from reports where id='${reports.a}'`)),0);
  assert.equal(Number(await value(`select count(*) from report_routing_logs where report_id='${reports.a}'`)),0);
  await root();
  assert.equal(await value(`select wilayah_id from reports where id='${reports.a}'`),district);
  assert.equal(await value(`select status from reports where id='${reports.a}'`),'baru');
  assert.equal(Number(await value(`select count(*) from report_routing_logs where report_id='${reports.a}'`)),1);
  assert.equal(Number(await value(`select count(*) from status_logs where report_id='${reports.a}'`)),1);
 });
 await ok('district admin may move within district, not another district or back to forwarding kelurahan',async()=>{
  await as(ids.da);
  await assert.rejects(db.exec(`select route_report('${reports.a}','pindah','${x}','Koreksi','f0000000-0000-0000-0000-000000000002',1)`),/luar cakupan/);
  await assert.rejects(db.exec(`select route_report('${reports.a}','pindah','${a}','Koreksi','f0000000-0000-0000-0000-000000000002',1)`),/pernah meneruskan/);
  await db.exec(`select route_report('${reports.a}','pindah','${b}','Koreksi kelurahan','f0000000-0000-0000-0000-000000000002',1)`);
  assert.equal(await value(`select wilayah_id from reports where id='${reports.a}'`),b);
  assert.equal(await value(`select status from reports where id='${reports.a}'`),'baru');
  await assert.rejects(db.exec(`select review_report('${reports.x}',false,null)`),/luar cakupan/);
 });
 await ok('verification/rejection remain governed by status transition trigger',async()=>{
  await as(ids.vb);
  await db.exec(`select review_report('${reports.a}',false,null)`);
  await root();assert.equal(await value(`select status from reports where id='${reports.a}'`),'diverifikasi');
  await as(ids.vb);
  await db.exec(`update reports set status='selesai' where id='${reports.a}'`);
  assert.equal(await value(`select status from reports where id='${reports.a}'`),'diverifikasi');
  await as(admin);
  await assert.rejects(db.exec(`update reports set status='selesai' where id='${reports.a}'`),/Perubahan status/);
  await as(ids.vb);
  await assert.rejects(db.exec(`select review_report('${reports.b}',true,'')`),/Alasan penolakan/);
  await db.exec(`select review_report('${reports.b}',true,'Tidak sesuai')`);
  assert.equal(Number(await value(`select count(*) from reports where id='${reports.b}'`)),0);
  await as(w);assert.equal(await value(`select alasan_penolakan from reports where id='${reports.b}'`),'Tidak sesuai');
 });
 await root();
 await ok('management cannot elevate scope, reassign itself, or skip expected profile checks',async()=>{
  await as(ids.da);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.da}','admin','${city}','admin','${district}')`),/sendiri/);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.va}','verifikator','${x}','verifikator','${a}')`),/luar kewenangan/);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.va}','verifikator','${district}','verifikator','${a}')`),/Level cakupan/);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.va}','warga','${a}','warga','${a}')`),/sudah berubah/);
  await assert.rejects(db.exec(`update profiles set peran='admin' where id='${ids.va}'`),/permission denied/);
  const outsider=(await db.query(`select * from scoped_users() where wilayah_id='${x}'`)).rows;
  assert.equal(outsider.length,0);
  await as(w);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.va}','admin','${city}','verifikator','${a}')`),/Akses pengelolaan/);
 });
 await ok('management updates role and scope atomically and protects active assignments',async()=>{
  await root();
  const id='a0000000-0000-0000-0000-000000000005';
  await db.exec(`insert into auth.users values('${id}','{"nama":"Managed"}')`);
  await as(admin);
  const result=await value(`select manage_scoped_user('${id}','verifikator','${b}','warga',null)`);
  assert.equal(result.peran,'verifikator');assert.equal(result.wilayah_id,b);assert.equal('fcm_token' in result,false);
  await as(ids.da);
  await db.exec(`update reports set assigned_to='${ids.ob}' where id='${reports.a}'`);
  await assert.rejects(db.exec(`select manage_scoped_user('${ids.ob}','petugas','${a}','petugas','${b}')`),/tugas aktif/);
 });
 await ok('officer assignment/task list/status/proof are scoped while city admin remains usable',async()=>{
  await as(admin);
  const candidates=(await db.query(`select * from eligible_officers('${reports.a}')`)).rows;
  assert.ok(candidates.some(p=>p.id===ids.ob));
  await as(ids.ob);
  assert.equal(Number(await value(`select count(*) from my_scoped_tasks() where id='${reports.a}'`)),1);
  await db.exec(`update reports set status='diproses' where id='${reports.a}'`);
  await root();
  // Simulate administrator SQL correcting a previously misconfigured assignment.
  await db.exec(`update profiles set wilayah_id='${a}' where id='${ids.ob}'`);
  await as(ids.ob);
  assert.equal(Number(await value(`select count(*) from my_scoped_tasks() where id='${reports.a}'`)),0);
  await assert.rejects(db.exec(`insert into report_photos(report_id,url,tipe) values('${reports.a}','https://example.test/proof.jpg','sesudah')`),/row-level security/);
  await db.exec(`update reports set status='selesai' where id='${reports.a}'`);
  await root();assert.equal(await value(`select status from reports where id='${reports.a}'`),'diproses');
 });
 await ok('new report routes only to kelurahan verifiers; tokenless verifiers do not trigger fallback',async()=>{
  await root();
  const id='b0000000-0000-0000-0000-000000000004';
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
   values('${id}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'plastik','kecil','${a}')`);
  const recipients=(await db.query(`select * from report_push_recipients('${id}',false)`)).rows;
  assert.deepEqual(recipients.map(p=>p.id),[ids.va]);assert.equal(recipients[0].fcm_token,null);
  await as(w);await assert.rejects(db.exec(`select * from report_push_recipients('${id}',false)`),/permission denied/);
 });
 await ok('missing verifier falls back only to matching district admin, not city/other district',async()=>{
  await root();
  const id='b0000000-0000-0000-0000-000000000005';
  const c=regions['21.72.01.1003'];
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
   values('${id}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'plastik','kecil','${c}')`);
  assert.deepEqual((await db.query(`select * from report_push_recipients('${id}',false)`)).rows.map(p=>p.id),[ids.da]);
  assert.equal((await db.query(`select * from report_push_recipients('${reports.x}',false)`)).rows.length,0);
 });
 await ok('district admin can verify a forwarded report; city admin assigns and officer completes with proof',async()=>{
  await root();const id='b0000000-0000-0000-0000-000000000006';
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
   values('${id}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'organik','kecil','${a}')`);
  await as(ids.va);await db.exec(`select route_report('${id}','teruskan',null,'Periksa kecamatan',gen_random_uuid(),0)`);
  await as(ids.da);await db.exec(`select review_report('${id}',false,null)`);
  assert.equal(await value(`select wilayah_id from reports where id='${id}'`),district);
  await as(admin);await db.exec(`update reports set assigned_to='${officer}' where id='${id}'`);
  await as(officer);await db.exec(`update reports set status='diproses' where id='${id}'`);
  await assert.rejects(db.exec(`update reports set status='selesai' where id='${id}'`),/foto bukti/);
  await db.exec(`insert into report_photos(report_id,url,tipe) values('${id}','https://example.test/after.jpg','sesudah');
    update reports set status='selesai' where id='${id}'`);
  await as(w);assert.equal(await value(`select status from reports where id='${id}'`),'selesai');
  assert.deepEqual((await db.query(`select status from status_logs where report_id='${id}' order by
   array_position(array['baru','diverifikasi','diproses','selesai'],status::text)`)).rows.map(r=>r.status),['baru','diverifikasi','diproses','selesai']);
 });
 await ok('original submission retries stay idempotent after forwarding and admin relocation',async()=>{
  const id='b0000000-0000-0000-0000-000000000007',photo='c1000000-0000-0000-0000-000000000007';
  const path=`${w}/${id}/${photo}.jpg`;
  await as(w);await db.exec(`insert into storage.objects(bucket_id,name) values('report-photos','${path}')`);
  const payload=JSON.stringify([{id:photo,path,url:`https://demo.supabase.co/storage/v1/object/public/report-photos/${path}`}]);
  const command=`select create_report_with_photos('${id}',.92,104.45,'plastik','kecil','Retry','${payload}'::jsonb,'${a}')`;
  await db.exec(command);
  await as(ids.va);await db.exec(`select route_report('${id}','teruskan',null,'Salah kelurahan',gen_random_uuid(),0)`);
  await as(ids.da);await db.exec(`select route_report('${id}','pindah','${b}','Pemeriksaan admin',gen_random_uuid(),1)`);
  await as(w);await db.exec(command);
  assert.equal(await value(`select wilayah_id from reports where id='${id}'`),b);
  assert.equal(Number(await value(`select count(*) from report_photos where report_id='${id}'`)),1);
  assert.equal(Number(await value(`select routing_version from reports where id='${id}'`)),2);
 });
 await ok('routing cannot loop indefinitely: three forwards, three moves and no return to previous kelurahan',async()=>{
  await root();const id='b0000000-0000-0000-0000-000000000008';
  const c=regions['21.72.01.1003'],d=regions['21.72.01.1004'];
  const vc='a0000000-0000-0000-0000-000000000006',vd='a0000000-0000-0000-0000-000000000007';
  await db.exec(`insert into auth.users values('${vc}','{"nama":"Verifier C"}'),('${vd}','{"nama":"Verifier D"}');
   update profiles set peran='verifikator',wilayah_id='${c}' where id='${vc}';
   update profiles set peran='verifikator',wilayah_id='${d}' where id='${vd}';
   insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
   values('${id}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'plastik','kecil','${a}')`);
  const actors=[ids.va,ids.vb,vc],next=[b,c,d];
  for(let i=0;i<3;i++){
   await as(actors[i]);await db.exec(`select route_report('${id}','teruskan',null,'Tidak sesuai',gen_random_uuid(),${i*2})`);
   await as(ids.da);await db.exec(`select route_report('${id}','pindah','${next[i]}','Pemeriksaan lanjutan',gen_random_uuid(),${i*2+1})`);
  }
  await as(vd);await assert.rejects(db.exec(`select route_report('${id}','teruskan',null,'Lagi',gen_random_uuid(),6)`),/Batas penerusan/);
  await as(ids.da);await db.exec(`select review_report('${id}',false,null)`);
  assert.equal(await value(`select status from reports where id='${id}'`),'diverifikasi');
 });
 await root();
}

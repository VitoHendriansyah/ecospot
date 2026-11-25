import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

export async function wilayahChecks(db,ok,generateSql,rows) {
  const scalar=async sql=>Object.values((await db.query(sql)).rows[0])[0];
  await ok('wilayah import twice retains exactly 23 IDs and 63 closure pairs',async()=>{
    const before=(await db.query('select id,kode_kemendagri from wilayah order by kode_kemendagri')).rows;
    await db.exec(generateSql(rows));
    assert.deepEqual((await db.query('select id,kode_kemendagri from wilayah order by kode_kemendagri')).rows,before);
    assert.equal(Number(await scalar('select count(*) from wilayah')),23);
    assert.equal(Number(await scalar('select count(*) from wilayah_closure')),63);
  });
  await ok('wilayah ST_Covers finds an interior point for each imported test polygon',async()=>{
    const result=(await db.query(`select w.kode_kemendagri,
      exists(select 1 from find_wilayah(extensions.st_y(p),extensions.st_x(p)) f where f.id=w.id) covered
      from wilayah w cross join lateral (select extensions.st_pointonsurface(w.geometri) p) q
      where w.level='kelurahan'`)).rows;
    assert.equal(result.length,18);assert.ok(result.every(r=>r.covered));
  });
  await ok('wilayah outside all polygons returns empty and invalid coordinates fail',async()=>{
    assert.equal(Number(await scalar('select count(*) from find_wilayah(0,0)')),0);
    await assert.rejects(db.exec('select * from find_wilayah(91,104)'),/Koordinat/);
  });
  await ok('wilayah ST_Covers includes an exact exterior boundary vertex of all 18 source polygons',async()=>{
    const result=(await db.query(`select w.id,
      exists(select 1 from find_wilayah(extensions.st_y(p),extensions.st_x(p)) f where f.id=w.id) covered
      from wilayah w cross join lateral (select extensions.st_pointn(
        extensions.st_exteriorring(extensions.st_geometryn(w.geometri,1)),1) p) q
      where w.level='kelurahan'`)).rows;
    assert.equal(result.length,18);assert.ok(result.every(r=>r.covered));
  });
  await ok('wilayah boundary returns both candidates; no arbitrary winner',async()=>{
    await db.exec('begin');
    try {
      await db.exec(`insert into wilayah(nama,level,parent_id,kode_kemendagri,geometri)
        select 'Fixture A','kelurahan',id,'test.a',extensions.st_multi(extensions.st_geomfromtext('POLYGON((119 5,120 5,120 6,119 6,119 5))',4326)) from wilayah where kode_kemendagri='21.72.04';
        insert into wilayah(nama,level,parent_id,kode_kemendagri,geometri)
        select 'Fixture B','kelurahan',id,'test.b',extensions.st_multi(extensions.st_geomfromtext('POLYGON((120 5,121 5,121 6,120 6,120 5))',4326)) from wilayah where kode_kemendagri='21.72.04';`);
      assert.equal(Number(await scalar('select count(*) from find_wilayah(5.5,120)')),2);
      assert.equal(await scalar(`select is_within_scope((select id from wilayah where kode_kemendagri='test.a'),(select id from wilayah where kode_kemendagri='21.72'))`),true);
      assert.equal(await scalar('select is_within_scope(null,null)'),false);
      await assert.rejects(db.exec(`update wilayah set parent_id=id where kode_kemendagri='test.a'`),/bersiklus|Level induk/);
    } finally {await db.exec('rollback');}
  });
  await ok('wilayah mismatched import aborts without changing stored names/polygons',async()=>{
    const bad=structuredClone(rows);bad[0].kelurahan_baku='Not source';
    await assert.rejects(db.exec(generateSql(bad)),/berbeda dari sumber/);
    await db.exec('rollback');
    assert.notEqual(await scalar(`select nama from wilayah where kode_kemendagri='${bad[0].kode_kemendagri}'`),'Not source');
  });
}

export async function wilayahAccessChecks(db,ok,{admin,w,officer}) {
  const legacy='91000000-0000-0000-0000-000000000001';
  const actor=async id=>db.exec(`reset role;select set_config('request.jwt.claim.sub','${id}',false);set role authenticated;`);
  await db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);`);
  const target=(await db.query("select id from wilayah where kode_kemendagri='21.72.04.1001'")).rows[0].id;
  await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id) values
    ('${legacy}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),'plastik','kecil','${target}');
    -- Simulate a row created before the wilayah migration, in this isolated fixture only.
    alter table reports disable trigger protect_report_wilayah;
    alter table reports disable trigger log_report_wilayah;
    update reports set wilayah_id=null where id='${legacy}';
    alter table reports enable trigger log_report_wilayah;
    alter table reports enable trigger protect_report_wilayah;`);
  await ok('wilayah new report cannot omit region at ambiguous/outside point',async()=>{
    await actor(w);
    await assert.rejects(db.exec(`insert into reports(reporter_id,lokasi,jenis_sampah,volume,wilayah_id) values
      ('${w}',extensions.st_setsrid(extensions.st_makepoint(0,0),4326),'plastik','kecil',null)`),/Pilih kelurahan/);
  });
  await ok('wilayah scope cannot be self-promoted; citizens/officers cannot fill legacy report',async()=>{
    for(const id of [w,officer]){
      await actor(id);
      await assert.rejects(db.exec(`update profiles set wilayah_id='${target}' where id=auth.uid()`),/permission denied/);
      await assert.rejects(db.exec(`select set_report_wilayah('${legacy}','${target}')`),/Akses wilayah/);
    }
  });
  await ok('wilayah admin without scope or with district scope cannot fill legacy region',async()=>{
    await actor(admin);
    await assert.rejects(db.exec(`select set_report_wilayah('${legacy}','${target}')`),/Hanya admin tingkat kota/);
    await db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);
      update profiles set wilayah_id=(select id from wilayah where kode_kemendagri='21.72.04') where id='${admin}';`);
    await actor(admin);
    await assert.rejects(db.exec(`select set_report_wilayah('${legacy}','${target}')`),/Hanya admin tingkat kota/);
  });
  await ok('wilayah city admin fills NULL exactly once, without status change; append-only audit',async()=>{
    await db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);
      update profiles set wilayah_id=(select id from wilayah where kode_kemendagri='21.72') where id='${admin}';`);
    await actor(admin);
    const before=(await db.query(`select status,created_at,verified_at,resolved_at from reports where id='${legacy}'`)).rows[0];
    await db.exec(`select set_report_wilayah('${legacy}','${target}')`);
    assert.deepEqual((await db.query(`select status,created_at,verified_at,resolved_at from reports where id='${legacy}'`)).rows[0],before);
    assert.equal(Number((await db.query(`select count(*) n from report_wilayah_logs where report_id='${legacy}'`)).rows[0].n),1);
    await assert.rejects(db.exec(`select set_report_wilayah('${legacy}','${target}')`),/sudah diisi/);
    await assert.rejects(db.exec(`delete from report_wilayah_logs`),/permission denied/);
    await assert.rejects(db.exec(`update wilayah set nama='forged'`),/permission denied/);
    await assert.rejects(db.exec(`delete from wilayah_closure`),/permission denied/);
    await db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);`);
  });
  await ok('wilayah explicit transaction preserves manual outside choice and idempotency',async()=>{
    await actor(w);
    const id='92000000-0000-0000-0000-000000000001';
    const photo='92000000-0000-0000-0000-000000000002';
    const path=`${w}/${id}/${photo}.jpg`;
    await db.exec(`insert into storage.objects(bucket_id,name) values('report-photos','${path}')`);
    const payload=JSON.stringify([{id:photo,path,url:`https://demo.supabase.co/storage/v1/object/public/report-photos/${path}`}]);
    const command=`select create_report_with_photos('${id}',0,0,'plastik','kecil','manual','${payload}'::jsonb,'${target}') result`;
    const first=(await db.query(command)).rows[0].result;
    assert.equal(first.wilayah_id,target);
    const second=(await db.query(command)).rows[0].result;
    assert.equal(second.id,first.id);
    assert.equal(Number((await db.query(`select count(*) n from report_photos where report_id='${id}'`)).rows[0].n),1);
    const other=(await db.query(`select id from wilayah where id<>'${target}' and level='kelurahan' limit 1`)).rows[0].id;
    await assert.rejects(db.exec(command.replace(`'${target}')`,`'${other}')`)),/laporan berbeda/);
    await db.exec(`reset role;select set_config('request.jwt.claim.sub','',false);`);
  });
  await ok('wilayah optional backfill fills only one candidate and preserves outside NULL',async()=>{
    const ids=['93000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000002'];
    for(let i=0;i<2;i++) await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id)
      values('${ids[i]}','${w}',extensions.st_setsrid(extensions.st_makepoint(${i===0?'104.45,.92':'0,0'}),4326),'plastik','kecil','${target}')`);
    await db.exec(`alter table reports disable trigger protect_report_wilayah;
      alter table reports disable trigger log_report_wilayah;
      update reports set wilayah_id=null where id in('${ids.join("','")}');
      alter table reports enable trigger log_report_wilayah;
      alter table reports enable trigger protect_report_wilayah;`);
    await db.exec(readFileSync(new URL('../optional/backfill_report_wilayah.sql',import.meta.url),'utf8'));
    const result=(await db.query(`select id,wilayah_id,status from reports where id in('${ids.join("','")}') order by id`)).rows;
    assert.ok(result[0].wilayah_id);assert.equal(result[1].wilayah_id,null);
    assert.ok(result.every(r=>r.status==='baru'));
  });
}

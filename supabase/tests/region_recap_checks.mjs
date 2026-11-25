import assert from 'node:assert/strict';

// Historical timestamps are fixture data in a disposable local PostgreSQL DB.
// Only fixture seeding bypasses business triggers. Restore origin BEFORE every
// authenticated RPC/RLS assertion, and roll back the whole fixture transaction.
export async function regionRecapChecks(db, ok, { admin, w, officer }) {
  const value = async sql => Object.values((await db.query(sql)).rows[0])[0];
  const root = async () => db.exec("reset role;select set_config('request.jwt.claim.sub','',false);");
  const as = async id => db.exec(`reset role;select set_config('request.jwt.claim.sub','${id}',false);set role authenticated;`);
  const denied = async (action, pattern) => {
    await db.exec('savepoint recap_denied');
    try { await assert.rejects(action, pattern); }
    finally { await db.exec('rollback to savepoint recap_denied;release savepoint recap_denied'); }
  };
  const literal = value => value == null ? 'null' : `'${String(value).replaceAll("'", "''")}'`;
  const timestamp = value => `${literal(value)}::timestamptz`;
  const uid = n => `d5000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
  const adminA = 'd4000000-0000-0000-0000-000000000001';
  const adminB = 'd4000000-0000-0000-0000-000000000002';
  const noScope = 'd4000000-0000-0000-0000-000000000003';
  const verifier = 'd4000000-0000-0000-0000-000000000004';
  const near = (actual, expected) => assert.ok(Math.abs(actual - expected) < 1e-6, `${actual} != ${expected}`);
  const metric = (data, key) => data.durations.find(row => row.key === key);
  const recap = (area = null, level = null, period = 'all', year = null) => value(
    `select public.admin_region_recap(${literal(area)},${literal(level)},${literal(period)},${year ?? 'null'})`);

  await root();
  await db.exec('begin');
  try {
    const regions = Object.fromEntries((await db.query('select kode_kemendagri,id from wilayah')).rows.map(row => [row.kode_kemendagri, row.id]));
    const city = regions['21.72'], districtA = regions['21.72.04'], districtB = regions['21.72.03'];
    const kelA = regions['21.72.04.1002'], kelA2 = regions['21.72.04.1003'];
    const kelB = regions['21.72.03.1003'], emptyKel = regions['21.72.04.1005'];
    assert.ok(city && districtA && districtB && kelA && kelA2 && kelB && emptyKel);
    await db.exec(`insert into auth.users values
      ('${adminA}','{"nama":"Recap A"}'),('${adminB}','{"nama":"Recap B"}'),
      ('${noScope}','{"nama":"Recap no scope"}'),('${verifier}','{"nama":"Recap verifier"}');
      update profiles set peran='admin',wilayah_id='${districtA}' where id='${adminA}';
      update profiles set peran='admin',wilayah_id='${districtB}' where id='${adminB}';
      update profiles set peran='admin',wilayah_id=null where id='${noScope}';
      update profiles set peran='verifikator',wilayah_id='${kelA}' where id='${verifier}';
      set local session_replication_role='replica';`);
    const add = async (number, area, status, created, events = [['baru', created]]) => {
      await db.exec(`insert into reports(id,reporter_id,lokasi,jenis_sampah,volume,wilayah_id,status,created_at,updated_at)
        values('${uid(number)}','${w}',extensions.st_setsrid(extensions.st_makepoint(104.45,.92),4326),
          'plastik','kecil',${literal(area)},'${status}',${created},${created});`);
      for (const [event, time] of events) await db.exec(`insert into status_logs(report_id,status,created_at,diubah_oleh)
        values('${uid(number)}','${event}',${time},'${adminA}')`);
    };
    const late2024 = timestamp('2024-12-31T16:30:00Z'); // 31 Dec 23:30 WIB.
    const early2025 = timestamp('2024-12-31T17:30:00Z'); // 1 Jan 00:30 WIB.
    const jan2024 = timestamp('2024-01-10T00:00:00Z');
    await add(1, kelA, 'selesai', late2024, [
      ['baru', late2024], ['diverifikasi', `${late2024}+interval '3600 seconds'`],
      ['diproses', `${late2024}+interval '10800 seconds'`], ['selesai', `${late2024}+interval '21600 seconds'`],
    ]);
    await add(2, kelA, 'diverifikasi', early2025, [['baru', early2025], ['diverifikasi', `${early2025}+interval '1 hour'`]]);
    await add(3, kelA, 'selesai', jan2024, [
      ['baru', jan2024], ['diverifikasi', `${jan2024}+interval '3601 seconds'`],
      ['diproses', `${jan2024}+interval '10802 seconds'`], ['selesai', `${jan2024}+interval '21603 seconds'`],
    ]);
    const gap = timestamp('2024-06-15T12:00:00Z');
    await add(4, kelA, 'diproses', gap, [['baru', gap], ['diverifikasi', `${gap}-interval '1 hour'`], ['diproses', `${gap}+interval '1 hour'`]]);
    const missing = timestamp('2024-07-01T00:00:00Z');
    await add(5, kelA, 'selesai', missing, [['baru', missing], ['selesai', `${missing}+interval '10 seconds'`]]);
    await add(6, kelA, 'baru', timestamp('2023-03-01T00:00:00Z'));
    await add(7, kelA2, 'baru', timestamp('2024-03-01T00:00:00Z'));
    await add(8, districtA, 'baru', timestamp('2024-04-01T00:00:00Z'));
    await add(9, kelB, 'selesai', timestamp('2022-01-01T00:00:00Z'));
    await add(10, kelB, 'ditolak', timestamp('2024-05-01T00:00:00Z'));
    await add(11, kelA2, 'baru', "now()-interval '48 hours 1 second'");
    await add(12, kelA2, 'baru', "now()-interval '48 hours'");
    await add(13, kelA2, 'baru', "now()-interval '47 hours 59 minutes'");
    const zero = timestamp('2021-01-01T00:00:00Z');
    await add(14, kelA, 'selesai', zero, [['baru', zero], ['diverifikasi', zero], ['diproses', zero], ['selesai', zero]]);
    await add(15, null, 'baru', timestamp('2019-01-01T00:00:00Z'));
    await add(16, null, 'baru', timestamp('2018-01-01T00:00:00Z'));
    await db.exec(`update reports set lokasi=(select extensions.st_pointonsurface(geometri)::extensions.geography from wilayah where id='${city}') where id='${uid(15)}';
      update reports set lokasi=extensions.st_setsrid(extensions.st_makepoint(160,20),4326) where id='${uid(16)}';`);
    // Duplicate first-event rows must not inflate n or change the earliest event.
    await db.exec(`insert into status_logs(report_id,status,created_at) values
      ('${uid(3)}','diverifikasi',${jan2024}+interval '2 hours');`);
    const route = async (number, version, action, from, to, verifierScope) => db.exec(`insert into report_routing_logs(
      report_id,aksi,from_wilayah_id,to_wilayah_id,verifier_wilayah_id,actor_id,alasan,request_id,routing_version,from_nama,to_nama,created_at)
      values('${uid(number)}','${action}','${from}','${to}',${literal(verifierScope)},'${adminA}','Fixture routing',
        '${uid(100 + number * 10 + version)}',${version},'Asal uji','Tujuan uji',${number === 3 ? jan2024 : timestamp('2024-04-01T00:00:00Z')}+interval '${version} minute')`);
    await route(8, 1, 'teruskan', kelA2, districtA, kelA2);
    await route(8, 2, 'pindah', districtA, kelA, null);
    await route(8, 3, 'teruskan', kelA, districtA, kelA);
    await route(3, 1, 'teruskan', kelA, districtA, kelA);
    await route(3, 2, 'pindah', districtA, kelA, null);
    await db.exec("set local session_replication_role='origin'");
    const pushBefore = await value('select count(*)::int from net.requests');
    const publicationBefore = (await db.query("select schemaname,tablename from pg_publication_tables where pubname='supabase_realtime' order by 1,2")).rows;

    await ok('recap period helper uses half-open WIB days, rolling calendar days and calendar years', async () => {
      await as(adminA);
      const bounds = async (period, year, clock) => (await db.query(`select * from report_period_bounds('${period}',${year ?? 'null'},${timestamp(clock)})`)).rows[0];
      const utc = value => new Date(value).toISOString();
      const today = await bounds('today', null, '2024-12-31T16:30:00Z');
      assert.equal(utc(today.start_at), '2024-12-30T17:00:00.000Z');
      assert.equal(utc(today.end_at), '2024-12-31T17:00:00.000Z');
      assert.equal(utc((await bounds('7d', null, '2024-12-31T16:30:00Z')).start_at), '2024-12-24T17:00:00.000Z');
      assert.equal(utc((await bounds('30d', null, '2024-12-31T16:30:00Z')).start_at), '2024-12-01T17:00:00.000Z');
      const year = await bounds('year', 2024, '2026-11-25T00:00:00Z');
      assert.equal(utc(year.start_at), '2023-12-31T17:00:00.000Z');
      assert.equal(utc(year.end_at), '2024-12-31T17:00:00.000Z');
      const next = await bounds('today', null, '2024-12-31T17:30:00Z');
      assert.equal(utc(next.start_at), '2024-12-31T17:00:00.000Z');
      await db.exec("set local timezone='America/New_York'");
      const foreignTimezone = await bounds('year', 2024, '2024-12-31T16:30:00Z');
      assert.equal(utc(foreignTimezone.start_at), '2023-12-31T17:00:00.000Z');
      assert.equal(utc(foreignTimezone.end_at), '2024-12-31T17:00:00.000Z');
      await db.exec("set local timezone='UTC'");
      const all = await bounds('all', null, '2024-12-31T16:30:00Z');
      assert.equal(all.start_at, null); assert.equal(all.end_at, null);
      await denied(() => db.exec("select * from report_period_bounds('week',null,now())"), /Periode rekap tidak valid/);
      await denied(() => db.exec("select * from report_period_bounds('year',null,now())"), /Tahun rekap tidak valid/);
    });

    await ok('recap year options and month bins distinguish 31 December 23:30 WIB from 1 January 00:30 WIB', async () => {
      await as(adminA);
      const data = await recap(kelA, 'kelurahan', 'year', 2024);
      assert.equal(data.total, 4);
      assert.deepEqual(data.years, [2025, 2024, 2023, 2021]);
      assert.equal(data.counts.selesai, 3); assert.equal(data.counts.diproses, 1);
      assert.equal(data.monthly.length, 12);
      assert.equal(data.monthly.find(row => row.month === 12).total, 1);
      assert.equal(data.monthly.find(row => row.month === 1).total, 1);
      assert.equal(data.monthly.reduce((sum, row) => sum + row.total, 0), 4);
      assert.equal(data.annual.find(row => row.year === 2024).total, 4);
      assert.equal(data.annual.find(row => row.year === 2025).total, 1);
      const next = await recap(kelA, 'kelurahan', 'year');
      assert.equal(next.selected_year, 2025); assert.equal(next.total, 1);
      assert.equal(next.monthly[0].total, 1);
      const stale = await recap(kelA, 'kelurahan', 'year', 2020);
      assert.equal(stale.selected_year, 2025); assert.equal(stale.total, 1);
      await denied(() => recap(kelA, 'kelurahan', 'year', 0), /Tahun rekap tidak valid/);
    });

    await ok('recap response metrics use first log pairs, independent n and fractional mean/median', async () => {
      await as(adminA);
      const data = await recap(kelA, 'kelurahan', 'year', 2024);
      const a = metric(data, 'created_verified'), b = metric(data, 'verified_processing');
      const c = metric(data, 'processing_completed'), d = metric(data, 'created_completed');
      assert.equal(a.n, 2); near(a.mean_seconds, 3600.5); near(a.median_seconds, 3600.5);
      assert.equal(b.n, 3); near(b.mean_seconds, 21601 / 3); near(b.median_seconds, 7200);
      assert.equal(c.n, 2); near(c.mean_seconds, 10800.5); near(c.median_seconds, 10800.5);
      assert.equal(d.n, 3); near(d.mean_seconds, 43213 / 3); near(d.median_seconds, 21600);
      // Report #1 finishes in January 2025, but its complete duration is in the 2024-created cohort.
      assert.equal(data.counts.selesai, 3);
      const zero = await recap(kelA, 'kelurahan', 'year', 2021);
      for (const metric of zero.durations) {
        assert.equal(metric.n, 1); assert.equal(metric.mean_seconds, 0); assert.equal(metric.median_seconds, 0);
      }
    });

    await ok('recap empty periods and empty territories have no fabricated sample or average', async () => {
      await as(adminA);
      for (const data of [await recap(kelA, 'kelurahan', 'today'), await recap(emptyKel, 'kelurahan', 'year')]) {
        assert.equal(data.total, 0);
        for (const metric of data.durations) {
          assert.equal(metric.n, 0); assert.equal(metric.mean_seconds, null); assert.equal(metric.median_seconds, null);
        }
      }
      const empty = await recap(emptyKel, 'kelurahan', 'year');
      assert.deepEqual(empty.years, []); assert.equal(empty.selected_year, null); assert.deepEqual(empty.monthly, []);
      const staleEmpty = await recap(emptyKel, 'kelurahan', 'year', 2024);
      assert.equal(staleEmpty.selected_year, null); assert.equal(staleEmpty.total, 0);
      const period = await recap(kelA, 'kelurahan', 'today');
      assert.equal(period.waiting_verification_count, 1);
      assert.equal(period.annual.length, 4); // comparison remains all-year for the selected territory.
    });

    await ok('recap territory totals include unresolved district reports once and group only to valid levels', async () => {
      await as(adminA);
      const data = await recap(districtA, 'kelurahan', 'year', 2024);
      assert.equal(data.total, 6);
      assert.equal(data.rows.reduce((sum, row) => sum + row.total, 0), data.total);
      const unresolved = data.rows.find(row => row.id === null);
      assert.equal(unresolved.total, 1); assert.equal(unresolved.counts.baru, 1);
      assert.equal(data.rows.find(row => row.id === kelA).total, 4);
      assert.equal(data.rows.find(row => row.id === kelA2).total, 1);
      assert.equal((await recap(districtA, 'kecamatan', 'year', 2024)).rows.find(row => row.id === districtA).total, 6);
      await denied(() => recap(districtA, 'kota'), /Tingkat rekap/);
      await denied(() => recap(districtA, 'rw'), /Tingkat rekap/);
      await as(admin);
      const cityData = await recap(city, 'kecamatan', 'year', 2024);
      assert.equal(cityData.total, 7);
      assert.equal(cityData.rows.reduce((sum, row) => sum + row.total, 0), 7);
    });

    await ok('recap forwarded count is distinct and cohort-based; waiting greater than 48 hours ignores period', async () => {
      await as(adminA);
      const old = await recap(districtA, 'kecamatan', 'year', 2024);
      const next = await recap(districtA, 'kecamatan', 'year', 2025);
      assert.equal(old.forwarded_count, 2); assert.equal(next.forwarded_count, 0);
      assert.equal(old.waiting_verification_count, 4); assert.equal(next.waiting_verification_count, 4);
      const recent = await recap(kelA2, 'kelurahan', '7d');
      assert.equal(recent.total, 3);
      assert.equal(recent.waiting_verification_count, 2); // historical #7 + older-than-48h #11; exact48h #12 excluded.
      assert.equal(recent.forwarded_count, 0);
    });

    await ok('district admin A cannot read numbers, available years, options or selected territory of district B', async () => {
      await as(adminA);
      const data = await recap(districtA, 'kelurahan', 'year', 2024);
      assert.equal(data.scope.id, districtA); assert.equal(data.selected.id, districtA);
      assert.equal(data.years.includes(2022), false);
      assert.ok(!data.regions.some(region => region.id === districtB || region.id === kelB || region.id === city));
      assert.ok(!data.rows.some(row => row.id === kelB));
      await denied(() => recap(districtB, 'kecamatan', 'year', 2024), /luar cakupan/);
      await denied(() => recap(kelB, 'kelurahan'), /luar cakupan/);
      await as(adminB);
      const other = await recap(kelB, 'kelurahan', 'year', 2024);
      assert.equal(other.total, 1); assert.equal(other.counts.ditolak, 1);
      assert.deepEqual(other.years, [2024, 2022]);
    });

    await ok('legacy NULL territories remain outside regional years/totals with a city-only RLS-visible warning', async () => {
      await as(admin);
      assert.equal(Number(await value(`select count(*) from reports where id='${uid(15)}'`)), 1);
      assert.equal(Number(await value(`select count(*) from reports where id='${uid(16)}'`)), 0);
      const visibleNull = Number(await value('select count(*) from reports where wilayah_id is null'));
      const data = await recap(city, 'kecamatan');
      assert.equal(data.unassigned_count, visibleNull);
      assert.ok(data.unassigned_count >= 1);
      assert.equal(data.years.includes(2019), false); assert.equal(data.years.includes(2018), false);
      assert.equal((await recap(districtA, 'kecamatan')).unassigned_count, 0);
      await as(adminA);
      assert.equal((await recap()).unassigned_count, 0);
    });

    await ok('recap denies nonadmins, unscoped admins and anonymous execution', async () => {
      for (const id of [w, officer, verifier, noScope]) {
        await as(id);
        await denied(() => recap(), /hanya tersedia untuk admin/);
      }
      await root(); await db.exec('set role anon');
      await denied(() => recap(), /permission denied/);
      await root(); await db.exec('set role authenticated');
      await denied(() => recap(), /hanya tersedia untuk admin/);
    });

    await ok('filtered CSV rows use the same WIB cohort, exclude foreign and NULL territories', async () => {
      await as(adminA);
      const data = await recap(districtA,'kecamatan','year',2024);
      const rows = (await db.query(`select * from public.admin_region_reports('${districtA}','kecamatan','year',2024,
        ${literal(data.period_start)}::timestamptz,${literal(data.period_end)}::timestamptz)`)).rows;
      assert.equal(rows.length,data.total);
      assert.ok(rows.some(row=>row.id===uid(1)));
      assert.ok(!rows.some(row=>[uid(2),uid(9),uid(10),uid(15),uid(16)].includes(row.id)));
      assert.ok(rows.every(row=>typeof row.pelapor==='string'&&typeof row.lat==='number'));
      await denied(()=>db.query(`select * from public.admin_region_reports('${districtB}','kecamatan','all',null,null,null)`),/luar cakupan/);
    });
    await ok('CSV refuses stale bounds and lost years instead of silently exporting another period', async()=>{
      await as(adminA);
      await denied(()=>db.query(`select * from public.admin_region_reports('${districtA}','kecamatan','year',2024,null,null)`),/Periode rekap berubah/);
      await denied(()=>db.query(`select * from public.admin_region_reports('${districtA}','kecamatan','year',2000,null,null)`),/Periode rekap berubah/);
      await as(w);
      await denied(()=>db.query(`select * from public.admin_region_reports('${districtA}','kecamatan','all',null,null,null)`),/hanya tersedia untuk admin/);
    });
    await ok('recap is read-only and leaves notification transport and Realtime publication unchanged', async () => {
      await root();
      assert.equal(await value('select count(*)::int from net.requests'), pushBefore);
      assert.deepEqual((await db.query("select schemaname,tablename from pg_publication_tables where pubname='supabase_realtime' order by 1,2")).rows, publicationBefore);
      assert.equal(await value("select current_setting('session_replication_role')"), 'origin');
    });
  } finally {
    await db.exec('rollback');
    await root();
  }
}

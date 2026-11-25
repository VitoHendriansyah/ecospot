import test from 'node:test';
import assert from 'node:assert/strict';
import {loadSources,parseCsv,validateSources,generateSql} from './import-wilayah.mjs';
test('18 source codes match; East Tanjungpinang belongs to Bukit Bestari by code',()=>{
  const {rows}=loadSources();
  assert.equal(rows.length,18);
  assert.equal(new Set(rows.map(r=>r.kode_kemendagri)).size,18);
  assert.equal(rows.find(r=>r.kode_kemendagri==='21.72.04.1001').kecamatan,'Bukit Bestari');
  assert.match(generateSql(rows),/st_union/);
  assert.equal(/extensions\.st_makevalid\s*\(/i.test(generateSql(rows)),false);
});
test('unmatched and duplicate source rows are reported rather than fabricated',()=>{
  const {rows}=loadSources();
  const geo={features:rows.map(r=>({properties:{kode_kemendagri:r.kode_kemendagri,kecamatan:r.kecamatan,kelurahan:r.kelurahan_baku},geometry:r.geometry}))};
  assert.throws(()=>validateSources([...rows,rows[0]],geo),/CSV duplikat/);
  geo.features.pop();
  assert.throws(()=>validateSources(rows,geo),/CSV tanpa GeoJSON/);
});
test('quoted CSV fields retain their source spelling',()=>{
  assert.deepEqual(parseCsv('nama,kode\r\n"A, B",21.72\r\n'),[{nama:'A, B',kode:'21.72'}]);
});

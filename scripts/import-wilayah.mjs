// Generate SQL locally; does not connect to or modify Supabase.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
export function parseCsv(text) {
  const rows=[]; let row=[],field='',quoted=false;
  for(let i=0;i<text.length;i++) {
    const c=text[i];
    if(c==='"') { if(quoted&&text[i+1]==='"'){field+='"';i++;}else quoted=!quoted; }
    else if(!quoted&&(c===','||c==='\n')) { row.push(field.replace(/\r$/,''));field='';if(c==='\n'){if(row.some(Boolean))rows.push(row);row=[];} }
    else field+=c;
  }
  if(quoted)throw Error('CSV: kutipan tidak ditutup');
  if(field||row.length){row.push(field.replace(/\r$/,''));rows.push(row);}
  const headers=rows.shift().map(x=>x.replace(/^\uFEFF/,''));
  return rows.map((r,i)=>{if(r.length!==headers.length)throw Error(`CSV baris ${i+2}: jumlah kolom salah`);return Object.fromEntries(headers.map((h,j)=>[h,r[j]]));});
}
export function validateSources(csv,geo) {
  const problems=[];const a=new Map(),b=new Map();
  for(const r of csv){const c=r.kode_kemendagri;if(a.has(c))problems.push(`CSV duplikat: ${c}`);a.set(c,r);if(!/^21\.72\.0[1-4]\.\d{4}$/.test(c))problems.push(`CSV kode tidak valid: ${c}`);}
  for(const f of geo.features??[]){const c=f.properties?.kode_kemendagri;if(b.has(c))problems.push(`GeoJSON duplikat: ${c}`);b.set(c,f);if(!['Polygon','MultiPolygon'].includes(f.geometry?.type))problems.push(`Tipe geometri tidak sesuai: ${c}`);}
  for(const [c,r] of a){const f=b.get(c);if(!f){problems.push(`CSV tanpa GeoJSON: ${c} (${r.kelurahan_baku})`);continue;}if(f.properties.kecamatan!==r.kecamatan||f.properties.kelurahan!==r.kelurahan_baku)problems.push(`Metadata berbeda pada kode ${c}; tidak dikoreksi otomatis`);}
  for(const c of b.keys())if(!a.has(c))problems.push(`GeoJSON tanpa CSV: ${c}`);
  if(csv.length!==18||b.size!==18)problems.push('Sumber harus berisi tepat 18 kelurahan unik');
  const groups=new Map();for(const [c,r]of a){const p=c.slice(0,8);if(groups.has(p)&&groups.get(p)!==r.kecamatan)problems.push(`Nama kecamatan bertentangan: ${p}`);groups.set(p,r.kecamatan);}
  if(groups.size!==4)problems.push('Sumber harus berisi 4 kecamatan');
  if(problems.length)throw Error(problems.join('\n'));
  return csv.map(r=>({...r,geometry:b.get(r.kode_kemendagri).geometry}));
}
const quote=s=>"'"+s.replaceAll("'","''")+"'";
export function generateSql(rows) {
  return `begin;
select pg_advisory_xact_lock(2172,20261124);
create temporary table wilayah_import on commit drop as
select x.kode_kemendagri,x.kecamatan,x.kelurahan_baku,
 extensions.st_multi(extensions.st_setsrid(extensions.st_geomfromgeojson(x.geometry::text),4326)) as geom
from jsonb_to_recordset(${quote(JSON.stringify(rows))}::jsonb)
as x(kode_kemendagri text,kecamatan text,kelurahan_baku text,geometry jsonb);
do $$ declare invalid_rows text; begin
 select string_agg(kode_kemendagri||' '||kelurahan_baku||': '||extensions.st_isvalidreason(geom), E'\n')
   into invalid_rows from wilayah_import where not extensions.st_isvalid(geom);
 if invalid_rows is not null then
   raise exception 'Geometri sumber tidak valid:%', E'\n'||invalid_rows;
 end if;
 if exists(select 1 from wilayah_import where not extensions.st_isvalid(geom)
   or extensions.st_isempty(geom) or extensions.st_area(geom)<=0
   or extensions.st_xmin(extensions.box3d(geom)) < -180 or extensions.st_xmax(extensions.box3d(geom)) > 180
   or extensions.st_ymin(extensions.box3d(geom)) < -90 or extensions.st_ymax(extensions.box3d(geom)) > 90) then
   raise exception 'Geometri tidak valid. Impor dibatalkan; tidak menggunakan ST_MakeValid otomatis.';
 end if;
 if exists(select 1 from public.wilayah w join wilayah_import s using(kode_kemendagri)
   where w.nama<>s.kelurahan_baku or w.level<>'kelurahan' or not extensions.st_equals(w.geometri,s.geom)) then
   raise exception 'Data tersimpan berbeda dari sumber; review dahulu, tidak menimpa nama/poligon.';
 end if;
end $$;
-- Existing matching codes retain IDs and geometry; imports are idempotent.
insert into public.wilayah(nama,level,parent_id,kode_kemendagri,geometri)
select 'Tanjungpinang','kota',null,'21.72',extensions.st_multi(extensions.st_union(geom)) from wilayah_import
on conflict(kode_kemendagri) do nothing;
insert into public.wilayah(nama,level,parent_id,kode_kemendagri,geometri)
select s.kecamatan,'kecamatan',p.id,left(s.kode_kemendagri,8),extensions.st_multi(extensions.st_union(s.geom))
from wilayah_import s cross join public.wilayah p where p.kode_kemendagri='21.72'
group by s.kecamatan,p.id,left(s.kode_kemendagri,8) on conflict(kode_kemendagri) do nothing;
insert into public.wilayah(nama,level,parent_id,kode_kemendagri,geometri)
select s.kelurahan_baku,'kelurahan',p.id,s.kode_kemendagri,s.geom from wilayah_import s
join public.wilayah p on p.kode_kemendagri=left(s.kode_kemendagri,8)
on conflict(kode_kemendagri) do nothing;
do $$ begin
 if (select count(*) from public.wilayah where kode_kemendagri='21.72' or kode_kemendagri like '21.72.%')<>23 then
   raise exception 'Jumlah wilayah tidak sesuai: harus 1 kota, 4 kecamatan, 18 kelurahan.';
 end if;
 if exists(select 1 from wilayah_import s join public.wilayah w using(kode_kemendagri)
   join public.wilayah p on p.id=w.parent_id where p.kode_kemendagri<>left(s.kode_kemendagri,8)) then
   raise exception 'Induk kelurahan tidak cocok dengan kode sumber.';
 end if;
 if exists(select 1 from public.wilayah w join (
   select left(kode_kemendagri,8) kode,extensions.st_multi(extensions.st_union(geom)) geom from wilayah_import group by 1
   union all select '21.72',extensions.st_multi(extensions.st_union(geom)) from wilayah_import
 ) s on s.kode=w.kode_kemendagri where not extensions.st_equals(w.geometri,s.geom)) then
   raise exception 'Geometri induk tersimpan berbeda dari ST_Union sumber.';
 end if;
 if exists(select 1 from public.wilayah where kode_kemendagri='21.72'
   and (nama<>'Tanjungpinang' or level<>'kota' or parent_id is not null))
   or exists(select 1 from public.wilayah w join
     (select distinct left(kode_kemendagri,8) kode,kecamatan from wilayah_import) s on s.kode=w.kode_kemendagri
     where w.nama<>s.kecamatan or w.level<>'kecamatan'
       or w.parent_id<>(select id from public.wilayah where kode_kemendagri='21.72')) then
   raise exception 'Nama/induk kota atau kecamatan tersimpan tidak cocok dengan sumber.';
 end if;
end $$;
select level,count(*) from public.wilayah group by level order by level;
commit;\n`;
}
export function loadSources() {
  const csv=readFileSync(resolve(root,'data/wilayah/wilayah_kelurahan_tanjungpinang.csv'),'utf8');
  const geo=readFileSync(resolve(root,'data/wilayah/batas_kelurahan_tanjungpinang.geojson'),'utf8');
  return {rows:validateSources(parseCsv(csv),JSON.parse(geo)),hashes:[csv,geo].map(x=>createHash('sha256').update(x).digest('hex'))};
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  try { const {rows,hashes}=loadSources();const out=resolve(process.argv[2]??resolve(root,'build/import-wilayah.sql'));
    mkdirSync(dirname(out),{recursive:true});
    writeFileSync(out,`-- Alf-Anas/batas-administrasi-indonesia; Juni 2023; batas indikatif, bukan resmi.\n-- CSV SHA256 ${hashes[0]}\n-- GeoJSON SHA256 ${hashes[1]}\n${generateSql(rows)}`);
    console.log(`Cocok: 18 kelurahan, 4 kecamatan. SQL: ${out}`);
  }catch(e){console.error(e.message);process.exitCode=1;}
}

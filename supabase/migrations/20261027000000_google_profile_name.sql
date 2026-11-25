begin;

-- PRD signup trigger: Google supplies full_name/name instead of nama.
-- Metadata never controls the initial role.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, nama, peran)
  values (new.id, coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'nama'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
    'Pengguna'
  ), 'warga');
  return new;
end;
$$;

commit;

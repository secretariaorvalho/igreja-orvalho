-- Keep the isolated schema aligned with the deployed Legendario profile fields.
begin;
alter table ibo_next.legend_members
  add column if not exists marital_status text,
  add column if not exists phone text,
  add column if not exists postal_code text,
  add column if not exists street text,
  add column if not exists house_number text,
  add column if not exists address_complement text,
  add column if not exists neighborhood text,
  add column if not exists residential_city text,
  add column if not exists residential_uf text;
alter table ibo_next.legend_profile_requests
  add column if not exists marital_status text,
  add column if not exists phone text,
  add column if not exists postal_code text,
  add column if not exists street text,
  add column if not exists house_number text,
  add column if not exists address_complement text,
  add column if not exists neighborhood text,
  add column if not exists residential_city text,
  add column if not exists residential_uf text;
commit;

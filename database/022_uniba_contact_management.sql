-- UNIBA Connect: shared contact-management schema.
-- This intentionally includes only company types, companies, and contacts.

begin;

create schema if not exists private;

create table if not exists public.company_types (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists company_types_name_unique
  on public.company_types (lower(name));

insert into public.company_types (name)
values
  ('Customer'),
  ('Prospect'),
  ('Supplier'),
  ('Manufacturer'),
  ('Distributor'),
  ('Dealer'),
  ('Importer'),
  ('Exporter'),
  ('Partner')
on conflict do nothing;

create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  short_name text,
  company_type text,
  company_type_id uuid references public.company_types(id),
  country text not null default '',
  city text not null default '',
  address text,
  formal_address text,
  registration_number text,
  website text,
  email text,
  phone text,
  tax_number text,
  notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  deleted_by uuid references public.profiles(id)
);

create unique index if not exists companies_registration_number_unique
  on public.companies (registration_number)
  where registration_number is not null and registration_number <> '';

create index if not exists companies_name_idx on public.companies (name);
create index if not exists companies_type_idx on public.companies (company_type_id);

create table if not exists public.company_contacts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  first_name text not null,
  last_name text,
  position text,
  email text not null default '',
  phone text not null default '',
  country text not null default '',
  mobile text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  deleted_by uuid references public.profiles(id)
);

create unique index if not exists company_contacts_email_unique
  on public.company_contacts (lower(email))
  where email <> '' and deleted_at is null;

create index if not exists company_contacts_company_idx
  on public.company_contacts (company_id);

create or replace function private.is_uniba_approved()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid() and approval_status = 'approved'
  )
$$;

create or replace function private.is_uniba_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and approval_status = 'approved'
      and role = 'admin'
  )
$$;

create or replace function private.set_uniba_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists company_types_set_updated_at on public.company_types;
create trigger company_types_set_updated_at
before update on public.company_types
for each row execute function private.set_uniba_updated_at();

drop trigger if exists companies_set_updated_at on public.companies;
create trigger companies_set_updated_at
before update on public.companies
for each row execute function private.set_uniba_updated_at();

drop trigger if exists company_contacts_set_updated_at on public.company_contacts;
create trigger company_contacts_set_updated_at
before update on public.company_contacts
for each row execute function private.set_uniba_updated_at();

alter table public.company_types enable row level security;
alter table public.companies enable row level security;
alter table public.company_contacts enable row level security;

drop policy if exists company_types_read on public.company_types;
create policy company_types_read
on public.company_types for select to authenticated
using (private.is_uniba_approved());

drop policy if exists company_types_admin_write on public.company_types;
create policy company_types_admin_write
on public.company_types for all to authenticated
using (private.is_uniba_admin())
with check (private.is_uniba_admin());

drop policy if exists companies_read on public.companies;
create policy companies_read
on public.companies for select to authenticated
using (private.is_uniba_approved() and deleted_at is null);

drop policy if exists companies_insert on public.companies;
create policy companies_insert
on public.companies for insert to authenticated
with check (private.is_uniba_approved());

drop policy if exists companies_update on public.companies;
create policy companies_update
on public.companies for update to authenticated
using (private.is_uniba_approved())
with check (private.is_uniba_approved());

drop policy if exists companies_delete_admin on public.companies;
create policy companies_delete_admin
on public.companies for delete to authenticated
using (private.is_uniba_admin());

drop policy if exists company_contacts_read on public.company_contacts;
create policy company_contacts_read
on public.company_contacts for select to authenticated
using (private.is_uniba_approved() and deleted_at is null);

drop policy if exists company_contacts_insert on public.company_contacts;
create policy company_contacts_insert
on public.company_contacts for insert to authenticated
with check (private.is_uniba_approved());

drop policy if exists company_contacts_update on public.company_contacts;
create policy company_contacts_update
on public.company_contacts for update to authenticated
using (private.is_uniba_approved())
with check (private.is_uniba_approved());

drop policy if exists company_contacts_delete_admin on public.company_contacts;
create policy company_contacts_delete_admin
on public.company_contacts for delete to authenticated
using (private.is_uniba_admin());

grant usage on schema private to authenticated;
revoke all on function private.is_uniba_approved() from public;
revoke all on function private.is_uniba_admin() from public;
grant execute on function private.is_uniba_approved() to authenticated;
grant execute on function private.is_uniba_admin() to authenticated;

grant select, insert, update, delete on public.company_types to authenticated;
grant select, insert, update, delete on public.companies to authenticated;
grant select, insert, update, delete on public.company_contacts to authenticated;

notify pgrst, 'reload schema';

commit;

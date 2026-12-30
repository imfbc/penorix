-- 1/6  Core identity: profiles, companies, members, categories, tags, app settings.
-- Rule: every table gets its RLS policies in the same migration it is created in.

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type public.company_size_tier as enum ('scout', 'ranger', 'captain', 'titan');
create type public.verification_level as enum ('unverified', 'business_verified', 'advanced_verified');
-- Order matters: comparisons such as verification_level < 'advanced_verified' rely on it.
create type public.join_cohort as enum ('founding', 'pioneer', 'regular');

-- ---------------------------------------------------------------------------
-- Generic helpers
-- ---------------------------------------------------------------------------
create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Role tags and capability badges are a closed vocabulary. The kind is derived
-- from the tag so the two can never disagree.
create function public.company_tag_kind(p_tag text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_tag in ('manufacturer', 'wholesaler', 'distributor', 'importer', 'exporter', 'retailer', 'agent')
      then 'role'
    when p_tag in ('ship_regional', 'ship_national', 'ship_international')
      then 'shipping'
    when p_tag in ('warehouse', 'cold_storage', 'own_factory')
      then 'facility'
    when p_tag in ('sample_available', 'incoterm_exw', 'incoterm_fob', 'incoterm_cif', 'incoterm_ddp')
      then 'terms'
    else null
  end;
$$;

-- ---------------------------------------------------------------------------
-- profiles  (1:1 with auth.users)
-- ---------------------------------------------------------------------------
create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  locale       text not null default 'en' check (locale in ('en', 'ko')),
  is_admin     boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- Create the profile row as soon as an auth user exists.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_locale text := coalesce(new.raw_user_meta_data ->> 'locale', 'en');
begin
  if v_locale not in ('en', 'ko') then
    v_locale := 'en';
  end if;

  insert into public.profiles (id, display_name, locale)
  values (
    new.id,
    nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', '')), ''),
    v_locale
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

revoke all on function public.handle_new_user() from public, anon, authenticated;

create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select p.is_admin from public.profiles p where p.id = (select auth.uid())),
    false
  );
$$;

alter table public.profiles enable row level security;

create policy profiles_select_own on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or public.is_admin());

create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Users may change only their own display name and language. is_admin is never client-writable.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name, locale) on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- app_settings  (operational numbers live here, never in code)
-- ---------------------------------------------------------------------------
create table public.app_settings (
  key         text primary key,
  value       jsonb not null,
  description text,
  updated_at  timestamptz not null default now()
);

create trigger app_settings_set_updated_at
  before update on public.app_settings
  for each row execute function public.set_updated_at();

insert into public.app_settings (key, value, description) values
  ('credits.quote_cost',          '1',   'Credits spent when a seller sends one quote.'),
  ('credits.signup_bonus',        '10',  'Free credits granted when a company profile is created.'),
  ('contacts.reveal_on',          '"quote_accepted"', 'Informational. Contact details are readable once a deal exists (see company_contacts RLS).'),
  ('cohort.founding_company_limit', '100', 'The first N companies get the Founding badge.'),
  ('cohort.pioneer_until',        'null', 'ISO timestamp. Companies created before it (and not Founding) get Pioneer. null = disabled.'),
  ('profile.max_categories',      '5',   'Maximum number of industries one company can list.');

alter table public.app_settings enable row level security;

create policy app_settings_select on public.app_settings
  for select to authenticated
  using (true);

create policy app_settings_admin_write on public.app_settings
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

revoke all on public.app_settings from anon, authenticated;
grant select, insert, update, delete on public.app_settings to authenticated;

create function public.app_setting_int(p_key text, p_default integer)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select case when jsonb_typeof(s.value) = 'number' then (s.value #>> '{}')::integer end
       from public.app_settings s where s.key = p_key),
    p_default
  );
$$;

revoke all on function public.app_setting_int(text, integer) from public, anon;
grant execute on function public.app_setting_int(text, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- companies  (the actor for everything; one company can be seller and buyer)
-- ---------------------------------------------------------------------------
create table public.companies (
  id                  uuid primary key default gen_random_uuid(),
  name                text not null check (char_length(btrim(name)) between 2 and 120),
  slug                text not null unique,
  country_code        char(2) not null check (country_code ~ '^[A-Z]{2}$'),
  description         text check (char_length(description) <= 2000),
  website             text check (char_length(website) <= 300),
  logo_path           text,
  size_tier           public.company_size_tier not null default 'scout',
  -- Everything below is written by the server only (see column grants).
  size_tier_verified  boolean not null default false,
  verification_level  public.verification_level not null default 'unverified',
  join_cohort         public.join_cohort not null default 'regular',
  activity_score      numeric(5, 2) not null default 0 check (activity_score between 0 and 100),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create index companies_country_idx on public.companies (country_code);

create trigger companies_set_updated_at
  before update on public.companies
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- company_members  (stage 1: one person per company, one company per person)
-- ---------------------------------------------------------------------------
create table public.company_members (
  company_id uuid not null references public.companies (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  role       text not null default 'owner' check (role in ('owner', 'admin', 'member')),
  created_at timestamptz not null default now(),
  primary key (company_id, user_id),
  -- Stage 1 rule. Drop this constraint when people may belong to several companies.
  constraint company_members_one_company_per_user unique (user_id)
);

create function public.is_company_member(p_company_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.company_members m
    where m.company_id = p_company_id and m.user_id = (select auth.uid())
  );
$$;

create function public.current_company_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.company_id from public.company_members m
  where m.user_id = (select auth.uid())
  limit 1;
$$;

alter table public.company_members enable row level security;

create policy company_members_select_own on public.company_members
  for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

-- No insert/update/delete policies: membership is created by create_company() only.
revoke all on public.company_members from anon, authenticated;
grant select on public.company_members to authenticated;

-- Companies: public profiles are readable by everyone (search engines included).
alter table public.companies enable row level security;

create policy companies_select_all on public.companies
  for select to anon, authenticated
  using (true);

create policy companies_update_member on public.companies
  for update to authenticated
  using (public.is_company_member(id))
  with check (public.is_company_member(id));

-- Insert goes through create_company(). Trust fields are never client-writable.
revoke all on public.companies from anon, authenticated;
grant select on public.companies to anon, authenticated;
grant update (name, country_code, description, website, logo_path, size_tier)
  on public.companies to authenticated;

-- ---------------------------------------------------------------------------
-- categories  (two levels: major -> minor)
-- ---------------------------------------------------------------------------
create table public.categories (
  id         uuid primary key default gen_random_uuid(),
  parent_id  uuid references public.categories (id) on delete restrict,
  slug       text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name_en    text not null,
  name_ko    text not null,
  sort_order integer not null default 0,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create index categories_parent_idx on public.categories (parent_id);

create function public.enforce_category_depth()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.parent_id is not null then
    if new.parent_id = new.id then
      raise exception 'category_cycle';
    end if;
    if exists (select 1 from public.categories c where c.id = new.parent_id and c.parent_id is not null) then
      raise exception 'category_depth_exceeded';
    end if;
  end if;
  return new;
end;
$$;

create trigger categories_enforce_depth
  before insert or update of parent_id on public.categories
  for each row execute function public.enforce_category_depth();

alter table public.categories enable row level security;

create policy categories_select_all on public.categories
  for select to anon, authenticated
  using (true);

create policy categories_admin_write on public.categories
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

revoke all on public.categories from anon, authenticated;
grant select on public.categories to anon, authenticated;
grant insert, update, delete on public.categories to authenticated;

-- ---------------------------------------------------------------------------
-- company_categories / company_tags
-- ---------------------------------------------------------------------------
create table public.company_categories (
  company_id  uuid not null references public.companies (id) on delete cascade,
  category_id uuid not null references public.categories (id) on delete restrict,
  primary key (company_id, category_id)
);

create index company_categories_category_idx on public.company_categories (category_id);

alter table public.company_categories enable row level security;

create policy company_categories_select_all on public.company_categories
  for select to anon, authenticated
  using (true);

create policy company_categories_member_insert on public.company_categories
  for insert to authenticated
  with check (public.is_company_member(company_id));

create policy company_categories_member_delete on public.company_categories
  for delete to authenticated
  using (public.is_company_member(company_id));

revoke all on public.company_categories from anon, authenticated;
grant select on public.company_categories to anon, authenticated;
grant insert, delete on public.company_categories to authenticated;

create table public.company_tags (
  company_id uuid not null references public.companies (id) on delete cascade,
  tag        text not null check (public.company_tag_kind(tag) is not null),
  kind       text generated always as (public.company_tag_kind(tag)) stored,
  primary key (company_id, tag)
);

alter table public.company_tags enable row level security;

create policy company_tags_select_all on public.company_tags
  for select to anon, authenticated
  using (true);

create policy company_tags_member_insert on public.company_tags
  for insert to authenticated
  with check (public.is_company_member(company_id));

create policy company_tags_member_delete on public.company_tags
  for delete to authenticated
  using (public.is_company_member(company_id));

revoke all on public.company_tags from anon, authenticated;
grant select on public.company_tags to anon, authenticated;
grant insert (company_id, tag), delete on public.company_tags to authenticated;

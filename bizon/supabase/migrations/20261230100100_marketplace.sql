-- 2/6  Marketplace: products, RFQs, quotes, deals, chat, contacts, credits.

create type public.product_status as enum ('draft', 'published', 'archived');
create type public.rfq_status as enum ('open', 'closed', 'awarded', 'cancelled', 'expired');
create type public.quote_status as enum ('submitted', 'accepted', 'rejected', 'withdrawn');
create type public.deal_status as enum ('active', 'completed', 'cancelled');
create type public.credit_reason as enum
  ('signup_bonus', 'quote_submit', 'purchase', 'membership_grant', 'refund', 'admin_adjust');

-- ---------------------------------------------------------------------------
-- products
-- Money is an integer in the currency's minor unit + an ISO 4217 code.
-- price_tiers: [{"min_qty": 100, "unit_price_minor": 250}, ...]
-- ---------------------------------------------------------------------------
create table public.products (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references public.companies (id) on delete cascade,
  category_id   uuid references public.categories (id) on delete set null,
  title         text not null check (char_length(btrim(title)) between 2 and 160),
  description   text check (char_length(description) <= 5000),
  image_paths   text[] not null default '{}' check (cardinality(image_paths) <= 10),
  currency      char(3) not null default 'USD' check (currency ~ '^[A-Z]{3}$'),
  price_tiers   jsonb not null default '[]' check (jsonb_typeof(price_tiers) = 'array'),
  min_order_qty integer not null default 1 check (min_order_qty > 0),
  status        public.product_status not null default 'draft',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index products_company_idx on public.products (company_id);
create index products_category_idx on public.products (category_id) where status = 'published';

create trigger products_set_updated_at
  before update on public.products
  for each row execute function public.set_updated_at();

alter table public.products enable row level security;

create policy products_select on public.products
  for select to anon, authenticated
  using (status = 'published' or public.is_company_member(company_id));

create policy products_member_insert on public.products
  for insert to authenticated
  with check (public.is_company_member(company_id));

create policy products_member_update on public.products
  for update to authenticated
  using (public.is_company_member(company_id))
  with check (public.is_company_member(company_id));

create policy products_member_delete on public.products
  for delete to authenticated
  using (public.is_company_member(company_id));

revoke all on public.products from anon, authenticated;
grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;

-- ---------------------------------------------------------------------------
-- rfqs  (buyer's request for quotes)
-- Only country/city of the destination is stored; the street address is shared
-- through company_contacts after a deal exists.
-- ---------------------------------------------------------------------------
create table public.rfqs (
  id                     uuid primary key default gen_random_uuid(),
  buyer_company_id       uuid not null references public.companies (id) on delete cascade,
  product_id             uuid references public.products (id) on delete set null,
  category_id            uuid references public.categories (id) on delete set null,
  title                  text not null check (char_length(btrim(title)) between 2 and 160),
  description            text check (char_length(description) <= 5000),
  quantity               integer not null check (quantity > 0),
  unit                   text check (char_length(unit) <= 30),
  target_unit_price_minor bigint check (target_unit_price_minor >= 0),
  currency               char(3) not null default 'USD' check (currency ~ '^[A-Z]{3}$'),
  needed_by              date,
  ship_to_country        char(2) check (ship_to_country ~ '^[A-Z]{2}$'),
  ship_to_city           text check (char_length(ship_to_city) <= 120),
  status                 public.rfq_status not null default 'open',
  expires_at             timestamptz,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now()
);

create index rfqs_buyer_idx on public.rfqs (buyer_company_id);
create index rfqs_open_category_idx on public.rfqs (category_id, created_at desc) where status = 'open';

create trigger rfqs_set_updated_at
  before update on public.rfqs
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- quotes  (seller's offer; created only by submit_quote(), which also spends the credit)
-- ---------------------------------------------------------------------------
create table public.quotes (
  id                uuid primary key default gen_random_uuid(),
  rfq_id            uuid not null references public.rfqs (id) on delete cascade,
  seller_company_id uuid not null references public.companies (id) on delete cascade,
  unit_price_minor  bigint not null check (unit_price_minor >= 0),
  currency          char(3) not null check (currency ~ '^[A-Z]{3}$'),
  min_qty           integer check (min_qty > 0),
  lead_time_days    integer check (lead_time_days >= 0),
  terms             text check (char_length(terms) <= 3000),
  status            public.quote_status not null default 'submitted',
  credit_cost       integer not null default 0 check (credit_cost >= 0),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint quotes_one_per_seller unique (rfq_id, seller_company_id)
);

create index quotes_seller_idx on public.quotes (seller_company_id);

create trigger quotes_set_updated_at
  before update on public.quotes
  for each row execute function public.set_updated_at();

-- RLS helpers. rfqs and quotes reference each other in their policies, so the
-- cross lookups go through security-definer functions to avoid policy recursion.
create function public.owns_rfq(p_rfq_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.rfqs r
    where r.id = p_rfq_id and public.is_company_member(r.buyer_company_id)
  );
$$;

create function public.has_quoted_rfq(p_rfq_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.quotes q
    where q.rfq_id = p_rfq_id and public.is_company_member(q.seller_company_id)
  );
$$;

alter table public.rfqs enable row level security;

create policy rfqs_select on public.rfqs
  for select to authenticated
  using (
    status = 'open'
    or public.is_company_member(buyer_company_id)
    or public.has_quoted_rfq(id)
    or public.is_admin()
  );

create policy rfqs_buyer_insert on public.rfqs
  for insert to authenticated
  with check (public.is_company_member(buyer_company_id) and status = 'open');

-- Buyers may edit or close their own request, but 'awarded' is set only by accept_quote().
create policy rfqs_buyer_update on public.rfqs
  for update to authenticated
  using (public.is_company_member(buyer_company_id))
  with check (
    public.is_company_member(buyer_company_id)
    and status in ('open', 'closed', 'cancelled')
  );

revoke all on public.rfqs from anon, authenticated;
grant select on public.rfqs to authenticated;
grant insert (buyer_company_id, product_id, category_id, title, description, quantity, unit,
              target_unit_price_minor, currency, needed_by, ship_to_country, ship_to_city, expires_at)
  on public.rfqs to authenticated;
grant update (title, description, quantity, unit, target_unit_price_minor, currency, needed_by,
              ship_to_country, ship_to_city, expires_at, status)
  on public.rfqs to authenticated;

alter table public.quotes enable row level security;

create policy quotes_select on public.quotes
  for select to authenticated
  using (
    public.is_company_member(seller_company_id)
    or public.owns_rfq(rfq_id)
    or public.is_admin()
  );

-- No client writes: submit_quote() and accept_quote() are the only writers.
revoke all on public.quotes from anon, authenticated;
grant select on public.quotes to authenticated;

-- ---------------------------------------------------------------------------
-- deals  (created when a buyer accepts a quote)
-- ---------------------------------------------------------------------------
create table public.deals (
  id                uuid primary key default gen_random_uuid(),
  rfq_id            uuid not null references public.rfqs (id) on delete restrict,
  quote_id          uuid not null unique references public.quotes (id) on delete restrict,
  buyer_company_id  uuid not null references public.companies (id) on delete restrict,
  seller_company_id uuid not null references public.companies (id) on delete restrict,
  status            public.deal_status not null default 'active',
  accepted_at       timestamptz not null default now(),
  completed_at      timestamptz,
  created_at        timestamptz not null default now(),
  check (buyer_company_id <> seller_company_id)
);

create index deals_buyer_idx on public.deals (buyer_company_id);
create index deals_seller_idx on public.deals (seller_company_id);

alter table public.deals enable row level security;

create policy deals_select on public.deals
  for select to authenticated
  using (
    public.is_company_member(buyer_company_id)
    or public.is_company_member(seller_company_id)
    or public.is_admin()
  );

revoke all on public.deals from anon, authenticated;
grant select on public.deals to authenticated;

-- ---------------------------------------------------------------------------
-- company_contacts  (kept apart from companies so it can be locked down)
-- Readable by: the company itself, the counterpart of a non-cancelled deal, admins.
-- ---------------------------------------------------------------------------
create table public.company_contacts (
  company_id    uuid primary key references public.companies (id) on delete cascade,
  phone         text check (char_length(phone) <= 40),
  email         text check (char_length(email) <= 254),
  messenger     text check (char_length(messenger) <= 120),
  address_line1 text check (char_length(address_line1) <= 200),
  address_line2 text check (char_length(address_line2) <= 200),
  city          text check (char_length(city) <= 120),
  region        text check (char_length(region) <= 120),
  postal_code   text check (char_length(postal_code) <= 20),
  updated_at    timestamptz not null default now()
);

create trigger company_contacts_set_updated_at
  before update on public.company_contacts
  for each row execute function public.set_updated_at();

create function public.has_deal_with(p_company_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.deals d
    where d.status <> 'cancelled'
      and (
        (d.buyer_company_id = p_company_id and public.is_company_member(d.seller_company_id))
        or (d.seller_company_id = p_company_id and public.is_company_member(d.buyer_company_id))
      )
  );
$$;

alter table public.company_contacts enable row level security;

create policy company_contacts_select on public.company_contacts
  for select to authenticated
  using (
    public.is_company_member(company_id)
    or public.has_deal_with(company_id)
    or public.is_admin()
  );

create policy company_contacts_member_insert on public.company_contacts
  for insert to authenticated
  with check (public.is_company_member(company_id));

create policy company_contacts_member_update on public.company_contacts
  for update to authenticated
  using (public.is_company_member(company_id))
  with check (public.is_company_member(company_id));

revoke all on public.company_contacts from anon, authenticated;
grant select, insert, update on public.company_contacts to authenticated;

-- ---------------------------------------------------------------------------
-- conversations / messages
-- ---------------------------------------------------------------------------
create table public.conversations (
  id                uuid primary key default gen_random_uuid(),
  rfq_id            uuid references public.rfqs (id) on delete cascade,
  deal_id           uuid references public.deals (id) on delete set null,
  buyer_company_id  uuid not null references public.companies (id) on delete cascade,
  seller_company_id uuid not null references public.companies (id) on delete cascade,
  created_at        timestamptz not null default now(),
  check (buyer_company_id <> seller_company_id),
  constraint conversations_one_per_rfq_seller unique (rfq_id, seller_company_id)
);

create index conversations_buyer_idx on public.conversations (buyer_company_id);
create index conversations_seller_idx on public.conversations (seller_company_id);

create table public.messages (
  id                 bigint generated always as identity primary key,
  conversation_id    uuid not null references public.conversations (id) on delete cascade,
  sender_company_id  uuid not null references public.companies (id) on delete cascade,
  sender_user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  body               text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at         timestamptz not null default now()
);

create index messages_conversation_idx on public.messages (conversation_id, created_at);

create function public.is_conversation_participant(p_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.conversations c
    where c.id = p_conversation_id
      and (public.is_company_member(c.buyer_company_id) or public.is_company_member(c.seller_company_id))
  );
$$;

create function public.can_post_in_conversation(p_conversation_id uuid, p_company_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_company_member(p_company_id)
     and exists (
       select 1 from public.conversations c
       where c.id = p_conversation_id
         and p_company_id in (c.buyer_company_id, c.seller_company_id)
     );
$$;

alter table public.conversations enable row level security;
alter table public.messages enable row level security;

create policy conversations_select on public.conversations
  for select to authenticated
  using (
    public.is_company_member(buyer_company_id)
    or public.is_company_member(seller_company_id)
    or public.is_admin()
  );

create policy messages_select on public.messages
  for select to authenticated
  using (public.is_conversation_participant(conversation_id) or public.is_admin());

create policy messages_insert on public.messages
  for insert to authenticated
  with check (
    sender_user_id = (select auth.uid())
    and public.can_post_in_conversation(conversation_id, sender_company_id)
  );

-- Conversations are created by accept_quote() now (and by a start-conversation function with the chat feature).
-- Messages are immutable.
revoke all on public.conversations from anon, authenticated;
grant select on public.conversations to authenticated;
revoke all on public.messages from anon, authenticated;
grant select on public.messages to authenticated;
grant insert (conversation_id, sender_company_id, body) on public.messages to authenticated;

-- Realtime for chat (the publication exists on Supabase; skipped elsewhere).
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- credit_ledger  (append-only; balance = sum(delta))
-- ---------------------------------------------------------------------------
create table public.credit_ledger (
  id         bigint generated always as identity primary key,
  company_id uuid not null references public.companies (id) on delete cascade,
  delta      integer not null check (delta <> 0),
  reason     public.credit_reason not null,
  quote_id   uuid references public.quotes (id) on delete set null,
  note       text,
  created_at timestamptz not null default now()
);

create index credit_ledger_company_idx on public.credit_ledger (company_id, created_at desc);
-- A company can receive the signup bonus only once.
create unique index credit_ledger_one_signup_bonus
  on public.credit_ledger (company_id) where reason = 'signup_bonus';

alter table public.credit_ledger enable row level security;

create policy credit_ledger_select on public.credit_ledger
  for select to authenticated
  using (public.is_company_member(company_id) or public.is_admin());

-- Credits change on the server only.
revoke all on public.credit_ledger from anon, authenticated;
grant select on public.credit_ledger to authenticated;

-- Balance for one company. Runs as the caller, so RLS limits it to their own company.
create function public.credit_balance(p_company_id uuid)
returns integer
language sql
stable
set search_path = ''
as $$
  select coalesce(sum(l.delta), 0)::integer
  from public.credit_ledger l
  where l.company_id = p_company_id;
$$;

revoke all on function public.credit_balance(uuid) from public, anon;
grant execute on function public.credit_balance(uuid) to authenticated;

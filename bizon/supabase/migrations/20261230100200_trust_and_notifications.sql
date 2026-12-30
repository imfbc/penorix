-- 3/6  Trust and notifications: verifications, reviews, notifications.

create type public.verification_status as enum ('pending', 'approved', 'rejected');

-- ---------------------------------------------------------------------------
-- verifications  (application + uploaded documents + review result)
-- Documents live in the private 'verification-docs' bucket under {company_id}/.
-- Review happens in review_verification(); clients cannot update rows.
-- ---------------------------------------------------------------------------
create table public.verifications (
  id              uuid primary key default gen_random_uuid(),
  company_id      uuid not null references public.companies (id) on delete cascade,
  requested_level public.verification_level not null
                    check (requested_level in ('business_verified', 'advanced_verified')),
  status          public.verification_status not null default 'pending',
  document_paths  text[] not null default '{}' check (cardinality(document_paths) <= 20),
  applicant_note  text check (char_length(applicant_note) <= 2000),
  reviewed_by     uuid references auth.users (id) on delete set null,
  reviewed_at     timestamptz,
  review_note     text check (char_length(review_note) <= 2000),
  created_at      timestamptz not null default now()
);

create index verifications_company_idx on public.verifications (company_id);
create index verifications_pending_idx on public.verifications (created_at) where status = 'pending';
create unique index verifications_one_pending_per_level
  on public.verifications (company_id, requested_level) where status = 'pending';

alter table public.verifications enable row level security;

create policy verifications_select on public.verifications
  for select to authenticated
  using (public.is_company_member(company_id) or public.is_admin());

create policy verifications_member_insert on public.verifications
  for insert to authenticated
  with check (
    public.is_company_member(company_id)
    and status = 'pending'
    and reviewed_by is null
  );

revoke all on public.verifications from anon, authenticated;
grant select on public.verifications to authenticated;
grant insert (company_id, requested_level, document_paths, applicant_note)
  on public.verifications to authenticated;

-- ---------------------------------------------------------------------------
-- reviews  (one per side per completed deal; public)
-- ---------------------------------------------------------------------------
create table public.reviews (
  id                  uuid primary key default gen_random_uuid(),
  deal_id             uuid not null references public.deals (id) on delete cascade,
  reviewer_company_id uuid not null references public.companies (id) on delete cascade,
  reviewee_company_id uuid not null references public.companies (id) on delete cascade,
  rating              smallint not null check (rating between 1 and 5),
  comment             text check (char_length(comment) <= 2000),
  created_at          timestamptz not null default now(),
  check (reviewer_company_id <> reviewee_company_id),
  constraint reviews_one_per_side unique (deal_id, reviewer_company_id)
);

create index reviews_reviewee_idx on public.reviews (reviewee_company_id);

create function public.deal_allows_review(p_deal_id uuid, p_reviewer uuid, p_reviewee uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.deals d
    where d.id = p_deal_id
      and d.status = 'completed'
      and ((d.buyer_company_id = p_reviewer and d.seller_company_id = p_reviewee)
        or (d.seller_company_id = p_reviewer and d.buyer_company_id = p_reviewee))
  );
$$;

alter table public.reviews enable row level security;

create policy reviews_select_all on public.reviews
  for select to anon, authenticated
  using (true);

create policy reviews_member_insert on public.reviews
  for insert to authenticated
  with check (
    public.is_company_member(reviewer_company_id)
    and public.deal_allows_review(deal_id, reviewer_company_id, reviewee_company_id)
  );

revoke all on public.reviews from anon, authenticated;
grant select on public.reviews to anon, authenticated;
grant insert (deal_id, reviewer_company_id, reviewee_company_id, rating, comment)
  on public.reviews to authenticated;

-- ---------------------------------------------------------------------------
-- notifications  (written by server functions; users read and mark as read)
-- ---------------------------------------------------------------------------
create table public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  type       text not null,
  payload    jsonb not null default '{}',
  read_at    timestamptz,
  created_at timestamptz not null default now()
);

create index notifications_user_idx on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;

create policy notifications_select_own on public.notifications
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy notifications_update_own on public.notifications
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

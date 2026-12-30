-- 4/6  Server-side functions. Anything that moves credits, creates a deal or changes
-- a trust level happens here, inside one transaction, never from the browser.
-- Error codes are raised as plain messages (e.g. 'insufficient_credits') for the app to translate.

-- ---------------------------------------------------------------------------
-- create_company: company + owner membership + industries + tags + contacts + signup credits
-- ---------------------------------------------------------------------------
create function public.create_company(
  p_name          text,
  p_country_code  text,
  p_description   text default null,
  p_website       text default null,
  p_size_tier     public.company_size_tier default 'scout',
  p_category_ids  uuid[] default '{}',
  p_tags          text[] default '{}',
  p_phone         text default null,
  p_contact_email text default null,
  p_address_line1 text default null,
  p_address_line2 text default null,
  p_city          text default null,
  p_region        text default null,
  p_postal_code   text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid            uuid := (select auth.uid());
  v_name           text := btrim(coalesce(p_name, ''));
  v_country        text := upper(btrim(coalesce(p_country_code, '')));
  v_categories     uuid[] := coalesce(
                       (select array_agg(distinct c) from unnest(p_category_ids) as c), '{}');
  v_tags           text[] := coalesce(
                       (select array_agg(distinct t) from unnest(p_tags) as t), '{}');
  v_company        uuid;
  v_slug           text;
  v_cohort         public.join_cohort := 'regular';
  v_founding_limit integer;
  v_pioneer_until  timestamptz;
  v_bonus          integer;
  v_valid_count    integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if exists (select 1 from public.company_members m where m.user_id = v_uid) then
    raise exception 'company_exists';
  end if;
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_name';
  end if;
  if v_country !~ '^[A-Z]{2}$' then
    raise exception 'invalid_country';
  end if;

  -- Industries: at least one, all active, within the configured maximum.
  if cardinality(v_categories) = 0 then
    raise exception 'category_required';
  end if;
  if cardinality(v_categories) > public.app_setting_int('profile.max_categories', 5) then
    raise exception 'too_many_categories';
  end if;
  select count(*) into v_valid_count
  from public.categories c
  where c.id = any (v_categories) and c.is_active;
  if v_valid_count <> cardinality(v_categories) then
    raise exception 'invalid_category';
  end if;

  -- Tags: closed vocabulary, at least one role.
  if exists (select 1 from unnest(v_tags) t where public.company_tag_kind(t) is null) then
    raise exception 'invalid_tag';
  end if;
  if not exists (select 1 from unnest(v_tags) t where public.company_tag_kind(t) = 'role') then
    raise exception 'role_required';
  end if;

  -- Join cohort: first N companies are Founding; Pioneer until a configured date.
  v_founding_limit := public.app_setting_int('cohort.founding_company_limit', 0);
  select case when jsonb_typeof(s.value) = 'string' then (s.value #>> '{}')::timestamptz end
    into v_pioneer_until
    from public.app_settings s where s.key = 'cohort.pioneer_until';
  if (select count(*) from public.companies) < v_founding_limit then
    v_cohort := 'founding';
  elsif v_pioneer_until is not null and now() < v_pioneer_until then
    v_cohort := 'pioneer';
  end if;

  v_slug := trim(both '-' from lower(regexp_replace(v_name, '[^a-zA-Z0-9]+', '-', 'g')));
  if v_slug = '' then
    v_slug := 'company';
  end if;
  v_slug := left(v_slug, 48) || '-' || substr(md5(random()::text || clock_timestamp()::text), 1, 6);

  insert into public.companies (name, slug, country_code, description, website, size_tier, join_cohort)
  values (
    v_name, v_slug, v_country,
    nullif(btrim(coalesce(p_description, '')), ''),
    nullif(btrim(coalesce(p_website, '')), ''),
    coalesce(p_size_tier, 'scout'),
    v_cohort
  )
  returning id into v_company;

  insert into public.company_members (company_id, user_id, role)
  values (v_company, v_uid, 'owner');

  insert into public.company_categories (company_id, category_id)
  select v_company, c from unnest(v_categories) as c;

  insert into public.company_tags (company_id, tag)
  select v_company, t from unnest(v_tags) as t;

  insert into public.company_contacts
    (company_id, phone, email, address_line1, address_line2, city, region, postal_code)
  values (
    v_company,
    nullif(btrim(coalesce(p_phone, '')), ''),
    coalesce(
      nullif(btrim(coalesce(p_contact_email, '')), ''),
      (select u.email from auth.users u where u.id = v_uid)
    ),
    nullif(btrim(coalesce(p_address_line1, '')), ''),
    nullif(btrim(coalesce(p_address_line2, '')), ''),
    nullif(btrim(coalesce(p_city, '')), ''),
    nullif(btrim(coalesce(p_region, '')), ''),
    nullif(btrim(coalesce(p_postal_code, '')), '')
  );

  v_bonus := public.app_setting_int('credits.signup_bonus', 0);
  if v_bonus > 0 then
    insert into public.credit_ledger (company_id, delta, reason, note)
    values (v_company, v_bonus, 'signup_bonus', 'Welcome credits');
  end if;

  return v_company;
end;
$$;

-- ---------------------------------------------------------------------------
-- submit_quote: spend credits and create the quote in one transaction
-- ---------------------------------------------------------------------------
create function public.submit_quote(
  p_rfq_id           uuid,
  p_unit_price_minor bigint,
  p_currency         text,
  p_min_qty          integer default null,
  p_lead_time_days   integer default null,
  p_terms            text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := (select auth.uid());
  v_company  uuid;
  v_rfq      public.rfqs%rowtype;
  v_cost     integer;
  v_balance  integer;
  v_quote    uuid;
  v_currency text := upper(btrim(coalesce(p_currency, '')));
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  select m.company_id into v_company
  from public.company_members m where m.user_id = v_uid;
  if v_company is null then
    raise exception 'company_required';
  end if;

  -- Serialize this company's credit spending so two quotes cannot both pass the balance check.
  perform 1 from public.companies c where c.id = v_company for update;

  select * into v_rfq from public.rfqs r where r.id = p_rfq_id for share;
  if not found then
    raise exception 'rfq_not_found';
  end if;
  if v_rfq.status <> 'open' or (v_rfq.expires_at is not null and v_rfq.expires_at <= now()) then
    raise exception 'rfq_not_open';
  end if;
  if v_rfq.buyer_company_id = v_company then
    raise exception 'own_rfq';
  end if;
  if exists (select 1 from public.quotes q where q.rfq_id = p_rfq_id and q.seller_company_id = v_company) then
    raise exception 'already_quoted';
  end if;
  if p_unit_price_minor is null or p_unit_price_minor < 0 or v_currency !~ '^[A-Z]{3}$'
     or coalesce(p_min_qty, 1) <= 0 or coalesce(p_lead_time_days, 0) < 0 then
    raise exception 'invalid_input';
  end if;

  v_cost := public.app_setting_int('credits.quote_cost', 1);
  select coalesce(sum(l.delta), 0) into v_balance
  from public.credit_ledger l where l.company_id = v_company;
  if v_balance < v_cost then
    raise exception 'insufficient_credits';
  end if;

  insert into public.quotes
    (rfq_id, seller_company_id, unit_price_minor, currency, min_qty, lead_time_days, terms, credit_cost)
  values
    (p_rfq_id, v_company, p_unit_price_minor, v_currency, p_min_qty, p_lead_time_days,
     nullif(btrim(coalesce(p_terms, '')), ''), v_cost)
  returning id into v_quote;

  if v_cost > 0 then
    insert into public.credit_ledger (company_id, delta, reason, quote_id)
    values (v_company, -v_cost, 'quote_submit', v_quote);
  end if;

  insert into public.notifications (user_id, type, payload)
  select m.user_id, 'quote_received',
         jsonb_build_object('rfq_id', p_rfq_id, 'quote_id', v_quote)
  from public.company_members m
  where m.company_id = v_rfq.buyer_company_id;

  return v_quote;
end;
$$;

-- ---------------------------------------------------------------------------
-- accept_quote: buyer picks one quote -> deal + conversation; contacts become readable
-- ---------------------------------------------------------------------------
create function public.accept_quote(p_quote_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := (select auth.uid());
  v_quote public.quotes%rowtype;
  v_rfq   public.rfqs%rowtype;
  v_deal  uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  select * into v_quote from public.quotes q where q.id = p_quote_id;
  if not found then
    raise exception 'quote_not_found';
  end if;

  select * into v_rfq from public.rfqs r where r.id = v_quote.rfq_id for update;
  if not exists (
    select 1 from public.company_members m
    where m.company_id = v_rfq.buyer_company_id and m.user_id = v_uid
  ) then
    raise exception 'not_allowed';
  end if;
  if v_rfq.status <> 'open' then
    raise exception 'rfq_not_open';
  end if;

  -- Re-read under the rfq lock so two accepts cannot both succeed.
  select * into v_quote from public.quotes q where q.id = p_quote_id for update;
  if v_quote.status <> 'submitted' then
    raise exception 'quote_not_available';
  end if;

  update public.quotes set status = 'accepted' where id = p_quote_id;
  update public.quotes set status = 'rejected'
    where rfq_id = v_rfq.id and id <> p_quote_id and status = 'submitted';
  update public.rfqs set status = 'awarded' where id = v_rfq.id;

  insert into public.deals (rfq_id, quote_id, buyer_company_id, seller_company_id)
  values (v_rfq.id, p_quote_id, v_rfq.buyer_company_id, v_quote.seller_company_id)
  returning id into v_deal;

  insert into public.conversations (rfq_id, deal_id, buyer_company_id, seller_company_id)
  values (v_rfq.id, v_deal, v_rfq.buyer_company_id, v_quote.seller_company_id)
  on conflict (rfq_id, seller_company_id) do update set deal_id = excluded.deal_id;

  insert into public.notifications (user_id, type, payload)
  select m.user_id,
         case when m.company_id = v_quote.seller_company_id then 'quote_accepted' else 'quote_rejected' end,
         jsonb_build_object('rfq_id', v_rfq.id, 'quote_id', q.id, 'deal_id',
                            case when q.id = p_quote_id then v_deal end)
  from public.quotes q
  join public.company_members m on m.company_id = q.seller_company_id
  where q.rfq_id = v_rfq.id;

  return v_deal;
end;
$$;

-- ---------------------------------------------------------------------------
-- review_verification: admin decision; only this function can raise verification_level
-- ---------------------------------------------------------------------------
create function public.review_verification(
  p_verification_id uuid,
  p_approve         boolean,
  p_note            text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_ver public.verifications%rowtype;
begin
  if v_uid is null or not public.is_admin() then
    raise exception 'not_allowed';
  end if;

  select * into v_ver from public.verifications v
  where v.id = p_verification_id and v.status = 'pending' for update;
  if not found then
    raise exception 'verification_not_pending';
  end if;

  update public.verifications
  set status = case when p_approve then 'approved'::public.verification_status
                    else 'rejected'::public.verification_status end,
      reviewed_by = v_uid,
      reviewed_at = now(),
      review_note = nullif(btrim(coalesce(p_note, '')), '')
  where id = p_verification_id;

  if p_approve then
    update public.companies c
    set verification_level = v_ver.requested_level
    where c.id = v_ver.company_id and c.verification_level < v_ver.requested_level;
  end if;

  insert into public.notifications (user_id, type, payload)
  select m.user_id, 'verification_reviewed',
         jsonb_build_object('verification_id', p_verification_id, 'approved', p_approve)
  from public.company_members m where m.company_id = v_ver.company_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Privileges: callable by signed-in users only (each function checks auth.uid() itself).
-- Supabase grants EXECUTE to anon by default, so anon is revoked explicitly.
-- ---------------------------------------------------------------------------
revoke all on function public.create_company(text, text, text, text, public.company_size_tier, uuid[], text[],
  text, text, text, text, text, text, text) from public, anon;
revoke all on function public.submit_quote(uuid, bigint, text, integer, integer, text) from public, anon;
revoke all on function public.accept_quote(uuid) from public, anon;
revoke all on function public.review_verification(uuid, boolean, text) from public, anon;

grant execute on function public.create_company(text, text, text, text, public.company_size_tier, uuid[], text[],
  text, text, text, text, text, text, text) to authenticated;
grant execute on function public.submit_quote(uuid, bigint, text, integer, integer, text) to authenticated;
grant execute on function public.accept_quote(uuid) to authenticated;
grant execute on function public.review_verification(uuid, boolean, text) to authenticated;

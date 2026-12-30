\set ON_ERROR_STOP on
create schema t;
grant usage on schema t to public;
create function t.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u::text, false); execute 'set role authenticated'; end $$;
create function t.as_anon() returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', '', false); execute 'set role anon'; end $$;
create function t.su() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- run sql, expect an error whose message matches pattern
create function t.fails(label text, q text, pat text) returns void language plpgsql as $$
declare m text;
begin
  begin execute q; exception when others then m := sqlerrm; end;
  if m is null then raise exception 'FAIL % : expected error /%/ but succeeded', label, pat; end if;
  if m !~* pat then raise exception 'FAIL % : error "%" does not match /%/', label, m, pat; end if;
  raise notice 'ok   %  (%)', label, m;
end $$;
create function t.rows(label text, q text, expected bigint) returns void language plpgsql as $$
declare n bigint;
begin
  execute 'select count(*) from (' || q || ') s' into n;
  if n <> expected then raise exception 'FAIL % : got % rows, expected %', label, n, expected; end if;
  raise notice 'ok   %  (% rows)', label, n;
end $$;
grant execute on all functions in schema t to public;

insert into auth.users (id, email, raw_user_meta_data) values
 ('a0000000-0000-0000-0000-00000000000a','seller@a.test','{"full_name":"Seller A","locale":"ko"}'),
 ('b0000000-0000-0000-0000-00000000000b','buyer@b.test','{}'),
 ('c0000000-0000-0000-0000-00000000000c','seller@c.test','{"locale":"xx"}'),
 ('d0000000-0000-0000-0000-00000000000d','nocompany@d.test','{}');


create table t.ids(k text primary key, v uuid);
grant all on t.ids to public;
create function t.id(k text) returns uuid language sql as $$ select v from t.ids where k = $1 $$;

-- 1. company creation ---------------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        C uuid := 'c0000000-0000-0000-0000-00000000000c'; D uuid := 'd0000000-0000-0000-0000-00000000000d';
        cat uuid; ca uuid; cb uuid; cc uuid;
begin
  perform t.rows('profile row created for each auth user', 'select 1 from public.profiles', 4);
  if (select locale from public.profiles where id = A) <> 'ko' then raise exception 'locale ko expected'; end if;
  if (select locale from public.profiles where id = C) <> 'en' then raise exception 'invalid locale must fall back to en'; end if;
  select id into cat from public.categories where slug = 'food-beverage-snacks';
  insert into t.ids values ('cat', cat);

  perform t.as_user(A);
  ca := public.create_company('Alpha Foods', 'kr', 'desc', null, 'ranger', array[cat], array['manufacturer','ship_international'], '+82-10', null, '1 Main St', null, 'Seoul', null, '04524');
  perform t.fails('2nd company for same user', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])', 'Again','KR','scout', array[cat]::text, '{agent}'), 'company_exists');
  perform t.su();
  insert into t.ids values ('ca', ca);
  if (select count(*) from public.company_tags where company_id = ca) <> 2 then raise exception 'tags'; end if;
  if (select join_cohort from public.companies where id = ca) <> 'founding' then raise exception 'first company must be founding'; end if;
  if (select country_code from public.companies where id = ca) <> 'KR' then raise exception 'country must be upper-cased'; end if;
  if (select email from public.company_contacts where company_id = ca) <> 'seller@a.test' then raise exception 'contact email default'; end if;
  if (select sum(delta) from public.credit_ledger where company_id = ca) <> 10 then raise exception 'signup bonus 10'; end if;

  perform t.as_user(B);
  cb := public.create_company('Beta Trading 베타', 'US', null, null, 'scout', array[cat], array['importer'], null, null, null, null, null, null, null);
  perform t.as_user(C);
  cc := public.create_company('감마', 'JP', null, null, 'scout', array[cat], array['wholesaler'], null, null, null, null, null, null, null);
  perform t.su();
  insert into t.ids values ('cb', cb), ('cc', cc);
  if (select slug from public.companies where id = cc) !~ '^company-[0-9a-f]{6}$' then raise exception 'non-latin name slug fallback: %', (select slug from public.companies where id = cc); end if;

  perform t.as_user(D);
  perform t.fails('no category', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])','X Co','US','scout','{}','{agent}'), 'category_required');
  perform t.fails('no role tag', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])','X Co','US','scout',array[cat]::text,'{warehouse}'), 'role_required');
  perform t.fails('unknown tag', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])','X Co','US','scout',array[cat]::text,'{agent,hacker}'), 'invalid_tag');
  perform t.fails('bad country code', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])','X Co','USA','scout',array[cat]::text,'{agent}'), 'invalid_country');
  perform t.fails('unknown category', format('select public.create_company(%L,%L,null,null,%L,%L::uuid[],%L::text[])','X Co','US','scout','{"11111111-1111-1111-1111-111111111111"}','{agent}'), 'invalid_category');
  perform t.su();
  perform t.as_anon();
  perform t.fails('anon cannot call create_company', format('select public.create_company(%L,%L)','X Co','US'), 'permission denied');
  perform t.su();
end $$;

-- 2. privilege escalation attempts -------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; ca uuid := t.id('ca'); cb uuid := t.id('cb');
begin
  perform t.as_user(A);
  perform t.fails('cannot self-verify', format('update public.companies set verification_level = %L where id = %L','advanced_verified', ca), 'permission denied');
  perform t.fails('cannot edit activity_score', format('update public.companies set activity_score = 100 where id = %L', ca), 'permission denied');
  perform t.fails('cannot become admin', format('update public.profiles set is_admin = true where id = %L', A), 'permission denied');
  perform t.fails('cannot write credit ledger', format('insert into public.credit_ledger (company_id, delta, reason) values (%L, 999, %L)', ca, 'admin_adjust'), 'permission denied');
  perform t.fails('cannot insert company directly', format('insert into public.companies (name, slug, country_code) values (%L,%L,%L)','Evil','evil','US'), 'permission denied');
  perform t.fails('cannot add self to other company', format('insert into public.company_members (company_id, user_id) values (%L, %L)', cb, A), 'permission denied');
  perform t.fails('cannot write quotes directly', format('insert into public.quotes (rfq_id, seller_company_id, unit_price_minor, currency) values (%L, %L, 1, %L)', gen_random_uuid(), ca, 'USD'), 'permission denied');
  update public.app_settings set value = '0' where key = 'credits.quote_cost';
  perform t.su();
  if (select value from public.app_settings where key = 'credits.quote_cost') <> '1' then raise exception 'non-admin changed app_settings'; end if;
  raise notice 'ok   non-admin update of app_settings is a no-op';
  perform t.as_user(A);
  -- update of own allowed fields works; other company's silently affects 0 rows
  update public.companies set description = 'new' where id = ca;
  update public.companies set description = 'hacked' where id = cb;
  perform t.su();
  if (select description from public.companies where id = ca) <> 'new' then raise exception 'own update should work'; end if;
  if (select description from public.companies where id = cb) is not null then raise exception 'other company must not be updated'; end if;
  raise notice 'ok   own-company update works, foreign update is a no-op';
end $$;

-- 3. public vs private reads --------------------------------------------------
do $$ begin
  perform t.as_anon();
  perform t.rows('anon can read companies', 'select 1 from public.companies', 3);
  perform t.rows('anon can read categories', 'select 1 from public.categories', 55);
  perform t.fails('anon cannot read contacts', 'select 1 from public.company_contacts', 'permission denied');
  perform t.fails('anon cannot read credit ledger', 'select 1 from public.credit_ledger', 'permission denied');
  perform t.fails('anon cannot read profiles', 'select 1 from public.profiles', 'permission denied');
  perform t.su();
end $$;

-- 4. RFQ -> quote -> accept ---------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        C uuid := 'c0000000-0000-0000-0000-00000000000c'; D uuid := 'd0000000-0000-0000-0000-00000000000d';
        ca uuid := t.id('ca'); cb uuid := t.id('cb'); cc uuid := t.id('cc'); cat uuid := t.id('cat');
        rfq uuid; qa uuid; qc uuid; deal uuid; conv uuid;
begin
  perform t.as_user(B);
  insert into public.rfqs (buyer_company_id, category_id, title, quantity, currency, ship_to_country)
    values (cb, cat, 'Need 5000 snack packs', 5000, 'USD', 'US') returning id into rfq;
  perform t.fails('buyer cannot mark own rfq awarded', format('update public.rfqs set status = %L where id = %L', 'awarded', rfq), 'row-level security|check');
  perform t.fails('cannot create rfq for someone else''s company', format('insert into public.rfqs (buyer_company_id, title, quantity) values (%L, %L, 1)', ca, 'x'), 'row-level security');
  perform t.su();
  insert into t.ids values ('rfq', rfq);

  perform t.as_user(D);
  perform t.fails('user without company cannot quote', format('select public.submit_quote(%L, 100, %L)', rfq, 'USD'), 'company_required');
  perform t.su();

  perform t.as_user(B);
  perform t.fails('buyer cannot quote own rfq', format('select public.submit_quote(%L, 100, %L)', rfq, 'USD'), 'own_rfq');
  perform t.su();

  perform t.as_user(A);
  perform t.rows('seller sees open rfq', 'select 1 from public.rfqs', 1);
  qa := public.submit_quote(rfq, 250, 'usd', 1000, 14, 'FOB Busan');
  perform t.fails('duplicate quote', format('select public.submit_quote(%L, 100, %L)', rfq, 'USD'), 'already_quoted');
  if public.credit_balance(ca) <> 9 then raise exception 'balance should be 9, got %', public.credit_balance(ca); end if;
  perform t.fails('negative price', format('select public.submit_quote(%L, -1, %L)', rfq, 'USD'), 'already_quoted|invalid_input');
  perform t.su();
  insert into t.ids values ('qa', qa);

  perform t.as_user(C);
  qc := public.submit_quote(rfq, 240, 'USD');
  perform t.su();
  insert into t.ids values ('qc', qc);

  -- who sees what before acceptance
  perform t.as_user(A);
  perform t.rows('A sees only own quote', 'select 1 from public.quotes', 1);
  perform t.rows('A cannot see B contacts before accept', format('select 1 from public.company_contacts where company_id = %L', cb), 0);
  perform t.rows('A sees own contacts', format('select 1 from public.company_contacts where company_id = %L', ca), 1);
  perform t.fails('A cannot accept a quote', format('select public.accept_quote(%L)', qa), 'not_allowed');
  perform t.su();
  perform t.as_user(B);
  perform t.rows('B sees both quotes', 'select 1 from public.quotes', 2);
  perform t.rows('B cannot see A contacts before accept', format('select 1 from public.company_contacts where company_id = %L', ca), 0);
  perform t.su();

  perform t.as_user(B);
  deal := public.accept_quote(qa);
  perform t.fails('cannot accept twice', format('select public.accept_quote(%L)', qc), 'rfq_not_open');
  perform t.su();
  insert into t.ids values ('deal', deal);
  if (select status from public.quotes where id = qa) <> 'accepted' then raise exception 'qa accepted'; end if;
  if (select status from public.quotes where id = qc) <> 'rejected' then raise exception 'qc rejected'; end if;
  if (select status from public.rfqs where id = rfq) <> 'awarded' then raise exception 'rfq awarded'; end if;
  select id into conv from public.conversations where deal_id = deal; insert into t.ids values ('conv', conv);

  -- after acceptance
  perform t.as_user(A);
  perform t.rows('A can read B contacts after accept', format('select 1 from public.company_contacts where company_id = %L', cb), 1);
  perform t.su();
  perform t.as_user(B);
  perform t.rows('B can read A contacts after accept', format('select 1 from public.company_contacts where company_id = %L', ca), 1);
  perform t.su();
  perform t.as_user(C);
  perform t.rows('losing seller C cannot read B contacts', format('select 1 from public.company_contacts where company_id = %L', cb), 0);
  perform t.rows('losing seller C cannot read A contacts', format('select 1 from public.company_contacts where company_id = %L', ca), 0);
  perform t.rows('C cannot see A deal', 'select 1 from public.deals', 0);
  perform t.su();
  if (select count(*) from public.notifications where type = 'quote_received') <> 2 then raise exception 'notifications quote_received'; end if;
  if (select count(*) from public.notifications where type in ('quote_accepted','quote_rejected')) <> 2 then raise exception 'notifications accepted/rejected'; end if;
end $$;

-- 5. credits ------------------------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        ca uuid := t.id('ca'); cb uuid := t.id('cb'); cat uuid := t.id('cat'); rfq2 uuid; n int;
begin
  perform t.as_user(B);
  insert into public.rfqs (buyer_company_id, category_id, title, quantity) values (cb, cat, 'Second request', 10) returning id into rfq2;
  perform t.su();
  -- drain A's credits to 0, then quoting must fail and write nothing
  insert into public.credit_ledger (company_id, delta, reason) values (ca, -public.credit_balance(ca), 'admin_adjust');
  perform t.as_user(A);
  perform t.fails('no credits -> no quote', format('select public.submit_quote(%L, 100, %L)', rfq2, 'USD'), 'insufficient_credits');
  perform t.su();
  select count(*) into n from public.quotes where rfq_id = rfq2;
  if n <> 0 then raise exception 'quote must not exist when credits are insufficient'; end if;
  raise notice 'ok   failed quote left no row behind';
  -- cost comes from app_settings
  update public.app_settings set value = '3' where key = 'credits.quote_cost';
  insert into public.credit_ledger (company_id, delta, reason) values (ca, 5, 'admin_adjust');
  perform t.as_user(A);
  perform public.submit_quote(rfq2, 100, 'USD');
  if public.credit_balance(ca) <> 2 then raise exception 'cost 3 from settings: expected balance 2, got %', public.credit_balance(ca); end if;
  perform t.su();
  raise notice 'ok   quote cost read from app_settings (3)';
  update public.app_settings set value = '1' where key = 'credits.quote_cost';
  begin insert into public.credit_ledger (company_id, delta, reason) values (ca, 10, 'signup_bonus'); raise exception 'FAIL duplicate signup bonus allowed';
  exception when unique_violation then raise notice 'ok   second signup bonus rejected'; end;
end $$;

-- 6. chat ---------------------------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        C uuid := 'c0000000-0000-0000-0000-00000000000c';
        ca uuid := t.id('ca'); cb uuid := t.id('cb'); cc uuid := t.id('cc'); conv uuid := t.id('conv');
begin
  perform t.as_user(A);
  insert into public.messages (conversation_id, sender_company_id, body) values (conv, ca, 'Hello');
  perform t.fails('A cannot post as B', format('insert into public.messages (conversation_id, sender_company_id, body) values (%L,%L,%L)', conv, cb, 'spoof'), 'row-level security');
  perform t.fails('messages are immutable', 'update public.messages set body = ''x''', 'permission denied');
  perform t.su();
  perform t.as_user(B); perform t.rows('B reads chat', 'select 1 from public.messages', 1); perform t.su();
  perform t.as_user(C);
  perform t.rows('C cannot read chat', 'select 1 from public.messages', 0);
  perform t.fails('C cannot post', format('insert into public.messages (conversation_id, sender_company_id, body) values (%L,%L,%L)', conv, cc, 'intrude'), 'row-level security');
  perform t.su();
end $$;

-- 7. verification, admin ------------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        ca uuid := t.id('ca'); cb uuid := t.id('cb'); v uuid;
begin
  perform t.as_user(A);
  insert into public.verifications (company_id, requested_level, document_paths) values (ca, 'business_verified', array[ca::text || '/license.pdf']) returning id into v;
  perform t.fails('cannot apply for another company', format('insert into public.verifications (company_id, requested_level) values (%L, %L)', cb, 'business_verified'), 'row-level security');
  perform t.fails('cannot self-approve (column)', format('insert into public.verifications (company_id, requested_level, status) values (%L,%L,%L)', ca, 'advanced_verified', 'approved'), 'permission denied');
  perform t.fails('cannot update verification', format('update public.verifications set status = %L where id = %L', 'approved', v), 'permission denied');
  perform t.fails('non-admin cannot review', format('select public.review_verification(%L, true)', v), 'not_allowed');
  perform t.su();
  perform t.as_user(B); perform t.rows('other company cannot see application', 'select 1 from public.verifications', 0); perform t.su();
  update public.profiles set is_admin = true where id = B;   -- bootstrap admin the way an operator would
  perform t.as_user(B);
  perform public.review_verification(v, true, 'ok');
  perform t.su();
  if (select verification_level from public.companies where id = ca) <> 'business_verified' then raise exception 'level not raised'; end if;
  perform t.as_user(B);
  perform t.fails('already reviewed', format('select public.review_verification(%L, true)', v), 'verification_not_pending');
  update public.app_settings set value = '2' where key = 'credits.quote_cost';
  perform t.su();
  if (select value from public.app_settings where key = 'credits.quote_cost') <> '2' then raise exception 'admin settings write'; end if;
  raise notice 'ok   admin can review verification and edit app_settings';
end $$;

-- 8. storage ------------------------------------------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; ca uuid := t.id('ca'); cb uuid := t.id('cb');
begin
  perform t.as_user(A);
  insert into storage.objects (bucket_id, name) values ('company-logos', ca::text || '/logo.png');
  perform t.fails('cannot upload into another company folder', format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'company-logos', cb::text || '/logo.png'), 'row-level security');
  perform t.fails('cannot upload to a non-uuid folder', format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'company-logos', 'abc/logo.png'), 'row-level security');
  insert into storage.objects (bucket_id, name) values ('verification-docs', ca::text || '/doc.pdf');
  perform t.su();
  perform t.as_anon();
  perform t.rows('anon can list public logos', 'select 1 from storage.objects where bucket_id = ''company-logos''', 1);
  perform t.rows('anon cannot read verification docs', 'select 1 from storage.objects where bucket_id = ''verification-docs''', 0);
  perform t.su();
end $$;

-- 9. products: drafts private, published public ---------------------------------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        ca uuid := t.id('ca'); cb uuid := t.id('cb');
begin
  perform t.as_user(A);
  insert into public.products (company_id, title, status, price_tiers) values
    (ca, 'Draft item', 'draft', '[]'), (ca, 'Live item', 'published', '[{"min_qty":100,"unit_price_minor":250}]');
  perform t.fails('cannot add product to another company', format('insert into public.products (company_id, title) values (%L, %L)', cb, 'x'), 'row-level security');
  perform t.rows('owner sees draft + published', 'select 1 from public.products', 2);
  perform t.su();
  perform t.as_user(B); perform t.rows('other company sees only published', 'select 1 from public.products', 1); perform t.su();
  perform t.as_anon(); perform t.rows('anon sees only published', 'select 1 from public.products', 1); perform t.su();
end $$;

-- 10. reviews: only after completion, only by deal parties, one per side ---------
do $$
declare A uuid := 'a0000000-0000-0000-0000-00000000000a'; B uuid := 'b0000000-0000-0000-0000-00000000000b';
        C uuid := 'c0000000-0000-0000-0000-00000000000c';
        ca uuid := t.id('ca'); cb uuid := t.id('cb'); cc uuid := t.id('cc'); d uuid := t.id('deal');
begin
  perform t.as_user(B);
  perform t.fails('no review while deal is active', format('insert into public.reviews (deal_id, reviewer_company_id, reviewee_company_id, rating) values (%L,%L,%L,5)', d, cb, ca), 'row-level security');
  perform t.su();
  update public.deals set status = 'completed', completed_at = now() where id = d;
  perform t.as_user(B);
  insert into public.reviews (deal_id, reviewer_company_id, reviewee_company_id, rating, comment) values (d, cb, ca, 5, 'Great');
  perform t.fails('one review per side', format('insert into public.reviews (deal_id, reviewer_company_id, reviewee_company_id, rating) values (%L,%L,%L,4)', d, cb, ca), 'duplicate key');
  perform t.fails('rating range', format('insert into public.reviews (deal_id, reviewer_company_id, reviewee_company_id, rating) values (%L,%L,%L,9)', d, cb, ca), 'duplicate key|check');
  perform t.su();
  perform t.as_user(C);
  perform t.fails('outsider cannot review a deal', format('insert into public.reviews (deal_id, reviewer_company_id, reviewee_company_id, rating) values (%L,%L,%L,1)', d, cc, ca), 'row-level security');
  perform t.su();
  perform t.as_anon(); perform t.rows('reviews are public', 'select 1 from public.reviews', 1); perform t.su();
end $$;

-- 5/6  Storage buckets and policies.
-- Path convention: {company_id}/{file}. A company can only touch its own folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('company-logos',     'company-logos',     true,  2097152,  array['image/png', 'image/jpeg', 'image/webp']),
  ('product-images',    'product-images',    true,  5242880,  array['image/png', 'image/jpeg', 'image/webp']),
  ('verification-docs', 'verification-docs', false, 10485760, array['application/pdf', 'image/png', 'image/jpeg'])
on conflict (id) do nothing;

-- First path segment as a uuid, or null when it is not one.
create function public.path_company_id(p_name text)
returns uuid
language plpgsql
immutable
set search_path = ''
as $$
begin
  return split_part(p_name, '/', 1)::uuid;
exception when others then
  return null;
end;
$$;

-- Public buckets: anyone may read; only the owning company writes.
create policy "public read company-logos and product-images" on storage.objects
  for select to anon, authenticated
  using (bucket_id in ('company-logos', 'product-images'));

create policy "members write own public files" on storage.objects
  for insert to authenticated
  with check (
    bucket_id in ('company-logos', 'product-images')
    and public.is_company_member(public.path_company_id(name))
  );

create policy "members update own public files" on storage.objects
  for update to authenticated
  using (
    bucket_id in ('company-logos', 'product-images')
    and public.is_company_member(public.path_company_id(name))
  )
  with check (
    bucket_id in ('company-logos', 'product-images')
    and public.is_company_member(public.path_company_id(name))
  );

create policy "members delete own public files" on storage.objects
  for delete to authenticated
  using (
    bucket_id in ('company-logos', 'product-images')
    and public.is_company_member(public.path_company_id(name))
  );

-- Verification documents: private. Owner company uploads and reads; admins read. Nobody deletes.
create policy "members upload verification docs" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'verification-docs'
    and public.is_company_member(public.path_company_id(name))
  );

create policy "members and admins read verification docs" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'verification-docs'
    and (public.is_company_member(public.path_company_id(name)) or public.is_admin())
  );

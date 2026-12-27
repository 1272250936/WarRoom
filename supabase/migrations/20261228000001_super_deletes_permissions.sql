-- ---------- only the super admin deletes permissions, whatever their status ----------
drop policy "admins delete finished" on public.permissions;
create policy "super admin deletes" on public.permissions for delete to authenticated
  using ((select public.my_role()) = 'super');

-- The same for signed copies. Admins can still add and replace them.
create policy "only super admin deletes signed copies" on storage.objects as restrictive for delete to authenticated
  using (bucket_id <> 'signed-copies' or (select public.my_role()) = 'super');

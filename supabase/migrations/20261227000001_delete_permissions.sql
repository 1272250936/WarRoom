-- ---------- admins can delete a finished permission ----------
-- Only approved and rejected ones. Its signed copy is deleted first, by the app, from the signed-copies bucket.
create policy "admins delete finished" on public.permissions for delete to authenticated
  using ((select public.is_admin()) and status in ('approved', 'rejected'));
grant delete on public.permissions to authenticated;

-- Letters written for it are kept, without the link.
alter table public.documents drop constraint documents_permission_id_fkey,
  add constraint documents_permission_id_fkey foreign key (permission_id) references public.permissions(id) on delete set null;

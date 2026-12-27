-- ---------- only the super admin changes who signs. Admins can still choose from the list ----------
drop policy "admins all" on public.signers;
create policy "admins read" on public.signers for select to authenticated using ((select public.is_admin()));
create policy "super admin adds" on public.signers for insert to authenticated with check ((select public.my_role()) = 'super');
create policy "super admin changes" on public.signers for update to authenticated
  using ((select public.my_role()) = 'super') with check ((select public.my_role()) = 'super');
create policy "super admin deletes" on public.signers for delete to authenticated using ((select public.my_role()) = 'super');

-- ---------- a person can be deleted. Everything they added stays ----------
-- Deleting the login deletes the person in the same step. Only the manage-users function can do it.
alter table public.profiles drop constraint profiles_id_fkey,
  add constraint profiles_id_fkey foreign key (id) references auth.users(id) on delete cascade;
alter table public.transactions drop constraint transactions_created_by_fkey,
  add constraint transactions_created_by_fkey foreign key (created_by) references public.profiles(id) on delete set null;
alter table public.permissions drop constraint permissions_owner_id_fkey,
  add constraint permissions_owner_id_fkey foreign key (owner_id) references public.profiles(id) on delete set null;
alter table public.pr_items drop constraint pr_items_owner_id_fkey,
  add constraint pr_items_owner_id_fkey foreign key (owner_id) references public.profiles(id) on delete set null,
  drop constraint pr_items_created_by_fkey,
  add constraint pr_items_created_by_fkey foreign key (created_by) references public.profiles(id) on delete set null;
alter table public.documents drop constraint documents_created_by_fkey,
  add constraint documents_created_by_fkey foreign key (created_by) references public.profiles(id) on delete set null;

-- ---------- the sponsorship team writes MOUs and proposals. Only the super admin deletes documents ----------
drop policy "admins all" on public.documents;
create policy "admins read"   on public.documents for select to authenticated using ((select public.is_admin()));
create policy "admins add"    on public.documents for insert to authenticated with check ((select public.is_admin()));
create policy "admins change" on public.documents for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "super admin deletes" on public.documents for delete to authenticated using ((select public.my_role()) = 'super');

-- Never a permission letter or an email, and never a link to a permission.
create policy "sponsorship team reads MOUs and proposals" on public.documents for select to authenticated
  using ((select public.my_role()) = 'sponsor' and kind in ('mou','proposal'));
create policy "sponsorship team adds MOUs and proposals" on public.documents for insert to authenticated
  with check ((select public.my_role()) = 'sponsor' and kind in ('mou','proposal') and permission_id is null);
create policy "sponsorship team changes MOUs and proposals" on public.documents for update to authenticated
  using ((select public.my_role()) = 'sponsor' and kind in ('mou','proposal'))
  with check ((select public.my_role()) = 'sponsor' and kind in ('mou','proposal') and permission_id is null);

-- An MOU needs the people who sign and the letterhead. They can only look.
create policy "sponsorship team reads" on public.signers for select to authenticated using ((select public.my_role()) = 'sponsor');
create policy "sponsorship team sees the letterhead" on storage.objects for select to authenticated
  using (bucket_id = 'brand' and (select public.my_role()) = 'sponsor');

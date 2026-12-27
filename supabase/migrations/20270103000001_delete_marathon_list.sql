-- Deletes the whole list from the database: every name, number and answer, also those already given to someone.
create function public.delete_marathon_list() returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_marathon_admin() then raise exception 'Only the marathon admin can do this'; end if;
  delete from public.marathon_contacts where id is not null; -- Supabase refuses a delete without a "where".
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.delete_marathon_list() from public, anon;
grant execute on function public.delete_marathon_list() to authenticated, service_role;

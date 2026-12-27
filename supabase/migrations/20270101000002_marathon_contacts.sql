-- ---------- people to call for the marathon ----------
create table public.marathon_contacts (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,             -- the order of the Excel sheet
  name text not null check (length(name) between 1 and 120),
  phone text not null unique check (phone ~ '^\+[0-9]{8,15}$'),
  result text check (result in ('probable','rejected','registered')),
  assigned_to uuid references public.profiles(id) on delete set null,
  assigned_at timestamptz,
  called_at timestamptz,                               -- the last try
  result_at timestamptz,
  result_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index on public.marathon_contacts (assigned_to);
create index on public.marathon_contacts (seq) where assigned_to is null and result is null;

create function public.is_marathon_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(public.my_role() in ('super','marathon_admin'), false)
$$;

-- Reading: the marathon admin and the super admin see all, a team member only their own.
alter table public.marathon_contacts enable row level security;
create policy "marathon admins read" on public.marathon_contacts for select to authenticated using ((select public.is_marathon_admin()));
create policy "marathon team reads its own" on public.marathon_contacts for select to authenticated
  using ((select public.my_role()) = 'marathon' and assigned_to = (select auth.uid()));
-- Nobody writes to the table directly. Every change goes through the functions below.
revoke all on public.marathon_contacts from anon, authenticated;
grant select on public.marathon_contacts to authenticated;
grant select, insert, update, delete on public.marathon_contacts to service_role;

-- Adds contacts in the order given. Numbers that are already there are left out. Gives back how many were new.
create function public.add_marathon_contacts(contacts jsonb) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_marathon_admin() then raise exception 'Only the marathon admin can do this'; end if;
  if contacts is null or jsonb_typeof(contacts) <> 'array' or jsonb_array_length(contacts) > 1000 then raise exception 'That list cannot be added'; end if;
  insert into public.marathon_contacts (name, phone)
    select left(coalesce(nullif(btrim(t.x->>'name'), ''), 'No name'), 120), t.x->>'phone'
    from jsonb_array_elements(contacts) with ordinality as t(x, i) order by t.i
  on conflict (phone) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Gives the next contacts, in order, to one person. Two admins at the same moment never give the same one.
create function public.give_marathon_contacts(person uuid, amount int) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_marathon_admin() then raise exception 'Only the marathon admin can do this'; end if;
  if amount is null or amount < 1 then raise exception 'Choose how many contacts to give'; end if;
  if not exists (select 1 from public.profiles p where p.id = person and p.active and (p.role in ('marathon','marathon_admin') or p.id = (select auth.uid()))) then
    raise exception 'Choose someone from the marathon team';
  end if;
  with next as (
    select c.id from public.marathon_contacts c where c.assigned_to is null and c.result is null
    order by c.seq limit amount for update skip locked)
  update public.marathon_contacts m set assigned_to = person, assigned_at = now() from next where m.id = next.id;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'No contacts are left to give'; end if;
  return n;
end $$;

-- Takes back what a person has no answer for yet, so it can be given to someone else.
create function public.take_back_marathon_contacts(person uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_marathon_admin() then raise exception 'Only the marathon admin can do this'; end if;
  update public.marathon_contacts set assigned_to = null, assigned_at = null where assigned_to = person and result is null;
  get diagnostics n = row_count;
  return n;
end $$;

-- Deletes contacts that nobody has and that have no answer, such as after a wrong file.
create function public.delete_marathon_contacts() returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_marathon_admin() then raise exception 'Only the marathon admin can do this'; end if;
  delete from public.marathon_contacts where assigned_to is null and result is null;
  get diagnostics n = row_count;
  return n;
end $$;

-- What came of a call. "later" means no answer: it only notes the try.
create function public.marathon_result(contact uuid, answer text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if answer is null or answer not in ('probable','rejected','registered','later') then raise exception 'Choose what came of the call'; end if;
  update public.marathon_contacts c set
    called_at = now(),
    result = case when answer = 'later' then c.result else answer end,
    result_at = case when answer = 'later' then c.result_at else now() end,
    result_by = case when answer = 'later' then c.result_by else (select auth.uid()) end
  where c.id = contact
    and (public.is_marathon_admin() or coalesce(public.my_role() = 'marathon', false) and c.assigned_to = (select auth.uid()));
  if not found then raise exception 'This contact is not with you any more'; end if;
end $$;

revoke execute on function public.is_marathon_admin(), public.add_marathon_contacts(jsonb), public.give_marathon_contacts(uuid, int),
  public.take_back_marathon_contacts(uuid), public.delete_marathon_contacts(), public.marathon_result(uuid, text) from public, anon;
grant execute on function public.is_marathon_admin(), public.add_marathon_contacts(jsonb), public.give_marathon_contacts(uuid, int),
  public.take_back_marathon_contacts(uuid), public.delete_marathon_contacts(), public.marathon_result(uuid, text) to authenticated, service_role;

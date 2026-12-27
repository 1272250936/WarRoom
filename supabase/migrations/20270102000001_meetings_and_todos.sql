-- ---------- meeting pointers and to-do lists, for everyone ----------
-- Personal: only the person who wrote them can see them. Not even the super admin.
create table public.meetings (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 200),
  date date not null default ((now() at time zone 'Asia/Kolkata')::date),
  points text not null default '' check (length(points) <= 20000),   -- one on each line
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.todos (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 500),
  due date,
  done boolean not null default false,
  meeting_id uuid references public.meetings(id) on delete set null,
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index on public.meetings (created_by);
create index on public.todos (created_by);
create index on public.todos (meeting_id);

alter table public.meetings enable row level security;
alter table public.todos enable row level security;
revoke all on public.meetings, public.todos from anon, authenticated;
grant select, insert, update, delete on public.meetings, public.todos to authenticated, service_role;

create policy "only one's own" on public.meetings for all to authenticated
  using ((select public.my_role()) is not null and created_by = (select auth.uid()))
  with check ((select public.my_role()) is not null and created_by = (select auth.uid()));
create policy "only one's own" on public.todos for all to authenticated
  using ((select public.my_role()) is not null and created_by = (select auth.uid()))
  with check ((select public.my_role()) is not null and created_by = (select auth.uid()));

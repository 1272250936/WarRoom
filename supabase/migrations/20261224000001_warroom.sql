-- ---------- types and people ----------
create type public.app_role as enum ('super','admin','sponsor','pr','member');

create table public.profiles (
  id uuid primary key references auth.users(id),
  name text not null,
  email text not null unique,
  role public.app_role not null default 'member',
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index one_super_admin on public.profiles (role) where role = 'super';

-- The caller's role, or null if logged out or switched off
create function public.my_role() returns public.app_role
language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = (select auth.uid()) and active
$$;
create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(public.my_role() in ('super','admin'), false)
$$;

-- ---------- tables ----------
create table public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  year int not null,
  when_text text not null default '',
  budget numeric(12,2) not null default 0 check (budget >= 0),
  archived boolean not null default false
);

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id),
  type text not null check (type in ('in','out')),
  amount numeric(12,2) not null check (amount > 0),
  note text not null,
  date date not null default current_date,
  bill_path text,
  created_by uuid default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.permissions (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id),
  title text not null,
  authority text not null,
  status text not null default 'toget' check (status in ('toget','pending','approved','rejected')),
  due date not null,
  owner_id uuid references public.profiles(id),
  signed_path text,
  created_at timestamptz not null default now()
);

create table public.sponsors (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  status text not null default 'toapproach' check (status in ('toapproach','approached','confirmed','declined')),
  contact text not null default '',
  email text not null default '',
  phone text not null default '',
  year int not null,
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table public.deliverables (
  id uuid primary key default gen_random_uuid(),
  grp text not null check (grp in ('Social media','Branding','On ground','Extras')),
  type text not null check (type in ('Reel','Post','Story','Shout-out','Banner','Other')),
  name text not null unique,
  active boolean not null default true
);

create table public.pr_items (
  id uuid primary key default gen_random_uuid(),
  sponsor_id uuid not null references public.sponsors(id),
  name text not null,
  type text not null check (type in ('Reel','Post','Story','Shout-out','Banner','Other')),
  details text not null default '',
  owner_id uuid references public.profiles(id),
  due date not null,
  status text not null default 'todo' check (status in ('todo','doing','done')),
  post_link text check (post_link is null or post_link ~* '^https?://'),
  created_by uuid default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.signers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  title text not null,
  org text not null,
  active boolean not null default true
);

create table public.documents (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('letter','mou','proposal','email')),
  title text not null,
  blocks jsonb not null default '[]',
  signatures jsonb not null default '[]',
  final boolean not null default false,
  permission_id uuid references public.permissions(id),
  sponsor_id uuid references public.sponsors(id),
  created_by uuid default auth.uid() references public.profiles(id),
  updated_at timestamptz not null default now()
);

create index on public.transactions (event_id, date desc);
create index on public.permissions (status, due);
create index on public.pr_items (sponsor_id);
create index on public.pr_items (status, due);

-- ---------- PR work: who may change what ----------
create function public.guard_pr_item() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r public.app_role := public.my_role();
begin
  if tg_op = 'INSERT' then
    if r = 'sponsor' and (new.status <> 'todo' or new.post_link is not null) then
      raise exception 'New PR work starts as to do';
    end if;
    return new;
  end if;
  if r = 'sponsor' and (new.status, new.post_link) is distinct from (old.status, old.post_link) then
    raise exception 'Only the PR team and admins can update this';
  end if;
  if r = 'pr' and (new.id, new.sponsor_id, new.name, new.type, new.details, new.owner_id, new.due, new.created_by, new.created_at)
     is distinct from (old.id, old.sponsor_id, old.name, old.type, old.details, old.owner_id, old.due, old.created_by, old.created_at) then
    raise exception 'The PR team can change only the status and the link';
  end if;
  return new;
end $$;
create trigger guard_pr_item before insert or update on public.pr_items
  for each row execute function public.guard_pr_item();

-- ---------- safe windows onto private tables ----------
-- Balances without entries, for team members and admins
create function public.event_balances()
returns table (id uuid, name text, year int, when_text text, archived boolean, balance numeric)
language sql stable security definer set search_path = '' as $$
  select e.id, e.name, e.year, e.when_text, e.archived,
         coalesce(sum(case when t.type = 'in' then t.amount else -t.amount end), 0)
  from public.events e left join public.transactions t on t.event_id = e.id
  where public.my_role() in ('super','admin','member')
  group by e.id
$$;
-- Brand names without contacts, for the PR team
create function public.sponsor_names()
returns table (id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select s.id, s.name from public.sponsors s
  where public.my_role() in ('super','admin','sponsor','pr')
$$;

-- ---------- row level security ----------
alter table public.profiles     enable row level security;
alter table public.events       enable row level security;
alter table public.transactions enable row level security;
alter table public.permissions  enable row level security;
alter table public.sponsors     enable row level security;
alter table public.deliverables enable row level security;
alter table public.pr_items     enable row level security;
alter table public.signers      enable row level security;
alter table public.documents    enable row level security;

-- People are changed only by the manage-users function.
-- Others read id and name through people(), never emails.
create policy "own profile, or admins read all" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));
create function public.people()
returns table (id uuid, name text, role public.app_role, active boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.role, p.active from public.profiles p where public.my_role() is not null
$$;

create policy "admins read"   on public.events for select to authenticated using ((select public.is_admin()));
create policy "admins add"    on public.events for insert to authenticated with check ((select public.is_admin()));
create policy "admins change" on public.events for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "admins read"   on public.transactions for select to authenticated using ((select public.is_admin()));
create policy "admins add"    on public.transactions for insert to authenticated with check ((select public.is_admin()));
create policy "admins change" on public.transactions for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "admins and members read" on public.permissions for select to authenticated
  using ((select public.my_role()) in ('super','admin','member'));
create policy "admins add"    on public.permissions for insert to authenticated with check ((select public.is_admin()));
create policy "admins change" on public.permissions for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "sponsor side reads"   on public.sponsors for select to authenticated using ((select public.my_role()) in ('super','admin','sponsor'));
create policy "sponsor side adds"    on public.sponsors for insert to authenticated with check ((select public.my_role()) in ('super','admin','sponsor'));
create policy "sponsor side changes" on public.sponsors for update to authenticated
  using ((select public.my_role()) in ('super','admin','sponsor')) with check ((select public.my_role()) in ('super','admin','sponsor'));

create policy "sponsor side reads" on public.deliverables for select to authenticated using ((select public.my_role()) in ('super','admin','sponsor'));
create policy "sponsor side adds"  on public.deliverables for insert to authenticated with check ((select public.my_role()) in ('super','admin','sponsor'));
create policy "admins change"      on public.deliverables for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "pr and sponsor side read" on public.pr_items for select to authenticated using ((select public.my_role()) in ('super','admin','sponsor','pr'));
create policy "sponsor side adds"        on public.pr_items for insert to authenticated with check ((select public.my_role()) in ('super','admin','sponsor'));
create policy "pr and sponsor side change" on public.pr_items for update to authenticated
  using ((select public.my_role()) in ('super','admin','sponsor','pr')) with check ((select public.my_role()) in ('super','admin','sponsor','pr'));

create policy "admins all" on public.signers   for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "admins all" on public.documents for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

-- ---------- grants: nothing for logged-out visitors, no deletes on records ----------
revoke all on all tables in schema public from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update on public.events, public.transactions, public.permissions, public.sponsors,
  public.deliverables, public.pr_items to authenticated;
grant select, insert, update, delete on public.signers, public.documents to authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on function public.my_role(), public.is_admin(), public.event_balances(),
  public.sponsor_names(), public.people() to authenticated;
grant select, insert, update, delete on all tables in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- ---------- private files ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('bills','bills',false,5242880,array['image/jpeg','image/png','image/webp','application/pdf']),
  ('signed-copies','signed-copies',false,5242880,array['image/jpeg','image/png','image/webp','application/pdf']),
  ('brand','brand',false,5242880,array['image/jpeg','image/png','image/webp']);
create policy "admins manage files" on storage.objects for all to authenticated
  using (bucket_id in ('bills','signed-copies','brand') and (select public.is_admin()))
  with check (bucket_id in ('bills','signed-copies','brand') and (select public.is_admin()));
create policy "members see signed copies" on storage.objects for select to authenticated
  using (bucket_id = 'signed-copies' and (select public.my_role()) = 'member');

-- ---------- starting data ----------
insert into public.events (name, year, when_text) values
  ('Pune eliminations', 2027, ''),
  ('Run for Peace Marathon', 2027, '24 January 2027'),
  ('Aarohan fest', 2027, 'Second week of February 2027'),
  ('Sports week', 2027, '');
insert into public.signers (name, title, org) values
  ('Tejas Kawde', 'Student Coordinator', 'Aarohan'),
  ('Pritam Bonde', 'Student Coordinator', 'Aarohan'),
  ('Dr. Sachin Gadekar', 'Faculty Coordinator', 'Aarohan'),
  ('Dr. Hitesh Joshi', 'Director of Student Affairs', 'MIT-WPU');
insert into public.deliverables (grp, type, name) values
  ('Social media','Post','Instagram post'),
  ('Social media','Reel','Instagram reel'),
  ('Social media','Story','Instagram story'),
  ('Social media','Shout-out','Online shout-out'),
  ('Social media','Reel','Aftermovie feature'),
  ('Social media','Other','WhatsApp groups'),
  ('Social media','Other','SMS and mailers'),
  ('Branding','Banner','Banners'),
  ('Branding','Banner','Posters'),
  ('Branding','Banner','Backdrops'),
  ('Branding','Banner','Marathon bibs'),
  ('Branding','Banner','Brand wall logo'),
  ('Branding','Banner','LED screen logo'),
  ('Branding','Banner','Standee'),
  ('Branding','Banner','Hoarding logo'),
  ('Branding','Banner','Brochure logo'),
  ('Branding','Banner','Certificate logo'),
  ('Branding','Banner','Event pass logo'),
  ('Branding','Other','Website logo and link'),
  ('On ground','Other','Kiosk at the fest'),
  ('On ground','Other','Kiosk at the marathon'),
  ('On ground','Other','Brand experience zone'),
  ('On ground','Shout-out','Stage shout-out'),
  ('On ground','Other','Brand promotion slot'),
  ('On ground','Reel','Video ad on LED screen'),
  ('On ground','Other','Flyers and coupons'),
  ('On ground','Post','Model photographs'),
  ('Extras','Other','VIP passes'),
  ('Extras','Other','Raw media files'),
  ('Extras','Other','Media partner coverage'),
  ('Extras','Other','Seminar or webinar');

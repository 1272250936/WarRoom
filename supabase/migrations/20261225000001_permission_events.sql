-- ---------- one permission can be for several events ----------
alter table public.permissions add column event_ids uuid[];
update public.permissions set event_ids = array[event_id];
alter table public.permissions alter column event_ids set not null, drop column event_id;

-- Lists cannot have a foreign key, so this checks them. Events are never deleted, only archived.
create function public.check_permission_events() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.event_ids := array(select e.id from public.events e where e.id = any(new.event_ids) order by e.name);
  if cardinality(new.event_ids) = 0 then
    raise exception 'Choose at least one event';
  end if;
  return new;
end $$;
revoke execute on function public.check_permission_events() from public, anon, authenticated;
create trigger check_permission_events before insert or update of event_ids on public.permissions
  for each row execute function public.check_permission_events();

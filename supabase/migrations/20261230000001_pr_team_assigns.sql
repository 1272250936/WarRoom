-- ---------- the PR team can also choose who does each piece of work ----------
create or replace function public.guard_pr_item() returns trigger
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
  if r = 'pr' then
    if (new.id, new.sponsor_id, new.name, new.type, new.details, new.due, new.created_by, new.created_at)
       is distinct from (old.id, old.sponsor_id, old.name, old.type, old.details, old.due, old.created_by, old.created_at) then
      raise exception 'The PR team can change only the status, the link and who does it';
    end if;
    if new.owner_id is distinct from old.owner_id and new.owner_id is not null and not exists (
      select 1 from public.profiles p where p.id = new.owner_id and p.active and p.role in ('pr','admin','super')) then
      raise exception 'Choose someone from the PR team';
    end if;
  end if;
  return new;
end $$;

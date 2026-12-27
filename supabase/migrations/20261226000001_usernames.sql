-- People log in with a username. Supabase needs an address, so username@warroom.invalid stands in for one:
-- it is made by the app, never shown, and can never receive mail.
alter table public.profiles rename column email to username;
update public.profiles set username = lower(regexp_replace(split_part(username, '@', 1), '[^A-Za-z0-9._-]', '', 'g'));
alter table public.profiles add constraint username_form check (username ~ '^[a-z0-9][a-z0-9._-]{2,29}$');

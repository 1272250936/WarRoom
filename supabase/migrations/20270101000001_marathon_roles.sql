-- New roles must be saved before the next file can use them.
alter type public.app_role add value if not exists 'marathon_admin';
alter type public.app_role add value if not exists 'marathon';

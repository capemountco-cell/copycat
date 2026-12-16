-- Daily request counter for the copycat-ai edge function (one row per device per day).
create table if not exists public.copycat_ai_usage (
  device_id text not null references public.copycat_accounts(device_id) on delete cascade,
  day date not null default current_date,
  count integer not null default 0,
  primary key (device_id, day)
);
alter table public.copycat_ai_usage enable row level security;

-- Atomically counts one request; returns false once the device has used its daily limit.
create or replace function public.copycat_ai_take(p_device text, p_limit integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  insert into public.copycat_ai_usage as u (device_id, day, count)
  values (p_device, current_date, 1)
  on conflict (device_id, day) do update set count = u.count + 1
  returning count into n;
  return n <= p_limit;
end;
$$;
revoke all on function public.copycat_ai_take(text, integer) from public, anon, authenticated;

-- copycat: cloud backup and sync for the Copycat iOS app.
-- device_id is a random per-install id, not a person; secret_hash is SHA-256 of the device secret.
-- Service role only, via the copycat-sync edge function; no client policies.
create table if not exists public.copycat_accounts (
  device_id text primary key,
  secret_hash text not null,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create table if not exists public.copycat_items (
  device_id text not null references public.copycat_accounts(device_id) on delete cascade,
  id uuid not null,
  kind text not null check (kind in ('clip', 'category')),
  payload jsonb not null,
  updated_at timestamptz not null,
  deleted boolean not null default false,
  synced_at timestamptz not null default now(),
  primary key (device_id, id)
);

create index if not exists copycat_items_device_synced on public.copycat_items (device_id, synced_at);

alter table public.copycat_accounts enable row level security;
alter table public.copycat_items enable row level security;

comment on table public.copycat_accounts is 'copycat: one row per install of the Copycat iOS app (recoverable with its recovery code). device_id is a random per-install id, not a person; secret_hash is SHA-256 of the device secret. Service role only, via the copycat-sync edge function; no client policies.';
comment on table public.copycat_items is 'copycat: clips and categories backed up from the Copycat iOS app (text, links, notes; images stay on the device). Service role only, via copycat-sync; no client policies.';

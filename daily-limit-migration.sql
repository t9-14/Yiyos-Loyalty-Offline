-- Upgrade existing Yiyos Loyalty project only; no table or record changes.
create or replace function public.loyalty_sync(p_secret text,p_state jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare previous jsonb; updated timestamptz; expected_hash bytea;
begin
 if coalesce(p_secret,'') !~ '^[a-f0-9]{64}$' then return '{"status":"unauthorized"}'::jsonb;end if;
 -- Lock the singleton admin row to serialize all uploads, including the first.
 select secret_hash into expected_hash from public.loyalty_admin where singleton for update;
 if expected_hash is null or expected_hash<>sha256(convert_to(p_secret,'UTF8')) then return '{"status":"unauthorized"}'::jsonb;end if;
 if not public.loyalty_valid(p_state) then return '{"status":"invalid"}'::jsonb;end if;
 select state,synced_at into previous,updated from public.loyalty_mirror where singleton;
 if previous is not null then
  if jsonb_array_length(previous->'cards')>jsonb_array_length(p_state->'cards') or jsonb_array_length(previous->'events')>jsonb_array_length(p_state->'events') or exists(select from jsonb_array_elements(previous->'cards') with ordinality as a(v,i) where v is distinct from p_state->'cards'->((i-1)::integer)) or exists(select from jsonb_array_elements(previous->'events') with ordinality as a(v,i) where v is distinct from p_state->'events'->((i-1)::integer)) then return '{"status":"conflict"}'::jsonb;end if;
  if previous=p_state then return jsonb_build_object('status','ok','synced_at',updated);end if;
 end if;
 -- Historical, already-synced awards are preserved. New events cannot repeat a
 -- card's Philippine calendar day, even if the earlier award has been redeemed.
 if exists (
   select 1 from jsonb_array_elements(p_state->'events') with ordinality as a(v,i)
   where v->>'type'='award'
   group by v->>'cardId', timezone('Asia/Manila',(v->>'at')::timestamptz)::date
   having count(*)>1 and max(i)>coalesce(jsonb_array_length(previous->'events'),0)
 ) then return '{"status":"daily_limit"}'::jsonb;end if;
 insert into public.loyalty_mirror(singleton,state,synced_at) values(true,p_state,clock_timestamp()) on conflict(singleton) do update set state=excluded.state,synced_at=excluded.synced_at returning synced_at into updated;
 return jsonb_build_object('status','ok','synced_at',updated);
end;$$;

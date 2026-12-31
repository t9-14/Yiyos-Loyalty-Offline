-- Run ONLY in a separate loyalty project. No customer contact information or POS data.
create table public.loyalty_admin(singleton boolean primary key default true check(singleton), secret_hash bytea not null check(octet_length(secret_hash)=32));
create table public.loyalty_mirror(singleton boolean primary key default true check(singleton), state jsonb not null, synced_at timestamptz not null default now());
alter table public.loyalty_admin enable row level security;
alter table public.loyalty_mirror enable row level security;
revoke all on public.loyalty_admin, public.loyalty_mirror from public,anon,authenticated;

create function public.loyalty_valid(s jsonb) returns boolean
language plpgsql immutable set search_path=pg_catalog as $$
declare c jsonb; e jsonb; cfg jsonb; id text; tok text; ord text; n integer; t integer; balances jsonb:='{}'; tokens jsonb:='{}'; orders jsonb:='{}';
begin
 if s is null or octet_length(s::text)>3000000 or jsonb_typeof(s) is distinct from 'object' or not (s ?& array['version','settings','cards','events']) or (select count(*) from jsonb_object_keys(s))<>4 or s->'version' is distinct from '2'::jsonb or jsonb_typeof(s->'cards') is distinct from 'array' or jsonb_typeof(s->'events') is distinct from 'array' then return false; end if;
 cfg:=s->'settings';
 if jsonb_typeof(cfg) is distinct from 'object' or not(cfg ?& array['target','label']) or (select count(*) from jsonb_object_keys(cfg))<>2 then return false; end if;
 if cfg->'target' is distinct from 'null'::jsonb then
  if jsonb_typeof(cfg->'target') is distinct from 'number' or coalesce(cfg->>'target','') !~ '^[1-9][0-9]?$' or jsonb_typeof(cfg->'label') is distinct from 'string' or length(cfg->>'label') not between 1 and 80 or cfg->>'label'<>btrim(cfg->>'label') or cfg->>'label' ~ '[[:cntrl:]]' then return false; end if;
 elsif cfg->'label' is distinct from '""'::jsonb then return false; end if;
 for c in select value from jsonb_array_elements(s->'cards') loop
  id:=c->>'id';tok:=c->>'token';
  if jsonb_typeof(c) is distinct from 'object' or not(c ?& array['id','token','at']) or (select count(*) from jsonb_object_keys(c))<>3 or jsonb_typeof(c->'id') is distinct from 'string' or coalesce(id,'') !~ '^[0-9A-F]{12}$' or jsonb_typeof(c->'token') is distinct from 'string' or coalesce(tok,'') !~ '^[a-f0-9]{32}$' or balances ? id or tokens ? tok or coalesce(c->>'at','') !~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$' then return false; end if;
  perform (c->>'at')::timestamptz;
  balances:=jsonb_set(balances,array[id],'0'::jsonb);tokens:=jsonb_set(tokens,array[tok],'true'::jsonb);
 end loop;
 for e in select value from jsonb_array_elements(s->'events') loop
  id:=e->>'cardId';if jsonb_typeof(e) is distinct from 'object' or coalesce(id,'') !~ '^[0-9A-F]{12}$' or not(balances ? id) or coalesce(e->>'at','') !~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$' then return false; end if;
  perform (e->>'at')::timestamptz;n:=(balances->>id)::integer;
  if e->>'type'='award' then
   ord:=e->>'order';if not(e ?& array['type','cardId','order','at']) or (select count(*) from jsonb_object_keys(e))<>4 or jsonb_typeof(e->'order') is distinct from 'string' or coalesce(ord,'') !~ '^[1-9][0-9]{0,11}$' or orders ? ord then return false; end if;
   orders:=jsonb_set(orders,array[ord],'true'::jsonb);n:=n+1;
  elsif e->>'type'='redeem' then
   if not(e ?& array['type','cardId','target','label','at']) or (select count(*) from jsonb_object_keys(e))<>5 or jsonb_typeof(e->'target') is distinct from 'number' or coalesce(e->>'target','') !~ '^[1-9][0-9]?$' or jsonb_typeof(e->'label') is distinct from 'string' or length(e->>'label') not between 1 and 80 or e->>'label'<>btrim(e->>'label') or e->>'label' ~ '[[:cntrl:]]' then return false;end if;
   t:=(e->>'target')::integer;if n<t then return false;end if;n:=n-t;
  else return false; end if;
  balances:=jsonb_set(balances,array[id],to_jsonb(n));
 end loop;
 return true;
exception when others then return false;
end;$$;
revoke all on function public.loyalty_valid(jsonb) from public,anon,authenticated;

create function public.loyalty_sync(p_secret text,p_state jsonb) returns jsonb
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
revoke all on function public.loyalty_sync(text,jsonb) from public,anon,authenticated;
grant execute on function public.loyalty_sync(text,jsonb) to anon,authenticated;

create function public.loyalty_card(p_token text) returns jsonb
language plpgsql security definer stable set search_path=pg_catalog as $$
declare s jsonb; stamp_time timestamptz; id text; amount bigint;
begin
 if coalesce(p_token,'') !~ '^[a-f0-9]{32}$' then return null;end if;
 select state,synced_at into s,stamp_time from public.loyalty_mirror where singleton;
 if s is null then return null;end if;
 select c->>'id' into id from jsonb_array_elements(s->'cards') as c where c->>'token'=p_token;
 if id is null then return null;end if;
 select coalesce(sum(case when e->>'type'='award' then 1 else -((e->>'target')::int) end),0) into amount from jsonb_array_elements(s->'events') as e where e->>'cardId'=id;
 return jsonb_build_object('card_id',id,'stamps',amount,'target',s->'settings'->'target','label',s->'settings'->'label','synced_at',stamp_time);
end;$$;
revoke all on function public.loyalty_card(text) from public,anon,authenticated;
grant execute on function public.loyalty_card(text) to anon,authenticated;
-- Owner only: provision one random lowercase 64-hex secret, using a private SQL session.
-- insert into public.loyalty_admin(singleton,secret_hash) values(true,sha256(convert_to('<PRIVATE_DEVICE_SECRET>','UTF8')));

-- 山腳加油團的共享留言。整份貼到 Supabase 的 SQL Editor 執行一次。
-- 訪客只能透過下面三個函式讀取、留言、按愛心，不能直接改資料表。
-- 要刪除不當留言：Supabase 後台 Table Editor → cheers → 選取該列 → Delete。

create table if not exists public.cheers (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('hiker','dog','bunny','bear','penguin')),
  color text not null check (color in ('mustard','berry','orange','grass','lake','sky','lavender','latte','snow')),
  acc text not null check (acc in ('beanie','scarf','shades','bow','muffs','flag')),
  face text not null check (face in ('happy','laugh','wink','fired')),
  name text not null check (char_length(name) between 1 and 12),
  text text not null check (char_length(text) between 1 and 100),
  at timestamptz not null default now()
);
create table if not exists public.cheer_hearts (
  cheer_id bigint not null references public.cheers(id) on delete cascade,
  who text not null check (who ~ '^[0-9a-f]{32}$'),
  primary key (cheer_id, who)
);
-- 防洗版用，只存雜湊後的來源，一天後清除
create table if not exists public.cheer_throttle (src text not null, at timestamptz not null default now());
create index if not exists cheer_throttle_at on public.cheer_throttle (at);

alter table public.cheers enable row level security;
alter table public.cheer_hearts enable row level security;
alter table public.cheer_throttle enable row level security;
revoke all on public.cheers, public.cheer_hearts, public.cheer_throttle from anon, authenticated;

create or replace function public.list_cheers(n int default 200) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object('total', (select count(*) from public.cheers), 'items', coalesce((
    select json_agg(json_build_object('id', c.id, 'kind', c.kind, 'color', c.color, 'acc', c.acc, 'face', c.face, 'name', c.name, 'text', c.text,
      'at', (extract(epoch from c.at) * 1000)::bigint, 'hearts', (select count(*) from public.cheer_hearts h where h.cheer_id = c.id)) order by c.id)
    from (select * from public.cheers order by id desc limit least(greatest(n, 1), 200)) c), '[]'::json));
$$;

-- 每個來源：每分鐘最多 3 則、每天最多 40 則；全站每分鐘最多 60 則
create or replace function public.add_cheer(p_kind text, p_color text, p_acc text, p_face text, p_name text, p_text text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare h json := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::json; s text; new_id bigint;
begin
  s := md5('climb' || coalesce(h->>'cf-connecting-ip', split_part(h->>'x-forwarded-for', ',', 1), ''));
  perform pg_advisory_xact_lock(6488);
  delete from public.cheer_throttle where at < now() - interval '1 day';
  if (select count(*) from public.cheer_throttle where src = s and at > now() - interval '1 minute') >= 3
    or (select count(*) from public.cheer_throttle where src = s) >= 40
    or (select count(*) from public.cheer_throttle where at > now() - interval '1 minute') >= 60 then
    raise exception 'slow down';
  end if;
  insert into public.cheer_throttle (src) values (s);
  insert into public.cheers (kind, color, acc, face, name, text) values (p_kind, p_color, p_acc, p_face, btrim(p_name), btrim(p_text)) returning id into new_id;
  return new_id;
end $$;

create or replace function public.set_heart(cheer bigint, who text, liked boolean) returns int
language plpgsql security definer set search_path = '' as $$
begin
  if liked then insert into public.cheer_hearts (cheer_id, who) values (cheer, set_heart.who) on conflict do nothing;
  else delete from public.cheer_hearts x where x.cheer_id = cheer and x.who = set_heart.who; end if;
  return (select count(*) from public.cheer_hearts x where x.cheer_id = cheer);
end $$;

revoke all on function public.list_cheers(int), public.add_cheer(text,text,text,text,text,text), public.set_heart(bigint,text,boolean) from public;
grant execute on function public.list_cheers(int), public.add_cheer(text,text,text,text,text,text), public.set_heart(bigint,text,boolean) to anon, authenticated;

-- ===== 便條紙 =====
-- 要刪除不當塗鴉：Table Editor → notes → 用網站上顯示的編號（id）找到該列 → Delete。
create table if not exists public.notes (
  id bigint generated always as identity primary key,
  name text not null check (char_length(name) between 1 and 12),
  text text not null default '' check (char_length(text) <= 40),
  paper text not null check (paper in ('yellow','pink','blue','green','orange','white')),
  strokes jsonb not null check (jsonb_typeof(strokes) = 'array' and jsonb_array_length(strokes) <= 80 and length(strokes::text) <= 20000),
  spot real[] not null check (cardinality(spot) = 6 and -3 <= all (spot) and 3 >= all (spot)),
  at timestamptz not null default now(),
  check (text <> '' or jsonb_array_length(strokes) > 0)
);
alter table public.notes enable row level security;
revoke all on public.notes from anon, authenticated;

-- 只傳回還沒拿過的便條紙，加上目前仍存在的編號（讓已刪除的從畫面消失）
create or replace function public.list_notes(after bigint default 0) returns json
language sql stable security definer set search_path = '' as $$
  with n as (select * from public.notes order by id desc limit 100)
  select json_build_object('total', (select count(*) from public.notes), 'ids', coalesce((select json_agg(id order by id) from n), '[]'::json),
    'items', coalesce((select json_agg(json_build_object('id', id, 'name', name, 'text', text, 'paper', paper, 'strokes', strokes, 'spot', spot, 'at', (extract(epoch from at) * 1000)::bigint) order by id) from n where id > after), '[]'::json));
$$;

create or replace function public.add_note(p_name text, p_text text, p_paper text, p_strokes jsonb, p_spot real[]) returns bigint
language plpgsql security definer set search_path = '' as $$
declare h json := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::json; s text; new_id bigint;
begin
  s := md5('climb' || coalesce(h->>'cf-connecting-ip', split_part(h->>'x-forwarded-for', ',', 1), ''));
  perform pg_advisory_xact_lock(6488);
  delete from public.cheer_throttle where at < now() - interval '1 day';
  if (select count(*) from public.cheer_throttle where src = s and at > now() - interval '1 minute') >= 3
    or (select count(*) from public.cheer_throttle where src = s) >= 40
    or (select count(*) from public.cheer_throttle where at > now() - interval '1 minute') >= 60 then
    raise exception 'slow down';
  end if;
  insert into public.cheer_throttle (src) values (s);
  insert into public.notes (name, text, paper, strokes, spot) values (btrim(p_name), btrim(p_text), p_paper, p_strokes, p_spot) returning id into new_id;
  return new_id;
end $$;

revoke all on function public.list_notes(bigint), public.add_note(text,text,text,jsonb,real[]) from public;
grant execute on function public.list_notes(bigint), public.add_note(text,text,text,jsonb,real[]) to anon, authenticated;

-- ===== 阿德專用：手動調整股價 =====
-- 設定或更換密碼：在 SQL Editor 執行 select public.set_owner_password('你的密碼');（至少 10 個字）
create table if not exists public.owner_secret (id int primary key default 1 check (id = 1), hash text not null);
create table if not exists public.owner_tries (src text not null, at timestamptz not null default now());
create table if not exists public.manual_price (id int primary key default 1 check (id = 1), price numeric not null check (price > 0 and price <= 1000000), date date not null, at timestamptz not null default now());
alter table public.owner_secret enable row level security;
alter table public.owner_tries enable row level security;
alter table public.manual_price enable row level security;
revoke all on public.owner_secret, public.owner_tries, public.manual_price from anon, authenticated;

create or replace function public.set_owner_password(p text) returns text
language plpgsql security definer set search_path = '' as $$
begin
  if char_length(p) < 10 or octet_length(p) > 72 then raise exception '密碼至少 10 個字，最多 72 位元組'; end if;
  insert into public.owner_secret (id, hash) values (1, extensions.crypt(p, extensions.gen_salt('bf', 10))) on conflict (id) do update set hash = excluded.hash;
  delete from public.owner_tries; return '密碼已設定';
end $$;

-- 回傳結果而不丟出錯誤，失敗紀錄才會留下
create or replace function public.owner_login(p_pass text) returns json
language plpgsql security definer set search_path = '' as $$
declare h json := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::json; s text; k text;
begin
  select hash into k from public.owner_secret where id = 1;
  if k is null then return json_build_object('ok', false, 'why', 'unset'); end if;
  s := md5('climb' || coalesce(h->>'cf-connecting-ip', split_part(h->>'x-forwarded-for', ',', 1), ''));
  perform pg_advisory_xact_lock(6489);
  delete from public.owner_tries where at < now() - interval '15 minutes';
  if (select count(*) from public.owner_tries where src = s) >= 5 or (select count(*) from public.owner_tries) >= 100 then return json_build_object('ok', false, 'why', 'locked'); end if;
  if octet_length(coalesce(p_pass, '')) between 1 and 72 and extensions.crypt(p_pass, k) = k then return json_build_object('ok', true); end if;
  insert into public.owner_tries (src) values (s);
  return json_build_object('ok', false, 'why', 'wrong');
end $$;

create or replace function public.set_manual(p_pass text, p_price numeric, p_date date) returns json
language plpgsql security definer set search_path = '' as $$
declare r json := public.owner_login(p_pass);
begin
  if not (r->>'ok')::boolean then return r; end if;
  if p_price is null then delete from public.manual_price where id = 1; return r; end if;
  if p_date is null or p_date > current_date + 1 then return json_build_object('ok', false, 'why', 'date'); end if;
  insert into public.manual_price (id, price, date) values (1, p_price, p_date) on conflict (id) do update set price = excluded.price, date = excluded.date, at = now();
  return r;
end $$;

create or replace function public.get_manual() returns json
language sql stable security definer set search_path = '' as $$ select json_build_object('price', price, 'date', date) from public.manual_price where id = 1 $$;

-- ===== 看更早的紀錄 =====
create or replace function public.older_notes(before bigint) returns json
language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(json_build_object('id', id, 'name', name, 'text', text, 'paper', paper, 'strokes', strokes, 'spot', spot, 'at', (extract(epoch from at) * 1000)::bigint) order by id), '[]'::json)
  from (select * from public.notes where id < before order by id desc limit 60) n $$;

create or replace function public.older_cheers(before bigint) returns json
language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(json_build_object('id', c.id, 'kind', c.kind, 'color', c.color, 'acc', c.acc, 'face', c.face, 'name', c.name, 'text', c.text,
    'at', (extract(epoch from c.at) * 1000)::bigint, 'hearts', (select count(*) from public.cheer_hearts h where h.cheer_id = c.id)) order by c.id), '[]'::json)
  from (select * from public.cheers where id < before order by id desc limit 100) c $$;

revoke all on function public.set_owner_password(text) from public, anon, authenticated;
revoke all on function public.owner_login(text), public.set_manual(text, numeric, date), public.get_manual(), public.older_notes(bigint), public.older_cheers(bigint) from public;
grant execute on function public.owner_login(text), public.set_manual(text, numeric, date), public.get_manual(), public.older_notes(bigint), public.older_cheers(bigint) to anon, authenticated;

-- Apply once after 001_core.sql. Server-authoritative online economy and turn rules.
begin;
alter table public.kroziq_matches add column mode text not null default 'quick' check(mode in ('quick','daily'));
alter table kroziq_private.turns add column remaining jsonb;
create table kroziq_private.accounts (
 user_id uuid primary key references auth.users(id) on delete cascade,
 nickname text not null default 'Гравець', avatar int not null default 0 check(avatar between 0 and 3),
 coins bigint not null default 200 check(coins>=0),
 fields int not null default 5 check(fields between 0 and 5),
 extra_fields int not null default 0 check(extra_fields>=0),
 next_field_at timestamptz, unlimited_until timestamptz,
 stock jsonb not null default '{"hint":0,"time":0,"replace":0,"super":0}',
 games int not null default 0, wins int not null default 0, draws int not null default 0,
 xp bigint not null default 0 check(xp>=0)
);
create table kroziq_private.economy_requests (
 user_id uuid not null references auth.users(id) on delete cascade,
 request_id uuid not null, item text not null, quantity int not null, result jsonb not null,
 primary key(user_id,request_id)
);
create table kroziq_private.match_rewards (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 user_id uuid not null references auth.users(id), coins int not null, field_spent int not null,
 primary key(match_id,user_id)
);
create index kroziq_matches_p1_idx on public.kroziq_matches(p1,status);
create index kroziq_matches_p2_idx on public.kroziq_matches(p2,status);
create function kroziq_private.turn_duration(mode text) returns interval
language sql immutable set search_path='' as $$ select case when mode='daily' then interval '24 hours' else interval '60 seconds' end $$;
-- Lock account, recover only completed 30-minute intervals using server clock.
create function kroziq_private.refresh_account(uid uuid) returns kroziq_private.accounts
language plpgsql set search_path='' as $$
declare a kroziq_private.accounts; n timestamptz:=clock_timestamp(); restored int;
begin
 if uid is null then raise exception 'AUTH_REQUIRED'; end if;
 insert into kroziq_private.accounts(user_id) values(uid) on conflict do nothing;
 select * into a from kroziq_private.accounts where user_id=uid for update;
 if a.fields=5 then a.next_field_at:=null;
 elsif a.next_field_at is null then a.next_field_at:=n+interval '30 minutes';
 elsif n>=a.next_field_at then
   restored:=least(5-a.fields,1+floor(extract(epoch from n-a.next_field_at)/1800)::int);
   a.fields:=a.fields+restored;
   a.next_field_at:=case when a.fields=5 then null else a.next_field_at+restored*interval '30 minutes' end;
 end if;
 update kroziq_private.accounts set fields=a.fields,next_field_at=a.next_field_at where user_id=uid;
 return a;
end $$;
create function kroziq_private.require_fields(uid uuid) returns void
language plpgsql set search_path='' as $$
declare a kroziq_private.accounts;
begin
 a:=kroziq_private.refresh_account(uid);
 if a.fields+a.extra_fields=0 and coalesce(a.unlimited_until<=clock_timestamp(),true) then raise exception 'NO_FIELDS'; end if;
end $$;
create function public.kroziq_account() returns jsonb
language plpgsql security definer set search_path='' as $$
declare a kroziq_private.accounts;
begin
 a:=kroziq_private.refresh_account(auth.uid());
 return to_jsonb(a)||jsonb_build_object('server_time',clock_timestamp(),'level',1+a.xp/200);
end $$;
create function public.kroziq_identity(nickname text,avatar int) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts;
begin
 if nickname is null or char_length(trim(nickname)) not between 2 and 24 or avatar is null or avatar not between 0 and 3 then raise exception 'INVALID_PROFILE'; end if;
 a:=kroziq_private.refresh_account(u);
 update kroziq_private.accounts set nickname=trim(kroziq_identity.nickname),avatar=kroziq_identity.avatar where user_id=u;
 return public.kroziq_account();
end $$;
-- Purchases use server prices, never client-provided amount. Request UUID prevents double charges.
create function public.kroziq_purchase(request_id uuid,item text,quantity int) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a kroziq_private.accounts; prev kroziq_private.economy_requests; price int; res jsonb; bid text;
begin
 if request_id is null or item is null or quantity is null then raise exception 'INVALID_PURCHASE'; end if;
 a:=kroziq_private.refresh_account(u);
 select * into prev from kroziq_private.economy_requests r where r.user_id=u and r.request_id=kroziq_purchase.request_id;
 if found then
   if prev.item<>item or prev.quantity<>quantity then raise exception 'REQUEST_CONFLICT'; end if;
   return prev.result;
 end if;
 if item='field' and quantity=1 then price:=100;
 elsif item='unlimited_fields' and quantity=1 then price:=500;
 elsif item='pack' and quantity in (1,3,5,10) then price:=case quantity when 1 then 180 when 3 then 510 when 5 then 800 else 1500 end;
 elsif item in ('hint','time','replace','super') and quantity in (1,2,5) then
   price:=(case item when 'hint' then 30 when 'time' then 40 when 'replace' then 50 else 80 end)*quantity*(case when quantity=5 then 9 else 10 end)/10;
 else raise exception 'INVALID_PURCHASE'; end if;
 if a.coins<price then raise exception 'NOT_ENOUGH_KRO'; end if;
 a.coins:=a.coins-price;
 if item='field' then
   if a.fields<5 then a.fields:=a.fields+1; if a.fields=5 then a.next_field_at:=null; end if;
   else a.extra_fields:=a.extra_fields+1; end if;
 elsif item='unlimited_fields' then
   a.unlimited_until:=greatest(clock_timestamp(),coalesce(a.unlimited_until,clock_timestamp()))+interval '6 hours';
 elsif item='pack' then
   foreach bid in array array['hint','time','replace','super'] loop
     a.stock:=jsonb_set(a.stock,array[bid],to_jsonb((a.stock->>bid)::int+quantity));
   end loop;
 else a.stock:=jsonb_set(a.stock,array[item],to_jsonb((a.stock->>item)::int+quantity));
 end if;
 update kroziq_private.accounts set coins=a.coins,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,unlimited_until=a.unlimited_until,stock=a.stock where user_id=u;
 res:=to_jsonb(a)||jsonb_build_object('server_time',clock_timestamp(),'price',price);
 insert into kroziq_private.economy_requests values(u,request_id,item,quantity,res);
 return res;
end $$;
-- Keep only still-usable previous letters, in order. Opponent never reserves cells.
create function kroziq_private.refill(sol jsonb,board jsonb,prior jsonb) returns jsonb
language plpgsql volatile set search_path='' as $$
declare pool text[]; kept text[]:='{}'; ch text; idx int;
begin
 select coalesce(array_agg(value),'{}') into pool from jsonb_each_text(sol) where not (board ? key);
 for ch in select value from jsonb_array_elements_text(prior) loop
   exit when cardinality(kept)>=5;
   idx:=array_position(pool,ch);
   if idx is not null then
     kept:=array_append(kept,ch);
     pool:=coalesce(pool[1:idx-1],'{}')||coalesce(pool[idx+1:cardinality(pool)],'{}');
   end if;
 end loop;
 while cardinality(kept)<5 and cardinality(pool)>0 loop
   idx:=1+floor(random()*cardinality(pool))::int;
   kept:=array_append(kept,pool[idx]);
   pool:=coalesce(pool[1:idx-1],'{}')||coalesce(pool[idx+1:cardinality(pool)],'{}');
 end loop;
 return to_jsonb(kept);
end $$;
-- Match row is already locked. Account locks always acquired in UUID order.
create function kroziq_private.settle_match(m public.kroziq_matches) returns void
language plpgsql set search_path='' as $$
declare uid uuid; a kroziq_private.accounts; own_score int; rival_score int; spent int; n timestamptz:=clock_timestamp();
begin
 if m.status<>'finished' or m.p2 is null then raise exception 'MATCH_NOT_FINISHED'; end if;
 for uid in select unnest(array[m.p1,m.p2]) order by 1 loop
   a:=kroziq_private.refresh_account(uid);
   if exists(select 1 from kroziq_private.match_rewards r where r.match_id=m.id and r.user_id=uid) then continue; end if;
   own_score:=case when uid=m.p1 then m.score1 else m.score2 end;
   rival_score:=case when uid=m.p1 then m.score2 else m.score1 end;
   spent:=0;
   if own_score<rival_score and coalesce(a.unlimited_until<=n,true) then
     if a.fields>0 then
       if a.fields=5 or a.next_field_at is null then a.next_field_at:=n+interval '30 minutes'; end if;
       a.fields:=a.fields-1; spent:=1;
     elsif a.extra_fields>0 then a.extra_fields:=a.extra_fields-1; spent:=1;
     end if;
   end if;
   update kroziq_private.accounts set coins=coins+own_score,fields=a.fields,extra_fields=a.extra_fields,next_field_at=a.next_field_at,
     games=games+1,wins=wins+(own_score>rival_score)::int,draws=draws+(own_score=rival_score)::int,
     xp=xp+20+case when own_score>rival_score then 30 else 0 end
   where user_id=uid;
   insert into kroziq_private.match_rewards values(m.id,uid,own_score,spent);
 end loop;
end $$;
create function public.kroziq_create_mode(mode text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; b jsonb;
begin
 if mode is null or mode not in ('quick','daily') then raise exception 'INVALID_MODE'; end if;
 perform kroziq_private.require_fields(u);
 select * into p from kroziq_private.puzzles where id like 'uk14_%' order by random() limit 1;
 if not found then raise exception 'PUZZLE_BANK_NOT_LOADED'; end if;
 select coalesce(jsonb_agg(k),'[]'::jsonb) into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,puzzle_id,bonus_cells,mode)
 values(upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),u,p.id,b,kroziq_create_mode.mode) returning * into m;
 return jsonb_build_object('id',m.id,'code',m.code,'mode',m.mode);
end $$;
create or replace function public.kroziq_create() returns jsonb
language sql security definer set search_path='' as $$ select public.kroziq_create_mode('quick') $$;
create or replace function public.kroziq_join(room_code text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where code=upper(trim(room_code)) for update;
 if not found then raise exception 'ROOM_NOT_FOUND'; end if;
 if u=m.p1 or u=m.p2 then return jsonb_build_object('id',m.id,'mode',m.mode); end if;
 if m.status<>'waiting' then raise exception 'ROOM_FULL'; end if;
 if u<m.p1 then
   perform kroziq_private.require_fields(u); perform kroziq_private.require_fields(m.p1);
 else
   perform kroziq_private.require_fields(m.p1); perform kroziq_private.require_fields(u);
 end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 update public.kroziq_matches set p2=u,status='playing',turn_player=m.p1,turn_no=1,deadline=clock_timestamp()+kroziq_private.turn_duration(m.mode) where id=m.id;
 insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,1,m.p1,kroziq_private.refill(p.solution,m.board,'[]'));
 return jsonb_build_object('id',m.id,'mode',m.mode);
end $$;
create function public.kroziq_my_matches() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by s.created_at desc) from (
 select id,code,mode,status,turn_no,turn_player,deadline,created_at,u as you from public.kroziq_matches where u in(p1,p2) and status<>'finished' order by created_at desc limit 100
 ) s),'[]'::jsonb);
end $$;
create or replace function public.kroziq_submit(match_id uuid, expected_turn int, request_id uuid, placements jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool; consumed int[] := '{}'; kept jsonb; prior jsonb; review jsonb := '{}';
begin
 if u is null or request_id is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where id=match_id and u in (p1,p2) for update;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select r.result into old_result from kroziq_private.requests r where r.match_id=m.id and r.player=u and r.request_id=kroziq_submit.request_id;
 if found then return old_result; end if;
 if m.status <> 'playing' or m.turn_no <> expected_turn then raise exception 'STALE_TURN'; end if;
 expired := clock_timestamp()>=m.deadline;
 if not expired and m.turn_player<>u then raise exception 'NOT_YOUR_TURN'; end if;
 if placements is null or jsonb_typeof(placements)<>'array' then raise exception 'INVALID_PLACEMENTS'; end if;
 if jsonb_array_length(placements)>5 then raise exception 'INVALID_PLACEMENTS'; end if;
 if expired and jsonb_array_length(placements)>0 then raise exception 'TURN_EXPIRED'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select tiles into t from kroziq_private.turns x where x.match_id=m.id and x.turn_no=m.turn_no;
 if t is null then raise exception 'TURN_HAND_MISSING'; end if;
 new_board:=m.board;
 for a in select value from jsonb_array_elements(placements) loop
   if jsonb_typeof(a->'tile') is distinct from 'number' or jsonb_typeof(a->'cell') is distinct from 'string' then raise exception 'INVALID_PLACEMENT'; end if;
   if (a->>'tile') not in ('0','1','2','3','4') then raise exception 'INVALID_PLACEMENT'; end if;
   idx := (a->>'tile')::int; k:=a->>'cell';
   if idx<0 or idx>=jsonb_array_length(t) or idx=any(used) or k=any(seen) or not (p.solution ? k) or (m.board ? k) then raise exception 'INVALID_PLACEMENT'; end if;
   used:=array_append(used,idx); seen:=array_append(seen,k); ch:=t->>idx;
   review:=review||jsonb_build_object(k,jsonb_build_object('letter',ch,'correct',ch=p.solution->>k));
   if ch=p.solution->>k then
     consumed:=array_append(consumed,idx);
     new_board:=new_board||jsonb_build_object(k,jsonb_build_object('letter',ch,'player',m.turn_player));
     gain:=gain+case when m.bonus_cells ? k then 2 else 1 end;
   end if;
 end loop;
 for w in select value from jsonb_array_elements(p.words) loop
   if not exists(select 1 from jsonb_array_elements_text(w) c where not (new_board ? c.value)) and exists(select 1 from jsonb_array_elements_text(w) c where not (m.board ? c.value)) then gain:=gain+jsonb_array_length(w); end if;
 end loop;
 select coalesce(jsonb_agg(value order by ord),'[]'::jsonb) into kept
 from jsonb_array_elements(t) with ordinality x(value,ord) where not ((ord-1)::int=any(consumed));
 update kroziq_private.turns tr set remaining=kept where tr.match_id=m.id and tr.turn_no=m.turn_no;
 finished := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 status=case when finished then 'finished' else 'playing' end,turn_player=case when finished then null else next_player end,turn_no=m.turn_no+1,deadline=case when finished then null else clock_timestamp()+kroziq_private.turn_duration(m.mode) end where id=m.id;
 if not finished then
   select tr.remaining into prior from kroziq_private.turns tr where tr.match_id=m.id and tr.player=next_player order by tr.turn_no desc limit 1;
   insert into kroziq_private.turns(match_id,turn_no,player,tiles) values(m.id,m.turn_no+1,next_player,kroziq_private.refill(p.solution,new_board,coalesce(prior,'[]'::jsonb)));
 else
   select * into m from public.kroziq_matches where id=m.id;
   perform kroziq_private.settle_match(m);
 end if;
 res:=jsonb_build_object('points',gain,'finished',finished,'turn_no',expected_turn+1,'review',review);
 insert into kroziq_private.requests values(m.id,u,request_id,res);
 return res;
end $$;

revoke execute on function public.kroziq_account(),public.kroziq_identity(text,int),public.kroziq_purchase(uuid,text,int),public.kroziq_create_mode(text),public.kroziq_my_matches() from public,anon;
grant execute on function public.kroziq_account(),public.kroziq_identity(text,int),public.kroziq_purchase(uuid,text,int),public.kroziq_create_mode(text),public.kroziq_my_matches() to authenticated;
revoke all on all tables in schema kroziq_private from public,anon,authenticated;
revoke execute on all functions in schema kroziq_private from public,anon,authenticated;
commit;

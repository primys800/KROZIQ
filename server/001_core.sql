-- KROZIQ 0.1.0. Apply to a NEW Supabase project, with anonymous auth enabled.
begin;
create schema if not exists kroziq_private;
revoke all on schema kroziq_private from public, anon, authenticated;
create table kroziq_private.puzzles (
 id text primary key, width int not null, height int not null,
 clues jsonb not null, solution jsonb not null, words jsonb not null
);
insert into kroziq_private.puzzles values ('demo_uk_01',6,8,
 '[{"cell":"0:1","text":"Домашній муркотун","direction":"down"},{"cell":"0:5","text":"Помаранчевий фрукт","direction":"down"},{"cell":"1:0","text":"Видання зі сторінок","direction":"right"},{"cell":"3:0","text":"Місце вистав","direction":"right"},{"cell":"5:2","text":"Квітка з червоними пелюстками","direction":"right"},{"cell":"7:2","text":"Багато дерев","direction":"right"}]',
 '{"1:1":"К","1:2":"Н","1:3":"И","1:4":"Г","1:5":"А","2:1":"І","3:1":"Т","2:5":"Б","3:2":"Е","3:3":"А","3:4":"Т","3:5":"Р","4:5":"И","5:3":"М","5:4":"А","5:5":"К","6:5":"О","7:3":"Л","7:4":"І","7:5":"С"}',
 '[["1:1","1:2","1:3","1:4","1:5"],["1:1","2:1","3:1"],["1:5","2:5","3:5","4:5","5:5","6:5","7:5"],["3:1","3:2","3:3","3:4","3:5"],["5:3","5:4","5:5"],["7:3","7:4","7:5"]]');
create table public.kroziq_matches (
 id uuid primary key default gen_random_uuid(), code text unique not null,
 p1 uuid not null references auth.users(id), p2 uuid references auth.users(id),
 puzzle_id text not null references kroziq_private.puzzles(id),
 status text not null default 'waiting' check(status in ('waiting','playing','finished')),
 board jsonb not null default '{}', bonus_cells jsonb not null default '[]',
 score1 int not null default 0, score2 int not null default 0,
 turn_player uuid references auth.users(id), turn_no int not null default 0,
 deadline timestamptz, created_at timestamptz not null default now(),
 check(p1 is distinct from p2)
);
create table kroziq_private.turns (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 turn_no int not null, player uuid not null, tiles jsonb not null,
 primary key(match_id,turn_no)
);
create table kroziq_private.requests (
 match_id uuid not null references public.kroziq_matches(id) on delete cascade,
 player uuid not null, request_id uuid not null, result jsonb not null,
 primary key(match_id,player,request_id)
);
alter table public.kroziq_matches enable row level security;
revoke all on public.kroziq_matches from anon, authenticated;
grant select on public.kroziq_matches to authenticated;
create policy match_read on public.kroziq_matches for select to authenticated using (auth.uid() in (p1,p2));
-- Deal without replacement from the multiset of remaining answer cells.
create function kroziq_private.deal(sol jsonb, board jsonb) returns jsonb
language sql volatile set search_path = '' as $$
 select coalesce(jsonb_agg(s.value), '[]'::jsonb) from
 (select value from jsonb_each(sol) where not (board ? key) order by random() limit 5) s;
$$;
create function public.kroziq_create() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; b jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into p from kroziq_private.puzzles where id='demo_uk_01';
 select coalesce(jsonb_agg(k),'[]') into b from (select key k from jsonb_each(p.solution) order by random() limit 3) s;
 insert into public.kroziq_matches(code,p1,puzzle_id,bonus_cells) values (upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),u,p.id,b) returning * into m;
 return jsonb_build_object('id',m.id,'code',m.code);
end $$;
create function public.kroziq_join(room_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles;
begin
 if u is null then raise exception 'AUTH_REQUIRED'; end if;
 select * into m from public.kroziq_matches where code=upper(trim(room_code)) for update;
 if not found then raise exception 'ROOM_NOT_FOUND'; end if;
 if u=m.p1 or u=m.p2 then return jsonb_build_object('id',m.id); end if;
 if m.status <> 'waiting' then raise exception 'ROOM_FULL'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 update public.kroziq_matches set p2=u,status='playing',turn_player=m.p1,turn_no=1,deadline=clock_timestamp()+interval '60 seconds' where id=m.id;
 insert into kroziq_private.turns values (m.id,1,m.p1,kroziq_private.deal(p.solution,m.board));
 return jsonb_build_object('id',m.id);
end $$;
create function public.kroziq_state(match_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb := '[]'; cells jsonb;
begin
 -- Hold a shared lock until the snapshot and private hand are read consistently.
 select * into m from public.kroziq_matches where id=match_id and u in (p1,p2) for share;
 if not found then raise exception 'ACCESS_DENIED'; end if;
 select * into p from kroziq_private.puzzles where id=m.puzzle_id;
 select jsonb_agg(key order by key) into cells from jsonb_each(p.solution);
 if m.turn_player=u and m.status='playing' then select tiles into t from kroziq_private.turns x where x.match_id=m.id and x.turn_no=m.turn_no; end if;
 return to_jsonb(m)||jsonb_build_object('width',p.width,'height',p.height,'clues',p.clues,'cells',cells,'tiles',coalesce(t,'[]'),'server_time',clock_timestamp(),'you',u);
end $$;
-- One atomic turn: authenticated participant, current turn, owned tiles, no replay.
-- Expiry policy in this first slice: any participant can advance an expired turn
-- via kroziq_submit with an empty array; late submissions never score.
create function public.kroziq_submit(match_id uuid, expected_turn int, request_id uuid, placements jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); m public.kroziq_matches; p kroziq_private.puzzles; t jsonb; a jsonb; k text; ch text; idx int; used int[] := '{}'; seen text[] := '{}'; new_board jsonb; w jsonb; gain int := 0; next_player uuid; old_result jsonb; res jsonb; finished bool; expired bool;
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
   if ch=p.solution->>k then
     new_board:=new_board||jsonb_build_object(k,jsonb_build_object('letter',ch,'player',m.turn_player));
     gain:=gain+case when m.bonus_cells ? k then 2 else 1 end;
   end if;
 end loop;
 for w in select value from jsonb_array_elements(p.words) loop
   if not exists(select 1 from jsonb_array_elements_text(w) c where not (new_board ? c.value)) and exists(select 1 from jsonb_array_elements_text(w) c where not (m.board ? c.value)) then gain:=gain+jsonb_array_length(w); end if;
 end loop;
 finished := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 status=case when finished then 'finished' else 'playing' end,turn_player=case when finished then null else next_player end,turn_no=m.turn_no+1,deadline=case when finished then null else clock_timestamp()+interval '60 seconds' end where id=m.id;
 if not finished then insert into kroziq_private.turns values(m.id,m.turn_no+1,next_player,kroziq_private.deal(p.solution,new_board)); end if;
 res:=jsonb_build_object('points',gain,'finished',finished,'turn_no',m.turn_no+1);
 insert into kroziq_private.requests values(m.id,u,request_id,res);
 return res;
end $$;
revoke execute on function public.kroziq_create(),public.kroziq_join(text),public.kroziq_state(uuid),public.kroziq_submit(uuid,int,uuid,jsonb) from public,anon;
grant execute on function public.kroziq_create(),public.kroziq_join(text),public.kroziq_state(uuid),public.kroziq_submit(uuid,int,uuid,jsonb) to authenticated;
commit;
 then raise exception 'INVALID_PLACEMENT'; end if;
   idx := (a->>'tile')::int; k:=a->>'cell';
   if idx<0 or idx>=jsonb_array_length(t) or idx=any(used) or k=any(seen) or not (p.solution ? k) or (m.board ? k) then raise exception 'INVALID_PLACEMENT'; end if;
   used:=array_append(used,idx); seen:=array_append(seen,k); ch:=t->>idx;
   if ch=p.solution->>k then
     new_board:=new_board||jsonb_build_object(k,jsonb_build_object('letter',ch,'player',m.turn_player));
     gain:=gain+case when m.bonus_cells ? k then 2 else 1 end;
   end if;
 end loop;
 for w in select value from jsonb_array_elements(p.words) loop
   if not exists(select 1 from jsonb_array_elements_text(w) c where not (new_board ? c.value)) and exists(select 1 from jsonb_array_elements_text(w) c where not (m.board ? c.value)) then gain:=gain+jsonb_array_length(w); end if;
 end loop;
 finished := not exists(select 1 from jsonb_each(p.solution) s where not (new_board ? s.key));
 next_player:=case when m.turn_player=m.p1 then m.p2 else m.p1 end;
 update public.kroziq_matches set board=new_board,score1=score1+case when m.turn_player=m.p1 then gain else 0 end,score2=score2+case when m.turn_player=m.p2 then gain else 0 end,
 status=case when finished then 'finished' else 'playing' end,turn_player=case when finished then null else next_player end,turn_no=m.turn_no+1,deadline=case when finished then null else clock_timestamp()+interval '60 seconds' end where id=m.id;
 if not finished then insert into kroziq_private.turns values(m.id,m.turn_no+1,next_player,kroziq_private.deal(p.solution,new_board)); end if;
 res:=jsonb_build_object('points',gain,'finished',finished,'turn_no',m.turn_no+1);
 insert into kroziq_private.requests values(m.id,u,request_id,res);
 return res;
end $$;
revoke execute on function public.kroziq_create(),public.kroziq_join(text),public.kroziq_state(uuid),public.kroziq_submit(uuid,int,uuid,jsonb) from public,anon;
grant execute on function public.kroziq_create(),public.kroziq_join(text),public.kroziq_state(uuid),public.kroziq_submit(uuid,int,uuid,jsonb) to authenticated;
commit;

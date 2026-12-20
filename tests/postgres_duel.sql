-- Execute against the actual migration on a disposable database.
begin;
set local role authenticated;
do $$
declare
  a uuid := '00000000-0000-4000-8000-000000000001';
  b uuid := '00000000-0000-4000-8000-000000000002';
  outsider uuid := '00000000-0000-4000-8000-000000000003';
  room jsonb; mid uuid; s jsonb; r jsonb; replay jsonb;
  req uuid := gen_random_uuid(); move jsonb; target text; tile text;
  solution jsonb := '{"1:1":"К","1:2":"Н","1:3":"И","1:4":"Г","1:5":"А","2:1":"І","3:1":"Т","2:5":"Б","3:2":"Е","3:3":"А","3:4":"Т","3:5":"Р","4:5":"И","5:3":"М","5:4":"А","5:5":"К","6:5":"О","7:3":"Л","7:4":"І","7:5":"С"}';
  expected int;
begin
  perform set_config('request.jwt.claim.sub',a::text,true);
  room:=public.kroziq_create(); mid:=(room->>'id')::uuid;
  s:=public.kroziq_state(mid);
  if s->>'status'<>'waiting' or jsonb_array_length(s->'bonus_cells')<>3 then raise exception 'bad waiting room'; end if;
  perform set_config('request.jwt.claim.sub',b::text,true);
  perform public.kroziq_join(room->>'code');
  s:=public.kroziq_state(mid);
  if s->>'status'<>'playing' or s->>'turn_player'<>a::text or jsonb_array_length(s->'tiles')<>0 then raise exception 'bad join/hidden tiles'; end if;
  begin
    perform public.kroziq_submit(mid,1,gen_random_uuid(),'[]');
    raise exception 'opponent was allowed to move';
  exception when raise_exception then
    if sqlerrm<>'NOT_YOUR_TURN' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  if exists(select 1 from public.kroziq_matches where id=mid) then raise exception 'RLS leaked match'; end if;
  begin
    perform public.kroziq_state(mid);
    raise exception 'outsider accessed match';
  exception when raise_exception then
    if sqlerrm<>'ACCESS_DENIED' then raise; end if;
  end;
  begin
    perform public.kroziq_join(room->>'code');
    raise exception 'third player joined full room';
  exception when raise_exception then
    if sqlerrm<>'ROOM_FULL' then raise; end if;
  end;
  begin
    perform 1 from kroziq_private.puzzles;
    raise exception 'solution leaked';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub',a::text,true);
  s:=public.kroziq_state(mid);
  if jsonb_array_length(s->'tiles')<>5 or s ? 'solution' then raise exception 'bad hand or answer leak'; end if;
  tile:=s->'tiles'->>0;
  select key into target from jsonb_each_text(solution) where value=tile order by key limit 1;
  if target is null then raise exception 'invalid tile'; end if;
  expected:=case when (s->'bonus_cells') ? target then 2 else 1 end;
  move:=jsonb_build_array(jsonb_build_object('tile',0,'cell',target));
  r:=public.kroziq_submit(mid,1,req,move);
  replay:=public.kroziq_submit(mid,1,req,move);
  if r<>replay or (r->>'points')::int<>expected then raise exception 'score/replay failed: %',r; end if;
  s:=public.kroziq_state(mid);
  if (s->>'score1')::int<>expected or s->'board'->target->>'letter'<>tile or s->>'turn_player'<>b::text then raise exception 'state not synchronized'; end if;
  perform set_config('request.jwt.claim.sub',b::text,true);
  s:=public.kroziq_state(mid);
  if jsonb_array_length(s->'tiles')<>5 or s->'board'->target->>'letter'<>tile then raise exception 'second player state mismatch'; end if;
  raise notice 'PASS: create/join, hidden answers, RLS, turn authorization, points, replay, shared board';
end $$;
rollback;

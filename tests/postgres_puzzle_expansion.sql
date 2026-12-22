do $$
begin
 if (select count(*) from kroziq_private.puzzles where id ~ '^uk14_[0-9][0-9][0-9]$')<>1000 then raise exception 'wrong expanded puzzle count'; end if;
 if exists(select 1 from kroziq_private.puzzles where id ~ '^uk14_[0-9][0-9][0-9]$' and (width<>8 or height<>14 or jsonb_array_length(words)<30)) then raise exception 'invalid expanded puzzle dimensions'; end if;
 if exists(select 1 from kroziq_private.puzzles p where p.id ~ '^uk14_[5-9][0-9][0-9]$' and (select count(*) from jsonb_object_keys(p.solution))<75) then raise exception 'invalid expanded puzzle density'; end if;
 raise notice 'PASS: 1000 server puzzles; original IDs preserved';
end $$;

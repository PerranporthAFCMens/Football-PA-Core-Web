-- Player portal: make the PIN lockout actually work, and stop a chosen PIN being reset with only a date of birth.
--
-- Problem 1: a wrong PIN added 1 to failed_attempts and then raised an error. Raising an error undoes everything
--   the call did, including that +1, so failed_attempts stayed at 0 and the "5 wrong PINs locks for 15 minutes"
--   rule never happened. A 4-digit PIN could be guessed by trying all 10,000.
-- Problem 2: "first-time setup" (date of birth + new PIN) worked even after the player had chosen their own PIN,
--   with no limit on wrong dates of birth. Anyone who knew or guessed a player's birthday could replace their PIN.
--
-- Fix: a wrong PIN or wrong date of birth now RETURNS {"error": "..."} instead of raising, so the +1 is kept and
--   5 wrong tries lock that player's login for 15 minutes. First-time setup only works while the player has not
--   chosen a PIN (a manager giving portal access again resets that, as before), and shares the same lockout.
--   player-portal.html shows the returned error. Everything else (right PIN, tokens, sessions) is unchanged.
--
-- Rollback: run the two functions private.player_portal_login_internal and
--   private.player_portal_first_time_setup_internal from 20261214120000_live_database_snapshot.sql.
-- Order: release player-portal.html first (it works with both the old and the new database functions), then the
--   owner runs this file by hand in the Supabase SQL Editor after approving this exact text.

begin;

create or replace function private.player_portal_login_internal(p_team_id uuid, p_player_id uuid, p_pin text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  c public.player_portal_credentials%rowtype;
  v_token text;
begin
  if p_pin is null or p_pin !~ '^[0-9]{4,8}$' then
    raise exception 'Invalid login';
  end if;

  select * into c
  from public.player_portal_credentials
  where team_id=p_team_id and player_id=p_player_id and active
  for update;

  if not found then raise exception 'Invalid login'; end if;

  if c.locked_until is not null and c.locked_until > now() then
    raise exception 'Too many attempts. Try again later.';
  end if;

  if extensions.crypt(p_pin,c.pin_hash) <> c.pin_hash then
    update public.player_portal_credentials
    set failed_attempts=failed_attempts+1,
        locked_until=case when failed_attempts+1>=5 then now()+interval '15 minutes' else null end,
        updated_at=now()
    where team_id=p_team_id and player_id=p_player_id;
    -- Returned, not raised: raising would undo the +1 above.
    return jsonb_build_object('error', case when c.failed_attempts+1>=5 then 'Too many attempts. Try again later.' else 'Invalid login' end);
  end if;

  update public.player_portal_credentials
  set failed_attempts=0,locked_until=null,updated_at=now()
  where team_id=p_team_id and player_id=p_player_id;

  delete from public.player_portal_sessions
  where expires_at < now()
     or (team_id=p_team_id and player_id=p_player_id and created_at < now()-interval '30 days');

  v_token:=encode(gen_random_bytes(32),'hex');
  insert into public.player_portal_sessions(token_hash,team_id,player_id,expires_at)
  values(encode(extensions.digest(v_token,'sha256'),'hex'),p_team_id,p_player_id,now()+interval '30 days');

  return jsonb_build_object(
    'token',v_token,
    'expires_at',now()+interval '30 days',
    'pin_chosen',c.pin_chosen
  );
end;
$function$;

create or replace function private.player_portal_first_time_setup_internal(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  c public.player_portal_credentials%rowtype;
begin
  if p_new_pin is null or p_new_pin !~ '^[0-9]{4}$' then
    raise exception 'Choose a 4-digit PIN';
  end if;

  select * into c from public.player_portal_credentials
  where team_id=p_team_id and player_id=p_player_id and active
  for update;

  if not found then raise exception 'The details did not match'; end if;

  if c.locked_until is not null and c.locked_until > now() then
    raise exception 'Too many attempts. Try again later.';
  end if;

  if c.pin_chosen then
    raise exception 'You have already chosen a PIN. Log in with it, or ask your manager to reset it.';
  end if;

  if c.date_of_birth is null or c.date_of_birth<>p_date_of_birth then
    update public.player_portal_credentials
    set failed_attempts=failed_attempts+1,
        locked_until=case when failed_attempts+1>=5 then now()+interval '15 minutes' else null end,
        updated_at=now()
    where team_id=p_team_id and player_id=p_player_id;
    -- Returned, not raised: raising would undo the +1 above.
    return jsonb_build_object('error', case when c.failed_attempts+1>=5 then 'Too many attempts. Try again later.' else 'The details did not match' end);
  end if;

  update public.player_portal_credentials
  set pin_hash=extensions.crypt(p_new_pin,extensions.gen_salt('bf',8)),
      pin_chosen=true,
      failed_attempts=0,
      locked_until=null,
      updated_at=now()
  where team_id=p_team_id and player_id=p_player_id;

  return private.player_portal_login_internal(p_team_id,p_player_id,p_new_pin);
end;
$function$;

commit;

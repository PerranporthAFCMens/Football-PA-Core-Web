-- Player portal: a manager can give a player a temporary PIN (for a forgotten PIN or a locked login).
--
-- New function public.give_player_temporary_pin(team, player). Manager only (same permission as "Give login").
-- It makes a random 4-digit PIN, sets it as the player's PIN, marks it as not chosen by the player (so after they
-- log in with it the portal asks them to choose their own), unlocks the login, signs the player out of any other
-- phones, and returns the PIN once so the manager can pass it on. The date of birth already on file is kept.
-- Nothing else changes.
--
-- Rollback: drop function public.give_player_temporary_pin(uuid, uuid);
-- Owner runs this by hand in the Supabase SQL Editor after approving this exact text, before releasing players.html
-- (the new button calls this function).

begin;

create or replace function public.give_player_temporary_pin(p_team_id uuid, p_player_id uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  v_pin text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if not exists (select 1 from public.team_players where team_id = p_team_id and player_id = p_player_id) then
    raise exception 'That player is not in this team';
  end if;

  -- 4 random digits from the secure random generator (0000 to 9999)
  v_pin := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint & 2147483647) % 10000)::text, 4, '0');

  insert into public.player_portal_credentials(team_id, player_id, pin_hash, pin_chosen, date_of_birth, active, failed_attempts, locked_until)
  values (p_team_id, p_player_id, extensions.crypt(v_pin, extensions.gen_salt('bf', 8)), false, null, true, 0, null)
  on conflict (team_id, player_id) do update
    set pin_hash = excluded.pin_hash, pin_chosen = false, active = true,
        failed_attempts = 0, locked_until = null, updated_at = now();

  -- Sign them out everywhere: whoever had the old PIN is logged out.
  delete from public.player_portal_sessions where team_id = p_team_id and player_id = p_player_id;

  return jsonb_build_object('ok', true, 'pin', v_pin);
end;
$function$;

revoke all on function public.give_player_temporary_pin(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.give_player_temporary_pin(uuid, uuid) to authenticated;

commit;

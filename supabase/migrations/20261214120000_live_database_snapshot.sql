-- Football PA Core: live database snapshot (14 December 2026)
--
-- What this is: an exact record of the live database's functions, views, row-level security (RLS) switches,
-- security policies, triggers, permissions and the Monzo scheduled job, taken read-only from the live
-- project ("Football PA Core") on 14 December 2026 with football-pa-database-export.sql. It replaces the
-- placeholder notes in 20261009010000_rls_policies.sql, 20261009020000_database_functions.sql and
-- 20261009030000_role_grants.sql, which described these objects but did not contain them.
--
-- Do NOT run this against the live database: live already matches it exactly, so it would change nothing,
-- and running it is never needed. It exists so that (1) every security rule and function can be read and
-- reviewed in the repo, (2) a future change shows up as a difference against this file, and (3) the
-- database can be rebuilt from the repo.
--
-- Tables and columns are not in this file. They come from 20261009000000_baseline_schema.sql and the later
-- dated migrations.
--
-- Counts taken from live: 153 functions, 0 views, 46 tables with RLS on, 63 policies,
-- 38 triggers, 329 permission lines, 1 scheduled job.
-- No secrets: the scheduled job reads its key from Supabase Vault at run time.
-- Left out: 4 QuarryHQ objects (a separate product that shares the Supabase project).

begin;

-- Function bodies refer to each other and to tables; check them when they run, not when they are created
-- (the same setting pg_dump uses).
set local check_function_bodies = off;
-- Policy and view text below names tables without "public.", exactly as Postgres prints it.
set local search_path = public, extensions;


-- 1. Functions ------------------------------------------------------------------------------------------

-- private.assert_availability_poll_integrity()
CREATE OR REPLACE FUNCTION private.assert_availability_poll_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team uuid;
  v_season uuid;
begin
  select f.team_id,f.season_id into v_team,v_season
  from public.fixtures f where f.id=new.fixture_id;

  if v_team is null then raise exception 'Fixture not found'; end if;
  if new.team_id is distinct from v_team or new.season_id is distinct from v_season then
    raise exception 'Availability poll must match the fixture team and season';
  end if;
  return new;
end;
$function$
;

-- private.assert_availability_response_integrity()
CREATE OR REPLACE FUNCTION private.assert_availability_response_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team uuid;
  v_season uuid;
begin
  select p.team_id,p.season_id into v_team,v_season
  from public.fixture_availability_polls p where p.fixture_id=new.fixture_id;

  if v_team is null then raise exception 'Availability poll not found'; end if;
  if new.team_id is distinct from v_team or new.season_id is distinct from v_season then
    raise exception 'Availability response must match the poll team and season';
  end if;

  if not exists (
    select 1
    from public.team_players tp
    where tp.team_id=v_team
      and tp.player_id=new.player_id
      and tp.active
      and (v_season is null or tp.season_id=v_season or tp.season_id is null)
  ) then
    raise exception 'Player is not active for this team/season';
  end if;

  return new;
end;
$function$
;

-- private.assert_fixture_integrity()
CREATE OR REPLACE FUNCTION private.assert_fixture_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_season_club uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  if new.season_id is not null then
    select s.club_id into v_season_club from public.seasons s where s.id=new.season_id;
    if v_season_club is distinct from v_team_club then
      raise exception 'Fixture season must belong to the fixture team club';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.assert_match_event_integrity()
CREATE OR REPLACE FUNCTION private.assert_match_event_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club
  from public.fixtures f join public.teams t on t.id=f.team_id
  where f.id=new.fixture_id;

  if new.player_id is not null then
    select p.club_id into v_player_club from public.players p where p.id=new.player_id;
    if v_player_club is distinct from v_team_club then
      raise exception 'Event player must belong to the fixture team club';
    end if;
  end if;

  if new.related_player_id is not null then
    select p.club_id into v_player_club from public.players p where p.id=new.related_player_id;
    if v_player_club is distinct from v_team_club then
      raise exception 'Related event player must belong to the fixture team club';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.assert_match_lineup_integrity()
CREATE OR REPLACE FUNCTION private.assert_match_lineup_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club
  from public.fixtures f join public.teams t on t.id=f.team_id
  where f.id=new.fixture_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Lineup player must belong to the fixture team club';
  end if;
  return new;
end;
$function$
;

-- private.assert_match_squad_integrity()
CREATE OR REPLACE FUNCTION private.assert_match_squad_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club
  from public.fixtures f join public.teams t on t.id=f.team_id
  where f.id=new.fixture_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Squad player must belong to the fixture team club';
  end if;
  return new;
end;
$function$
;

-- private.assert_portal_credential_integrity()
CREATE OR REPLACE FUNCTION private.assert_portal_credential_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Player Portal credential player must belong to the team club';
  end if;
  return new;
end;
$function$
;

-- private.assert_subs_payment_integrity()
CREATE OR REPLACE FUNCTION private.assert_subs_payment_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_season_club uuid;
  v_player_club uuid;
  v_fixture_team uuid;
  v_fixture_season uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  select s.club_id into v_season_club from public.seasons s where s.id=new.season_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;

  if new.club_id is distinct from v_team_club
     or v_season_club is distinct from v_team_club
     or v_player_club is distinct from v_team_club then
    raise exception 'Subs payment club/team/season/player relationship is inconsistent';
  end if;

  if new.fixture_id is not null then
    select f.team_id,f.season_id into v_fixture_team,v_fixture_season
    from public.fixtures f where f.id=new.fixture_id;
    if v_fixture_team is distinct from new.team_id
       or v_fixture_season is distinct from new.season_id then
      raise exception 'Subs payment fixture must belong to the same team and season';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.assert_subs_status_integrity()
CREATE OR REPLACE FUNCTION private.assert_subs_status_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_season_club uuid;
  v_player_club uuid;
  v_fixture_team uuid;
  v_fixture_season uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  select s.club_id into v_season_club from public.seasons s where s.id=new.season_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  select f.team_id,f.season_id into v_fixture_team,v_fixture_season
  from public.fixtures f where f.id=new.fixture_id;

  if new.club_id is distinct from v_team_club
     or v_season_club is distinct from v_team_club
     or v_player_club is distinct from v_team_club
     or v_fixture_team is distinct from new.team_id
     or v_fixture_season is distinct from new.season_id then
    raise exception 'Subs fixture status relationship is inconsistent';
  end if;
  return new;
end;
$function$
;

-- private.assert_substitution_integrity()
CREATE OR REPLACE FUNCTION private.assert_substitution_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club
  from public.fixtures f join public.teams t on t.id=f.team_id
  where f.id=new.fixture_id;

  if new.player_on_id is not null then
    select p.club_id into v_player_club from public.players p where p.id=new.player_on_id;
    if v_player_club is distinct from v_team_club then
      raise exception 'Substitution player on must belong to the fixture team club';
    end if;
  end if;

  if new.player_off_id is not null then
    select p.club_id into v_player_club from public.players p where p.id=new.player_off_id;
    if v_player_club is distinct from v_team_club then
      raise exception 'Substitution player off must belong to the fixture team club';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.assert_team_membership_integrity()
CREATE OR REPLACE FUNCTION private.assert_team_membership_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  if new.player_id is null then return new; end if;
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Linked membership player must belong to the same club as the team';
  end if;
  return new;
end;
$function$
;

-- private.assert_team_player_integrity()
CREATE OR REPLACE FUNCTION private.assert_team_player_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
  v_season_club uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Team player must belong to the same club as the team';
  end if;
  if new.season_id is not null then
    select s.club_id into v_season_club from public.seasons s where s.id=new.season_id;
    if v_season_club is distinct from v_team_club then
      raise exception 'Team player season must belong to the same club as the team';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.assert_training_attendance_integrity()
CREATE OR REPLACE FUNCTION private.assert_training_attendance_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_player_club uuid;
begin
  select t.club_id into v_team_club
  from public.training_sessions s join public.teams t on t.id=s.team_id
  where s.id=new.session_id;
  select p.club_id into v_player_club from public.players p where p.id=new.player_id;
  if v_player_club is distinct from v_team_club then
    raise exception 'Training attendance player must belong to the session team club';
  end if;
  return new;
end;
$function$
;

-- private.assert_voting_event_integrity()
CREATE OR REPLACE FUNCTION private.assert_voting_event_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_team_club uuid;
  v_fixture_team uuid;
  v_template_club uuid;
  v_template_team uuid;
begin
  select t.club_id into v_team_club from public.teams t where t.id=new.team_id;
  if new.club_id is distinct from v_team_club then
    raise exception 'Voting event club must match the team club';
  end if;

  if new.fixture_id is not null then
    select f.team_id into v_fixture_team from public.fixtures f where f.id=new.fixture_id;
    if v_fixture_team is distinct from new.team_id then
      raise exception 'Voting event fixture must belong to the voting team';
    end if;
  end if;

  if new.template_id is not null then
    select vt.club_id,vt.team_id into v_template_club,v_template_team
    from public.voting_templates vt where vt.id=new.template_id;
    if v_template_club is distinct from new.club_id
       or (v_template_team is not null and v_template_team is distinct from new.team_id) then
      raise exception 'Voting event template must belong to this club/team';
    end if;
  end if;
  return new;
end;
$function$
;

-- private.build_team_availability(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION private.build_team_availability(p_team_id uuid, p_season_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_result jsonb;
begin
  with roster as (
    select
      tp.player_id,
      tp.created_at as joined_at,
      p.display_name,
      p.shirt_number,
      exists (select 1 from public.team_guest_players g where g.team_id=tp.team_id and g.player_id=tp.player_id) as is_guest
    from public.team_players tp
    join public.players p on p.id=tp.player_id
    where tp.team_id=p_team_id
      and tp.active
      and p.active
      and (p_season_id is null or tp.season_id=p_season_id or tp.season_id is null)
  ),
  polls as (
    select
      ap.fixture_id,
      ap.opened_at,
      f.opponent,
      f.venue,
      f.competition,
      f.kick_off,
      f.status,
      f.ground_name,
      f.ground_address,
      f.ground_postcode,
      f.season_id,
      case
        when lower(coalesce(f.competition,''))='league' then (
          select count(*)::int
          from public.fixtures lf
          where lf.team_id=f.team_id
            and lf.season_id is not distinct from f.season_id
            and lower(coalesce(lf.competition,''))='league'
            and lf.kick_off<=f.kick_off
        )
        else null
      end as gameweek_number
    from public.fixture_availability_polls ap
    join public.fixtures f on f.id=ap.fixture_id
    where ap.team_id=p_team_id
      and (p_season_id is null or ap.season_id=p_season_id)
      and lower(coalesce(f.status,'')) not in ('cancelled','postponed')
  ),
  fixture_rows as (
    select
      po.*,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'player_id',r.player_id,
          'name',r.display_name,
          'shirt_number',r.shirt_number
        ) order by r.display_name)
        from roster r
        join public.fixture_availability_responses ar
          on ar.fixture_id=po.fixture_id
         and ar.player_id=r.player_id
         and ar.available
        where (not r.is_guest
               or exists (select 1 from public.portal_fixture_invites i where i.fixture_id=po.fixture_id and i.player_id=r.player_id)
               or exists (select 1 from public.match_squads gs where gs.fixture_id=po.fixture_id and gs.player_id=r.player_id and gs.selected))
      ),'[]'::jsonb) as available_players,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'player_id',r.player_id,
          'name',r.display_name,
          'shirt_number',r.shirt_number
        ) order by r.display_name)
        from roster r
        join public.fixture_availability_responses ar
          on ar.fixture_id=po.fixture_id
         and ar.player_id=r.player_id
         and not ar.available
        where (not r.is_guest
               or exists (select 1 from public.portal_fixture_invites i where i.fixture_id=po.fixture_id and i.player_id=r.player_id)
               or exists (select 1 from public.match_squads gs where gs.fixture_id=po.fixture_id and gs.player_id=r.player_id and gs.selected))
      ),'[]'::jsonb) as unavailable_players,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'player_id',r.player_id,
          'name',r.display_name,
          'shirt_number',r.shirt_number
        ) order by r.display_name)
        from roster r
        where not exists (
          select 1 from public.fixture_availability_responses ar
          where ar.fixture_id=po.fixture_id and ar.player_id=r.player_id
        )
          and (not r.is_guest
               or exists (select 1 from public.portal_fixture_invites i where i.fixture_id=po.fixture_id and i.player_id=r.player_id)
               or exists (select 1 from public.match_squads gs where gs.fixture_id=po.fixture_id and gs.player_id=r.player_id and gs.selected))
      ),'[]'::jsonb) as no_response_players,
      coalesce((
        select jsonb_agg(ms.player_id order by ms.player_id)
        from public.match_squads ms
        where ms.fixture_id=po.fixture_id and ms.selected
      ),'[]'::jsonb) as saved_squad
    from polls po
  ),
  stats as (
    select
      r.player_id,
      r.display_name as name,
      r.shirt_number,
      count(po.fixture_id) filter(
        where (po.kick_off is null or po.kick_off>=r.joined_at)
          and (po.kick_off<=now() or ar.fixture_id is not null)
      )::int as games_asked,
      count(ar.fixture_id) filter(
        where (po.kick_off is null or po.kick_off>=r.joined_at) and ar.available
      )::int as available,
      count(ar.fixture_id) filter(
        where (po.kick_off is null or po.kick_off>=r.joined_at) and not ar.available
      )::int as unavailable,
      count(po.fixture_id) filter(
        where (po.kick_off is null or po.kick_off>=r.joined_at)
          and po.kick_off<=now()
          and ar.fixture_id is null
      )::int as no_response,
      case
        when count(ar.fixture_id) filter(where po.kick_off is null or po.kick_off>=r.joined_at)>0
          then round(
            100.0 * count(ar.fixture_id) filter(
              where (po.kick_off is null or po.kick_off>=r.joined_at) and ar.available
            )
            /
            count(ar.fixture_id) filter(where po.kick_off is null or po.kick_off>=r.joined_at)
          )::int
        else null
      end as availability_pct,
      case
        when count(po.fixture_id) filter(
          where (po.kick_off is null or po.kick_off>=r.joined_at)
            and (po.kick_off<=now() or ar.fixture_id is not null)
        )>0
          then round(
            100.0 * count(ar.fixture_id) filter(where po.kick_off is null or po.kick_off>=r.joined_at)
            /
            count(po.fixture_id) filter(
              where (po.kick_off is null or po.kick_off>=r.joined_at)
                and (po.kick_off<=now() or ar.fixture_id is not null)
            )
          )::int
        else null
      end as response_rate_pct
    from roster r
    left join polls po on true
    left join public.fixture_availability_responses ar
      on ar.fixture_id=po.fixture_id and ar.player_id=r.player_id
    where not r.is_guest
    group by r.player_id,r.display_name,r.shirt_number
  )
  select jsonb_build_object(
    'fixtures',coalesce((
      select jsonb_agg(jsonb_build_object(
        'fixture_id',fr.fixture_id,
        'opponent',fr.opponent,
        'venue',fr.venue,
        'competition',fr.competition,
        'kick_off',fr.kick_off,
        'status',fr.status,
        'ground_name',fr.ground_name,
        'ground_address',fr.ground_address,
        'ground_postcode',fr.ground_postcode,
        'gameweek_number',fr.gameweek_number,
        'available',fr.available_players,
        'unavailable',fr.unavailable_players,
        'no_response',fr.no_response_players,
        'available_count',jsonb_array_length(fr.available_players),
        'unavailable_count',jsonb_array_length(fr.unavailable_players),
        'no_response_count',jsonb_array_length(fr.no_response_players),
        'saved_squad',fr.saved_squad
      ) order by fr.kick_off
      ) from fixture_rows fr
    ),'[]'::jsonb),
    'player_stats',coalesce((
      select jsonb_agg(to_jsonb(s) order by s.name) from stats s
    ),'[]'::jsonb)
  ) into v_result;

  return coalesce(v_result,jsonb_build_object('fixtures','[]'::jsonb,'player_stats','[]'::jsonb));
end;
$function$
;

-- private.ensure_fixture_availability_poll()
CREATE OR REPLACE FUNCTION private.ensure_fixture_availability_poll()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_enabled boolean;
begin
  select coalesce(tf.availability,true) into v_enabled
  from public.team_features tf where tf.team_id=new.team_id;

  v_enabled:=coalesce(v_enabled,true);

  if v_enabled
     and new.kick_off is not null
     and new.kick_off > now()
     and lower(coalesce(new.status,'')) not in ('cancelled','postponed') then
    insert into public.fixture_availability_polls(fixture_id,team_id,season_id,opened_at,updated_at)
    values(new.id,new.team_id,new.season_id,now(),now())
    on conflict(fixture_id) do update set
      team_id=excluded.team_id,
      season_id=excluded.season_id,
      updated_at=now();
  end if;

  return new;
end;
$function$
;

-- private.guard_player_portal_legacy_mode()
CREATE OR REPLACE FUNCTION private.guard_player_portal_legacy_mode()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.player_portal_legacy_open is distinct from old.player_portal_legacy_open
     and not public.is_platform_admin() then
    raise exception 'Legacy Player Portal compatibility can only be changed by a platform admin';
  end if;
  return new;
end;
$function$
;

-- private.player_portal_first_time_setup_internal(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text)
CREATE OR REPLACE FUNCTION private.player_portal_first_time_setup_internal(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  c public.player_portal_credentials%rowtype;
begin
  if p_new_pin is null or p_new_pin !~ '^[0-9]{4}$' then
    raise exception 'Choose a 4-digit PIN';
  end if;

  select * into c from public.player_portal_credentials
  where team_id=p_team_id and player_id=p_player_id and active
  for update;

  if not found or c.date_of_birth is null or c.date_of_birth<>p_date_of_birth then
    raise exception 'The details did not match';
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
$function$
;

-- private.player_portal_legacy_allowed(p_team_id uuid)
CREATE OR REPLACE FUNCTION private.player_portal_legacy_allowed(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.team_settings ts
    where ts.team_id=p_team_id
      and ts.player_portal_legacy_open
  );
$function$
;

-- private.player_portal_login_internal(p_team_id uuid, p_player_id uuid, p_pin text)
CREATE OR REPLACE FUNCTION private.player_portal_login_internal(p_team_id uuid, p_player_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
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
    raise exception 'Invalid login';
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
$function$
;

-- private.player_portal_token_valid(p_team_id uuid, p_portal_token uuid)
CREATE OR REPLACE FUNCTION private.player_portal_token_valid(p_team_id uuid, p_portal_token uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_portal_token is not null
     and exists (
       select 1 from public.team_settings ts
       where ts.team_id=p_team_id
         and ts.player_portal_token=p_portal_token
     );
$function$
;

-- public.add_guest_player(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.add_guest_player(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid; v_first text := btrim(coalesce(p_first_name, '')); v_last text := btrim(coalesce(p_last_name, ''));
  v_name text; v_player uuid; v_tp uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if v_first = '' then raise exception 'Enter a first name'; end if;
  select t.club_id into v_club from public.teams t where t.id = p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;
  v_name := btrim(v_first || ' ' || v_last);
  select p.id into v_player from public.players p
  where p.club_id = v_club and lower(coalesce(p.first_name, '')) = lower(v_first)
    and lower(coalesce(p.last_name, '')) = lower(v_last)
  order by p.active desc, p.created_at limit 1;
  if v_player is null then
    insert into public.players(club_id, first_name, last_name, display_name, active)
    values (v_club, v_first, nullif(v_last, ''), v_name, true) returning id into v_player;
  else
    update public.players set active = true, updated_at = now() where id = v_player;
  end if;
  select tp.id into v_tp from public.team_players tp
  where tp.team_id = p_team_id and tp.player_id = v_player and tp.season_id is not distinct from p_season_id limit 1;
  if v_tp is null then
    insert into public.team_players(team_id, player_id, season_id, active) values (p_team_id, v_player, p_season_id, true);
  else
    update public.team_players set active = true, updated_at = now() where id = v_tp;
  end if;
  insert into public.team_guest_players(team_id, player_id) values (p_team_id, v_player) on conflict do nothing;
  insert into public.portal_player_limits(team_id, player_id, limited, updated_at) values (p_team_id, v_player, true, now())
  on conflict (team_id, player_id) do update set limited = true, updated_at = now();
  return jsonb_build_object('ok', true, 'player_id', v_player, 'name', v_name);
end;
$function$
;

-- public.add_player_quick(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid, p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.add_player_quick(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid DEFAULT NULL::uuid, p_fixture_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid; v_first text := btrim(coalesce(p_first_name, '')); v_last text := btrim(coalesce(p_last_name, ''));
  v_name text; v_player uuid; v_season uuid := p_season_id; v_tp uuid; v_in_squad boolean := false;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if v_first = '' then raise exception 'Enter a first name'; end if;
  select t.club_id into v_club from public.teams t where t.id = p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;
  if v_season is null and p_fixture_id is not null then
    select f.season_id into v_season from public.fixtures f where f.id = p_fixture_id and f.team_id = p_team_id;
  end if;
  v_name := btrim(v_first || ' ' || v_last);
  select p.id into v_player from public.players p
  where p.club_id = v_club and lower(coalesce(p.first_name, '')) = lower(v_first)
    and lower(coalesce(p.last_name, '')) = lower(v_last)
  order by p.active desc, p.created_at limit 1;
  if v_player is null then
    insert into public.players(club_id, first_name, last_name, display_name, active)
    values (v_club, v_first, nullif(v_last, ''), v_name, true) returning id into v_player;
  else
    update public.players set active = true, updated_at = now() where id = v_player;
  end if;
  select tp.id into v_tp from public.team_players tp
  where tp.team_id = p_team_id and tp.player_id = v_player and tp.season_id is not distinct from v_season limit 1;
  if v_tp is null then
    insert into public.team_players(team_id, player_id, season_id, active) values (p_team_id, v_player, v_season, true);
  else
    update public.team_players set active = true, updated_at = now() where id = v_tp;
  end if;
  if p_fixture_id is not null then
    if not exists (select 1 from public.fixtures f where f.id = p_fixture_id and f.team_id = p_team_id) then
      raise exception 'Fixture not found for this team';
    end if;
    if exists (select 1 from public.match_squads ms where ms.fixture_id = p_fixture_id and ms.selected) then
      if exists (select 1 from public.match_squads ms where ms.fixture_id = p_fixture_id and ms.player_id = v_player) then
        update public.match_squads set selected = true, updated_at = now() where fixture_id = p_fixture_id and player_id = v_player;
      else
        insert into public.match_squads(fixture_id, player_id, selected) values (p_fixture_id, v_player, true);
      end if;
      v_in_squad := true;
    end if;
  end if;
  return jsonb_build_object('ok', true, 'player_id', v_player, 'name', v_name, 'in_squad', v_in_squad);
end;
$function$
;

-- public.add_team_player(p_team_id uuid, p_first_name text, p_last_name text, p_date_of_birth date, p_reserve boolean, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.add_team_player(p_team_id uuid, p_first_name text, p_last_name text, p_date_of_birth date, p_reserve boolean DEFAULT false, p_season_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_club uuid; v_first text := btrim(coalesce(p_first_name, '')); v_last text := btrim(coalesce(p_last_name, ''));
  v_name text; v_player uuid; v_tp uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if v_first = '' or v_last = '' then raise exception 'Enter a first name and surname'; end if;
  if p_date_of_birth is null then raise exception 'Enter a date of birth (the player uses it to sign up)'; end if;
  select t.club_id into v_club from public.teams t where t.id = p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;
  v_name := btrim(v_first || ' ' || v_last);
  select p.id into v_player from public.players p
  where p.club_id = v_club and lower(coalesce(p.first_name, '')) = lower(v_first)
    and lower(coalesce(p.last_name, '')) = lower(v_last)
  order by p.active desc, p.created_at limit 1;
  if v_player is null then
    insert into public.players(club_id, first_name, last_name, display_name, active)
    values (v_club, v_first, v_last, v_name, true) returning id into v_player;
  else
    update public.players set active = true, updated_at = now() where id = v_player;
  end if;
  select tp.id into v_tp from public.team_players tp
  where tp.team_id = p_team_id and tp.player_id = v_player and tp.season_id is not distinct from p_season_id limit 1;
  if v_tp is null then
    insert into public.team_players(team_id, player_id, season_id, active) values (p_team_id, v_player, p_season_id, true);
  else
    update public.team_players set active = true, updated_at = now() where id = v_tp;
  end if;
  perform public.give_player_portal_access(p_team_id, v_player, p_date_of_birth);
  if p_reserve then
    insert into public.team_guest_players(team_id, player_id) values (p_team_id, v_player) on conflict do nothing;
    insert into public.portal_player_limits(team_id, player_id, limited, updated_at) values (p_team_id, v_player, true, now())
    on conflict (team_id, player_id) do update set limited = true, updated_at = now();
  end if;
  return jsonb_build_object('ok', true, 'player_id', v_player, 'name', v_name);
end;
$function$
;

-- public.apply_monzo_payment(p_payment_id uuid)
CREATE OR REPLACE FUNCTION public.apply_monzo_payment(p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.monzo_payments;
  v_season uuid;
  v_charge integer;
  v_games integer;
  v_ref text;
  v_ids uuid[] := '{}';
  v_fx record;
begin
  select * into m from public.monzo_payments where id = p_payment_id for update;
  if m.id is null or m.status <> 'matched' or m.player_id is null then
    return jsonb_build_object('ok', false, 'reason', 'not_matched');
  end if;

  select s.season_id, s.amount_pence into v_season, v_charge
    from public.subs_settings s
   where s.team_id = m.team_id and s.active
   order by s.updated_at desc limit 1;
  if coalesce(v_charge, 0) <= 0 then return jsonb_build_object('ok', false, 'reason', 'no_charge'); end if;

  v_games := m.amount_pence / v_charge;
  if v_games < 1 then return jsonb_build_object('ok', false, 'reason', 'less_than_one_game'); end if;

  if not exists (select 1 from public.team_players tp
                  where tp.team_id = m.team_id and tp.season_id = v_season and tp.player_id = m.player_id) then
    return jsonb_build_object('ok', false, 'reason', 'player_not_in_season');
  end if;

  v_ref := lower(regexp_replace(coalesce(m.reference, ''), '[^A-Za-z0-9]', '', 'g'));

  -- If the game in the reference is already paid (a duplicate), the money goes on the next
  -- unpaid game instead (Adam, 5 Nov): the reference only picks a game while it is unpaid.
  for v_fx in
    with fx as (
      select f.id, f.opponent, f.kick_off,
             lower(coalesce(f.status, '')) in ('ft','full_time','completed','complete','finished') as is_final
        from public.fixtures f
       where f.team_id = m.team_id and f.season_id = v_season
         and lower(coalesce(f.status, '')) <> 'cancelled'
    ),
    open_fx as (   -- games this player has not paid for and are not N/A
      select fx.* from fx
       where not exists (select 1 from public.subs_payments sp where sp.fixture_id = fx.id and sp.player_id = m.player_id)
         and not exists (select 1 from public.subs_fixture_statuses st
                          where st.fixture_id = fx.id and st.player_id = m.player_id and st.status = 'na')
    ),
    owed as (      -- same "pairs" as get_subs_tracker_v2
      select o.id from open_fx o
       where (o.is_final and (exists (select 1 from public.match_lineups ml where ml.fixture_id = o.id and ml.player_id = m.player_id and ml.starter)
                           or exists (select 1 from public.substitutions su where su.fixture_id = o.id and su.player_on_id = m.player_id)))
          or (not o.is_final and exists (select 1 from public.match_squads ms where ms.fixture_id = o.id and ms.player_id = m.player_id and ms.selected))
          or exists (select 1 from public.subs_fixture_statuses st where st.fixture_id = o.id and st.player_id = m.player_id)
    ),
    ranked as (
      select o.id, o.opponent,
             case
               when length(regexp_replace(lower(coalesce(o.opponent, '')), '[^a-z0-9]', '', 'g')) >= 3
                and v_ref like '%' || regexp_replace(lower(o.opponent), '[^a-z0-9]', '', 'g') || 'subs%' then 1
               when o.id in (select id from owed) then 2
               when o.kick_off >= now() then 3
             end as tier,
             abs(extract(epoch from (coalesce(o.kick_off, now()) - m.received_at))) as distance,
             o.kick_off
        from open_fx o
    )
    select r.id, r.opponent from ranked r
     where r.tier is not null
     order by r.tier, case when r.tier = 1 then r.distance end, r.kick_off nulls last
     limit v_games
  loop
    delete from public.subs_fixture_statuses where fixture_id = v_fx.id and player_id = m.player_id;
    insert into public.subs_payments (club_id, team_id, season_id, fixture_id, player_id, amount_pence, method, note, paid_at)
    values (m.club_id, m.team_id, v_season, v_fx.id, m.player_id, v_charge, 'Monzo',
            'Paid for ' || v_fx.opponent || ' (Monzo)', m.received_at);
    v_ids := v_ids || v_fx.id;
  end loop;

  if cardinality(v_ids) = 0 then return jsonb_build_object('ok', false, 'reason', 'no_games_to_pay'); end if;

  update public.monzo_payments
     set status = 'applied', applied_fixture_ids = v_ids,
         leftover_pence = m.amount_pence - cardinality(v_ids) * v_charge, handled_at = now()
   where id = m.id;
  return jsonb_build_object('ok', true, 'games', cardinality(v_ids));
end;
$function$
;

-- public.apply_pending_team_access()
CREATE OR REPLACE FUNCTION public.apply_pending_team_access()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.team_memberships(team_id,user_id,role,permissions,active,player_id,access_level_id)
  select p.team_id,new.id,p.role,p.permissions,true,p.player_id,p.access_level_id
  from public.pending_team_access p
  where p.active
    and p.claimed_at is null
    and lower(p.email)=lower(new.email)
  on conflict(team_id,user_id) do update
    set role=excluded.role,
        permissions=excluded.permissions,
        player_id=coalesce(excluded.player_id,public.team_memberships.player_id),
        access_level_id=excluded.access_level_id,
        active=true,
        updated_at=now();

  update public.pending_team_access
  set claimed_at=now(),updated_at=now()
  where active and claimed_at is null and lower(email)=lower(new.email);

  return new;
end;
$function$
;

-- public.apply_subs_credit(p_team_id uuid, p_player_id uuid)
CREATE OR REPLACE FUNCTION public.apply_subs_credit(p_team_id uuid, p_player_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 v_balance integer; v_amount integer; v_club uuid; v_season uuid;
 v_fx record; v_applied integer:=0;
begin
 perform pg_advisory_xact_lock(hashtext(p_team_id::text),hashtext(p_player_id::text));
 select coalesce(sum(amount_pence),0)::int into v_balance
 from public.subs_credit_ledger where team_id=p_team_id and player_id=p_player_id;
 if v_balance<=0 then return 0; end if;
 select s.amount_pence,s.season_id,s.club_id into v_amount,v_season,v_club
 from public.subs_settings s where s.team_id=p_team_id and s.active
 order by s.updated_at desc limit 1;
 if coalesce(v_amount,0)<=0 then return 0; end if;
 for v_fx in
   select f.id,f.opponent,f.kick_off from public.fixtures f
   where f.team_id=p_team_id and f.season_id=v_season
     and lower(coalesce(f.status,''))<>'cancelled'
     and not exists (select 1 from public.subs_payments sp
                     where sp.fixture_id=f.id and sp.player_id=p_player_id)
     and not exists (select 1 from public.subs_fixture_statuses st
                     where st.fixture_id=f.id and st.player_id=p_player_id
                       and st.status in ('na','claimed_paid'))
     and (
       (lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished')
         and (exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=p_player_id and ml.starter)
             or exists(select 1 from public.substitutions su where su.fixture_id=f.id and su.player_on_id=p_player_id)))
       or
       (lower(coalesce(f.status,'')) not in ('ft','full_time','completed','complete','finished')
         and exists(select 1 from public.match_squads ms where ms.fixture_id=f.id and ms.player_id=p_player_id and ms.selected))
       or exists(select 1 from public.subs_fixture_statuses st
                 where st.fixture_id=f.id and st.player_id=p_player_id and st.status='not_paid')
     )
   order by f.kick_off nulls last,f.id
 loop
   exit when v_balance<v_amount;
   -- Pay only one charge per match. A previous payment or ledger debit blocks a repeat.
   if exists(select 1 from public.subs_credit_ledger l where l.team_id=p_team_id
      and l.player_id=p_player_id and l.usage_fixture_id=v_fx.id) then continue; end if;
   insert into public.subs_credit_ledger
     (club_id,team_id,season_id,player_id,fixture_id,usage_fixture_id,amount_pence,note)
   values(v_club,p_team_id,v_season,p_player_id,v_fx.id,v_fx.id,-v_amount,
          'Credit used: '||v_fx.opponent);
   delete from public.subs_fixture_statuses
    where fixture_id=v_fx.id and player_id=p_player_id and status='not_paid';
   insert into public.subs_payments
    (club_id,team_id,season_id,fixture_id,player_id,amount_pence,method,note,paid_at)
   values(v_club,p_team_id,v_season,v_fx.id,p_player_id,v_amount,'Credit',
          'Paid from existing player credit for '||v_fx.opponent,now());
   v_balance:=v_balance-v_amount; v_applied:=v_applied+1;
 end loop;
 return v_applied;
end;
$function$
;

-- public.apply_subs_min_minutes(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.apply_subs_min_minutes(p_fixture_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  f public.fixtures;
  v_club uuid;
  v_min integer;
  v_count integer := 0;
  p record;
  v_pay record;
begin
  select * into f from public.fixtures where id = p_fixture_id;
  if f.id is null or f.season_id is null then return 0; end if;
  if lower(coalesce(f.status, '')) not in ('ft','full_time','completed','complete','finished') then return 0; end if;
  select t.club_id into v_club from public.teams t where t.id = f.team_id;
  select coalesce(s.min_minutes, 20) into v_min from public.subs_settings s
   where s.team_id = f.team_id and s.active order by s.updated_at desc limit 1;
  v_min := coalesce(v_min, 20);

  for p in
    select x.player_id, public.subs_minutes_played(p_fixture_id, x.player_id) as mins
      from (select ml.player_id from public.match_lineups ml where ml.fixture_id = p_fixture_id and ml.starter
            union select s.player_on_id from public.substitutions s where s.fixture_id = p_fixture_id and s.player_on_id is not null
            union select st.player_id from public.subs_fixture_statuses st
                   where st.fixture_id = p_fixture_id and st.note = 'Auto: under minimum minutes') x
  loop
    if p.mins is not null and p.mins < v_min then
      -- A prepaid appearance below the limit becomes a real, auditable
      -- player credit. Never initiate a Monzo refund or a new transfer.
      for v_pay in
        select sp.* from public.subs_payments sp
        where sp.fixture_id=p_fixture_id and sp.player_id=p.player_id
        for update
      loop
        if v_pay.method='Credit' then
          -- The player did not owe for this match. Undo the previously
          -- spent credit so it becomes available again.
          delete from public.subs_payments where id=v_pay.id;
          delete from public.subs_credit_ledger
            where team_id=f.team_id and player_id=p.player_id
              and usage_fixture_id=p_fixture_id;
        else
          insert into public.subs_credit_ledger
            (club_id,team_id,season_id,player_id,fixture_id,origin_payment_id,amount_pence,note)
          values (v_pay.club_id,v_pay.team_id,v_pay.season_id,v_pay.player_id,p_fixture_id,
                  v_pay.id,v_pay.amount_pence,'No subs: under '||v_min||' minutes')
          on conflict (origin_payment_id) do nothing;
          delete from public.subs_payments where id=v_pay.id;
        end if;
      end loop;
      if not exists (select 1 from public.subs_fixture_statuses st
                     where st.fixture_id=p_fixture_id and st.player_id=p.player_id)
         and not exists (select 1 from public.subs_payments sp
                         where sp.fixture_id=p_fixture_id and sp.player_id=p.player_id)
      then
        insert into public.subs_fixture_statuses (club_id,team_id,season_id,fixture_id,player_id,status,note)
        values (v_club, f.team_id, f.season_id, p_fixture_id, p.player_id, 'na', 'Auto: under minimum minutes');
      end if;
      if exists (select 1 from public.subs_fixture_statuses st where st.fixture_id = p_fixture_id
                  and st.player_id = p.player_id and st.note = 'Auto: under minimum minutes') then
        v_count := v_count + 1;
      end if;
    else
      -- Now 20+ minutes (or no longer appeared): remove only our own automatic N/A.
      delete from public.subs_fixture_statuses st
       where st.fixture_id = p_fixture_id and st.player_id = p.player_id
         and st.status = 'na' and st.note = 'Auto: under minimum minutes';
    end if;
    perform public.apply_subs_credit(f.team_id,p.player_id);
  end loop;
  return v_count;
end;
$function$
;

-- public.assign_monzo_payment(p_payment_id uuid, p_player_id uuid, p_remember boolean)
CREATE OR REPLACE FUNCTION public.assign_monzo_payment(p_payment_id uuid, p_player_id uuid, p_remember boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare m public.monzo_payments; k text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into m from public.monzo_payments where id = p_payment_id;
  if m.id is null then raise exception 'Payment not found'; end if;
  if not public.can_manage_subs(m.team_id) then raise exception 'You do not have permission to manage subs'; end if;
  if m.status = 'applied' then raise exception 'This payment has already been applied'; end if;
  if not exists (select 1 from public.team_players where team_id = m.team_id and player_id = p_player_id) then
    raise exception 'That player is not in this team';
  end if;
  update public.monzo_payments set player_id = p_player_id, match_method = 'manual', status = 'matched'
   where id = p_payment_id;
  if coalesce(p_remember, false) then
    foreach k in array m.payer_keys loop
      insert into public.monzo_payer_aliases (team_id, player_id, match_key, label, created_by)
      values (m.team_id, p_player_id, k, coalesce(m.payer_name, 'Unknown payer'), auth.uid())
      on conflict (team_id, match_key) do update set player_id = excluded.player_id, label = excluded.label;
    end loop;
  end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.calculate_player_fixture_minutes(p_fixture_id uuid, p_player_id uuid, p_match_minutes integer)
CREATE OR REPLACE FUNCTION public.calculate_player_fixture_minutes(p_fixture_id uuid, p_player_id uuid, p_match_minutes integer)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
with
cfg as (
  select greatest(1,coalesce(p_match_minutes,90))::integer as match_minutes
),
red_point as (
  select
    greatest(0,least((select match_minutes from cfg),coalesce(me.minute,0)))::integer as event_minute,
    greatest(0,coalesce(me.stoppage_minute,0))::integer as stoppage_min,
    me.created_at as event_at,
    me.id::text as event_id
  from public.match_events me
  where me.fixture_id=p_fixture_id
    and me.player_id=p_player_id
    and lower(coalesce(me.event_type,'')) in ('red','red_card')
  order by coalesce(me.minute,0),coalesce(me.stoppage_minute,0),me.created_at,me.id
  limit 1
),
ons as (
  select 0::integer as event_minute,0::integer as stoppage_min,'-infinity'::timestamptz as event_at,''::text as event_id
  where exists (
    select 1 from public.match_lineups ml
    where ml.fixture_id=p_fixture_id and ml.player_id=p_player_id and ml.starter
  )
  union all
  select
    greatest(0,least((select match_minutes from cfg),coalesce(s.minute,0)))::integer,
    greatest(0,coalesce(s.stoppage_minute,0))::integer,
    s.created_at,
    s.id::text
  from public.substitutions s
  where s.fixture_id=p_fixture_id and s.player_on_id=p_player_id
    and not exists (
      select 1 from red_point r
      where (coalesce(s.minute,0),coalesce(s.stoppage_minute,0),s.created_at,s.id::text)
            >= (r.event_minute,r.stoppage_min,r.event_at,r.event_id)
    )
),
offs as (
  select
    greatest(0,least((select match_minutes from cfg),coalesce(s.minute,0)))::integer as event_minute,
    greatest(0,coalesce(s.stoppage_minute,0))::integer as stoppage_min,
    s.created_at as event_at,
    s.id::text as event_id
  from public.substitutions s
  where s.fixture_id=p_fixture_id and s.player_off_id=p_player_id
  union all
  select event_minute,stoppage_min,event_at,event_id from red_point
),
intervals as (
  select
    i.event_minute as start_minute,
    coalesce((
      select o.event_minute
      from offs o
      where (o.event_minute,o.stoppage_min,o.event_at,o.event_id)
          > (i.event_minute,i.stoppage_min,i.event_at,i.event_id)
      order by o.event_minute,o.stoppage_min,o.event_at,o.event_id
      limit 1
    ),(select match_minutes from cfg)) as end_minute
  from ons i
)
select coalesce(sum(greatest(0,end_minute-start_minute)),0)::integer
from intervals;
$function$
;

-- public.can_access_club(p_club_id uuid)
CREATE OR REPLACE FUNCTION public.can_access_club(p_club_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and (
    public.is_platform_admin()
    or exists (
      select 1
      from public.club_memberships cm
      where cm.club_id = p_club_id
        and cm.user_id = auth.uid()
        and cm.active
    )
    or exists (
      select 1
      from public.teams t
      join public.team_memberships tm on tm.team_id = t.id
      where t.club_id = p_club_id
        and tm.user_id = auth.uid()
        and tm.active
    )
  );
$function$
;

-- public.can_access_fixture(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.can_access_fixture(p_fixture_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
    from public.fixtures f
    where f.id = p_fixture_id
      and public.can_access_team(f.team_id)
  );
$function$
;

-- public.can_access_player(p_player_id uuid)
CREATE OR REPLACE FUNCTION public.can_access_player(p_player_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
    from public.players p
    where p.id = p_player_id
      and (
        public.is_platform_admin()
        or exists (
          select 1
          from public.club_memberships cm
          where cm.club_id = p.club_id
            and cm.user_id = auth.uid()
            and cm.active
        )
        or public.can_manage_players_in_club(p.club_id)
        or exists (
          select 1
          from public.team_players tp
          join public.team_memberships tm on tm.team_id = tp.team_id
          where tp.player_id = p.id
            and tp.active
            and tm.user_id = auth.uid()
            and tm.active
        )
      )
  );
$function$
;

-- public.can_access_team(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_access_team(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
AS $function$
  select auth.uid() is not null and (
    public.is_platform_admin()
    or exists (
      select 1
      from public.team_memberships tm
      where tm.team_id = p_team_id
        and tm.user_id = auth.uid()
        and tm.active
    )
    or exists (
      select 1
      from public.teams t
      join public.club_memberships cm on cm.club_id = t.club_id
      where t.id = p_team_id
        and cm.user_id = auth.uid()
        and cm.active
        and cm.role = 'owner'
    )
  );
$function$
;

-- public.can_manage_access(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_access(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.team_has_capability(p_team_id,'access');
$function$
;

-- public.can_manage_club(p_club_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_club(p_club_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and (
    public.is_platform_admin()
    or exists (
      select 1
      from public.club_memberships cm
      where cm.club_id = p_club_id
        and cm.user_id = auth.uid()
        and cm.active
        and cm.role in ('owner','club_admin')
    )
  );
$function$
;

-- public.can_manage_club_branding(p_club_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_club_branding(p_club_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and (
    public.can_manage_club(p_club_id)
    or exists (
      select 1
      from public.teams t
      where t.club_id=p_club_id
        and public.can_manage_team(t.id)
    )
  );
$function$
;

-- public.can_manage_fixtures(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_fixtures(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.team_has_capability(p_team_id,'fixtures'); $function$
;

-- public.can_manage_match(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_match(p_fixture_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
    from public.fixtures f
    where f.id = p_fixture_id
      and public.team_has_capability(f.team_id,'match')
  );
$function$
;

-- public.can_manage_players(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_players(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.team_has_capability(p_team_id,'players'); $function$
;

-- public.can_manage_players_in_club(p_club_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_players_in_club(p_club_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and (
    public.can_manage_club(p_club_id)
    or exists (
      select 1
      from public.teams t
      where t.club_id = p_club_id
        and public.can_manage_players(t.id)
    )
  );
$function$
;

-- public.can_manage_subs(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_subs(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.team_has_capability(p_team_id,'subs'); $function$
;

-- public.can_manage_team(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_team(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.team_has_capability(p_team_id,'settings'); $function$
;

-- public.can_manage_voting(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.can_manage_voting(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select public.team_has_capability(p_team_id,'voting'); $function$
;

-- public.cancel_team_access_invite(p_team_id uuid, p_pending_id uuid)
CREATE OR REPLACE FUNCTION public.cancel_team_access_invite(p_team_id uuid, p_pending_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  update public.pending_team_access
  set active=false,updated_at=now()
  where id=p_pending_id and team_id=p_team_id and claimed_at is null;
  return found;
end;
$function$
;

-- public.claim_team_invite_link(p_token text)
CREATE OR REPLACE FUNCTION public.claim_team_invite_link(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.claim_team_invite_link_for_user(p_token, auth.uid());
end;
$function$
;

-- public.claim_team_invite_link_for_user(p_token text, p_user_id uuid)
CREATE OR REPLACE FUNCTION public.claim_team_invite_link_for_user(p_token text, p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_link public.team_invite_links%rowtype;
  v_permissions text[];
begin
  if p_user_id is null then raise exception 'Authentication required'; end if;

  select * into v_link from public.team_invite_links
  where token_hash = encode(digest(coalesce(p_token, ''), 'sha256'), 'hex')
  for update;
  if not found then raise exception 'This invite link is not valid.'; end if;
  if v_link.used_at is not null then raise exception 'This invite link has already been used. Ask for a new one.'; end if;
  if v_link.expires_at < now() then raise exception 'This invite link has expired. Ask for a new one.'; end if;

  select permissions into v_permissions from public.team_access_levels
  where id = v_link.access_level_id and team_id = v_link.team_id and active;
  if not found then raise exception 'The access level for this invite no longer exists.'; end if;

  insert into public.team_memberships(team_id, user_id, role, permissions, active, access_level_id)
  values (v_link.team_id, p_user_id, v_link.role, coalesce(v_permissions, '{}'::text[]), true, v_link.access_level_id)
  on conflict (team_id, user_id) do update
    set role = excluded.role,
        permissions = excluded.permissions,
        access_level_id = excluded.access_level_id,
        active = true,
        updated_at = now();

  update public.team_invite_links set used_at = now(), used_by = p_user_id where id = v_link.id;

  return jsonb_build_object('team_id', v_link.team_id);
end;
$function$
;

-- public.create_team_invite_link(p_team_id uuid, p_access_level_id uuid)
CREATE OR REPLACE FUNCTION public.create_team_invite_link(p_team_id uuid, p_access_level_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_level public.team_access_levels%rowtype;
  v_role text;
  v_token text;
  v_expires timestamptz := now() + interval '7 days';
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;

  select * into v_level from public.team_access_levels
  where id = p_access_level_id and team_id = p_team_id and active;
  if not found then raise exception 'Access level not found'; end if;

  -- Same mapping the Access Management page already uses.
  v_role := case when v_level.name = 'Manager' then 'manager' else 'coach' end;

  v_token := translate(encode(gen_random_bytes(18), 'base64'), '+/=', '-_');

  insert into public.team_invite_links(team_id, access_level_id, role, token_hash, created_by, expires_at)
  values (p_team_id, p_access_level_id, v_role, encode(digest(v_token, 'sha256'), 'hex'), auth.uid(), v_expires);

  return jsonb_build_object('token', v_token, 'expires_at', v_expires, 'level_name', v_level.name);
end;
$function$
;

-- public.delete_match_event(p_fixture_id uuid, p_event_id uuid)
CREATE OR REPLACE FUNCTION public.delete_match_event(p_fixture_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_score jsonb;
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  delete from public.match_events
   where id=p_event_id and fixture_id=p_fixture_id;

  select jsonb_build_object(
    'home_score',ms.home_score,
    'away_score',ms.away_score,
    'updated_at',ms.updated_at
  ) into v_score
  from public.match_states ms
  where ms.fixture_id=p_fixture_id;

  return coalesce(v_score,'{}'::jsonb);
end;
$function$
;

-- public.delete_match_substitution(p_fixture_id uuid, p_substitution_id uuid)
CREATE OR REPLACE FUNCTION public.delete_match_substitution(p_fixture_id uuid, p_substitution_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz := clock_timestamp();
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  delete from public.substitutions
   where id=p_substitution_id and fixture_id=p_fixture_id;

  update public.match_states
     set updated_at=v_now
   where fixture_id=p_fixture_id;

  return jsonb_build_object('updated_at',v_now);
end;
$function$
;

-- public.delete_team_access_level(p_team_id uuid, p_level_id uuid)
CREATE OR REPLACE FUNCTION public.delete_team_access_level(p_team_id uuid, p_level_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  if exists(select 1 from public.team_memberships where team_id=p_team_id and access_level_id=p_level_id) then
    raise exception 'This access level is assigned to a user';
  end if;
  if exists(select 1 from public.pending_team_access where team_id=p_team_id and access_level_id=p_level_id and active and claimed_at is null) then
    raise exception 'This access level is used by a pending invite';
  end if;
  delete from public.team_access_levels where id=p_level_id and team_id=p_team_id;
  return found;
end;
$function$
;

-- public.dev_create_team(p_club_name text, p_team_name text, p_season_label text, p_age_group text, p_gender text, p_match_format text)
CREATE OR REPLACE FUNCTION public.dev_create_team(p_club_name text, p_team_name text, p_season_label text, p_age_group text, p_gender text, p_match_format text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_club public.clubs;
  v_team public.teams;
  v_club_slug text;
  v_team_slug text;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if not exists (
    select 1 from public.club_memberships
    where user_id=v_uid and active=true and role in ('owner','club_admin')
  ) then raise exception 'Developer/admin access required'; end if;
  if nullif(trim(p_club_name),'') is null or nullif(trim(p_team_name),'') is null then raise exception 'Club and team names are required'; end if;
  if p_match_format not in ('5-a-side','7-a-side','9-a-side','11-a-side') then raise exception 'Invalid match format'; end if;
  v_club_slug := trim(both '-' from regexp_replace(lower(trim(p_club_name)),'[^a-z0-9]+','-','g'));
  v_team_slug := trim(both '-' from regexp_replace(lower(trim(p_team_name)),'[^a-z0-9]+','-','g'));
  select * into v_club from public.clubs where slug=v_club_slug limit 1;
  if v_club.id is null then
    insert into public.clubs(name,slug,short_name,active)
    values(trim(p_club_name),v_club_slug,trim(p_club_name),true) returning * into v_club;
  end if;
  insert into public.club_memberships(club_id,user_id,role,permissions,active)
  values(v_club.id,v_uid,'owner',array['match','dashboard','subs_admin'],true)
  on conflict(club_id,user_id) do update set active=true;
  insert into public.seasons(club_id,label,active)
  values(v_club.id,trim(p_season_label),true)
  on conflict(club_id,label) do update set active=true;
  insert into public.teams(club_id,name,slug,season_label,age_group,gender,match_format,active)
  values(v_club.id,trim(p_team_name),v_team_slug,trim(p_season_label),p_age_group,p_gender,p_match_format,true)
  returning * into v_team;
  insert into public.team_memberships(team_id,user_id,role,permissions,active)
  values(v_team.id,v_uid,'team_admin',array['match','dashboard','subs_admin'],true)
  on conflict(team_id,user_id) do update set active=true;
  return jsonb_build_object('club_id',v_club.id,'club_name',v_club.name,'team_id',v_team.id,'team_name',v_team.name,'match_format',v_team.match_format);
end $function$
;

-- public.finish_monzo_payment(p_payment_id uuid, p_status text, p_fixture_ids uuid[], p_leftover_pence integer)
CREATE OR REPLACE FUNCTION public.finish_monzo_payment(p_payment_id uuid, p_status text, p_fixture_ids uuid[] DEFAULT '{}'::uuid[], p_leftover_pence integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_status not in ('applied', 'ignored') then raise exception 'Invalid status'; end if;
  select team_id into v_team from public.monzo_payments where id = p_payment_id;
  if v_team is null then raise exception 'Payment not found'; end if;
  if not public.can_manage_subs(v_team) then raise exception 'You do not have permission to manage subs'; end if;
  update public.monzo_payments
     set status = p_status, applied_fixture_ids = coalesce(p_fixture_ids, '{}'),
         leftover_pence = greatest(coalesce(p_leftover_pence, 0), 0), handled_by = auth.uid(), handled_at = now()
   where id = p_payment_id and status in ('unmatched', 'matched');
  if not found then raise exception 'This payment has already been handled'; end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.get_my_player_portal()
CREATE OR REPLACE FUNCTION public.get_my_player_portal()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res jsonb := public.get_my_player_portal_base();
  v_team uuid := nullif(v_res #>> '{team,id}','')::uuid;
  v_player uuid := nullif(v_res #>> '{player,id}','')::uuid;
begin
  if v_res is not null and exists (select 1 from public.portal_player_limits l where l.team_id=v_team and l.player_id=v_player and l.limited) then
    v_res := jsonb_set(v_res,'{recent_fixtures}',coalesce((
      select jsonb_agg(f order by f->>'kick_off' desc)
      from jsonb_array_elements(v_res->'recent_fixtures') f
      where exists (select 1 from public.match_squads ms where ms.fixture_id=(f->>'id')::uuid and ms.player_id=v_player and ms.selected)
         or exists (select 1 from public.portal_fixture_invites i where i.fixture_id=(f->>'id')::uuid and i.player_id=v_player)
    ),'[]'::jsonb));
  end if;
  if v_res is null or v_team is null or v_player is null then return v_res; end if;
 return v_res || jsonb_build_object('achievement_stats',(with played as (
 select f.id,f.season_id,f.kick_off,case when lower(f.venue)='away' then f.home_score else f.away_score end conceded
 from public.fixtures f where f.team_id=v_team and f.include_in_stats and lower(f.status) in ('ft','full_time','completed','complete','finished')
 and (exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=v_player and ml.starter) or exists(select 1 from public.substitutions su where su.fixture_id=f.id and su.player_on_id=v_player))
), season_counts as (
 select season_id,count(*)::int apps from played group by season_id
), historical_counts as (
 select coalesce(sum(greatest(coalesce(sc.apps,0),coalesce(snap.appearances,0))),0)::int apps
 from public.seasons se left join season_counts sc on sc.season_id=se.id
 left join public.player_season_snapshots snap on snap.season_id=se.id and snap.team_id=v_team and snap.player_id=v_player
 where se.id is distinct from (v_res #>> '{season,id}')::uuid and (sc.season_id is not null or snap.season_id is not null)
), streaks as (
 select conceded,count(*) filter(where conceded is distinct from 0) over(order by kick_off,id) grp from played where season_id=(v_res #>> '{season,id}')::uuid
), streak_max as (select coalesce(max(n),0)::int n from (select count(*) n from streaks where conceded=0 group by grp) a)
 select jsonb_build_object(
 'career_appearances',(select apps from historical_counts)+(select count(*) from played where season_id=(v_res #>> '{season,id}')::uuid),
 'clean_sheets',(select count(*) from played where season_id=(v_res #>> '{season,id}')::uuid and conceded=0),
 'clean_sheet_streak',(select n from streak_max),
 'max_goals_in_match',coalesce((select max(n) from (select count(*) n from public.match_events me join public.fixtures f on f.id=me.fixture_id where f.team_id=v_team and f.season_id=(v_res #>> '{season,id}')::uuid and f.include_in_stats and lower(f.status) in ('ft','full_time','completed','complete','finished') and lower(me.event_type)='goal' and me.team_side='us' and me.player_id=v_player group by f.id) g),0)
 )));
end;
$function$
;

-- public.get_my_player_portal_base()
CREATE OR REPLACE FUNCTION public.get_my_player_portal_base()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user uuid:=auth.uid();
  v_team uuid;
  v_player uuid;
  v_club uuid;
  v_season uuid;
  v_match_minutes integer:=90;
  v_cfg public.subs_settings%rowtype;
  v_result jsonb;
begin
  if v_user is null then raise exception 'Not signed in'; end if;

  select tm.team_id,tm.player_id,t.club_id,s.id
  into v_team,v_player,v_club,v_season
  from public.team_memberships tm
  join public.teams t on t.id=tm.team_id
  left join public.seasons s on s.club_id=t.club_id and s.active
  where tm.user_id=v_user and tm.active and tm.player_id is not null
  order by tm.updated_at desc
  limit 1;

  if v_player is null then raise exception 'No player profile is linked to this account yet'; end if;

  select greatest(1,coalesce(ts.period_count,2))*greatest(1,coalesce(ts.period_minutes,45))
  into v_match_minutes
  from public.team_settings ts where ts.team_id=v_team;
  v_match_minutes:=coalesce(v_match_minutes,90);

  select * into v_cfg from public.subs_settings
  where team_id=v_team and season_id=v_season and active
  order by updated_at desc limit 1;

  with final_fixtures as (
    select f.* from public.fixtures f
    where f.team_id=v_team and (v_season is null or f.season_id=v_season)
      and lower(f.status) in ('ft','full_time','completed','complete','finished')
  ), app_fixtures as (
    select distinct x.fixture_id from (
      select ml.fixture_id from public.match_lineups ml join final_fixtures f on f.id=ml.fixture_id where ml.player_id=v_player and ml.starter
      union all
      select s.fixture_id from public.substitutions s join final_fixtures f on f.id=s.fixture_id where s.player_on_id=v_player
    ) x
  ), player_matches as (
    select f.id,
      exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=v_player and ml.starter) as starter,
      public.calculate_player_fixture_minutes(f.id,v_player,v_match_minutes) as minutes
    from final_fixtures f
    where exists(select 1 from app_fixtures a where a.fixture_id=f.id)
  ), pstats as (
    select count(*)::int appearances,
      count(*) filter(where starter)::int starts,
      coalesce(sum(minutes),0)::int minutes
    from player_matches
  ), events as (
    select
      count(*) filter(where lower(me.event_type)='goal' and me.player_id=v_player)::int goals,
      count(*) filter(where lower(me.event_type)='goal' and me.related_player_id=v_player)::int assists,
      count(*) filter(where lower(me.event_type) in ('yellow','yellow_card') and me.player_id=v_player)::int yellows,
      count(*) filter(where lower(me.event_type) in ('red','red_card') and me.player_id=v_player)::int reds
    from public.match_events me join final_fixtures f on f.id=me.fixture_id
  ), paid as (
    select coalesce(sum(amount_pence),0)::int amount_paid
    from public.subs_payments
    where team_id=v_team and (v_season is null or season_id=v_season) and player_id=v_player
  ), vote as (
    select ve.id,ve.title,ve.closes_at,
      exists(select 1 from public.voting_ballots vb where vb.event_id=ve.id and vb.voter_user_id=v_user) already_voted
    from public.voting_events ve
    where ve.team_id=v_team and ve.status='open' and (ve.opens_at is null or ve.opens_at<=now()) and (ve.closes_at is null or ve.closes_at>now())
    order by ve.created_at desc limit 1
  ), oriented as (
    select f.*,
      case when lower(f.venue)='away' then f.away_score else f.home_score end as our_score,
      case when lower(f.venue)='away' then f.home_score else f.away_score end as their_score
    from final_fixtures f
  )
  select jsonb_build_object(
    'club',jsonb_build_object('id',c.id,'name',c.name,'short_name',c.short_name,'primary_colour',c.primary_colour),
    'team',jsonb_build_object('id',t.id,'name',t.name,'badge_url',t.badge_url,'season_label',t.season_label),
    'season',jsonb_build_object('id',se.id,'label',se.label),
    'player',jsonb_build_object('id',p.id,'name',p.display_name,'shirt_number',p.shirt_number,'position',p.preferred_position),
    'stats',jsonb_build_object('appearances',ps.appearances,'starts',ps.starts,'minutes',ps.minutes,'goals',ev.goals,'assists',ev.assists,'yellows',ev.yellows,'reds',ev.reds),
    'subs',jsonb_build_object(
      'charge_model',coalesce(v_cfg.charge_model,'per_game'),
      'charge_amount_pence',coalesce(v_cfg.amount_pence,0),
      'amount_due_pence',case when v_cfg.charge_model='annual' then coalesce(v_cfg.amount_pence,0) else ps.appearances*coalesce(v_cfg.amount_pence,0) end,
      'amount_paid_pence',pd.amount_paid,
      'outstanding_pence',greatest(0,(case when v_cfg.charge_model='annual' then coalesce(v_cfg.amount_pence,0) else ps.appearances*coalesce(v_cfg.amount_pence,0) end)-pd.amount_paid)
    ),
    'vote',(select to_jsonb(v) from vote v),
    'recent_fixtures',coalesce((select jsonb_agg(to_jsonb(q) order by case when lower(q.status) in ('ft','full_time','completed','complete','finished') then 0 else 1 end, case when lower(q.status) in ('ft','full_time','completed','complete','finished') then q.kick_off end desc nulls last, q.kick_off asc nulls last, q.id) from (
      select f.id,f.opponent,f.venue,f.competition,f.kick_off,f.status,f.home_score,f.away_score
      from public.fixtures f where f.team_id=v_team and (v_season is null or f.season_id=v_season)
    ) q),'[]'::jsonb),
    'team_stats',jsonb_build_object(
      'games',(select count(*) from oriented),
      'wins',(select count(*) from oriented where our_score>their_score),
      'draws',(select count(*) from oriented where our_score=their_score),
      'losses',(select count(*) from oriented where our_score<their_score),
      'goals_for',(select coalesce(sum(our_score),0) from oriented),
      'goals_against',(select coalesce(sum(their_score),0) from oriented)
    )
  ) into v_result
  from public.players p
  join public.teams t on t.id=v_team
  join public.clubs c on c.id=v_club
  join public.seasons se on se.id=v_season
  cross join pstats ps cross join events ev cross join paid pd
  where p.id=v_player;

  return v_result;
end;
$function$
;

-- public.get_my_subs_credit()
CREATE OR REPLACE FUNCTION public.get_my_subs_credit()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid;v_player uuid;
begin
 if auth.uid() is null then raise exception 'Not signed in';end if;
 select team_id,player_id into v_team,v_player from public.team_memberships
 where user_id=auth.uid() and active and player_id is not null order by updated_at desc limit 1;
 if v_player is null then raise exception 'Player not linked';end if;
 return public.subs_player_credit_snapshot(v_team,v_player);
end;
$function$
;

-- public.get_portal_limits(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.get_portal_limits(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  return jsonb_build_object(
    'limited', coalesce((select jsonb_agg(player_id) from public.portal_player_limits where team_id = p_team_id and limited), '[]'::jsonb),
    'invites', coalesce((select jsonb_agg(jsonb_build_object('fixture_id', fixture_id, 'player_id', player_id)) from public.portal_fixture_invites where team_id = p_team_id), '[]'::jsonb));
end;
$function$
;

-- public.get_private_voting_season_report(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.get_private_voting_season_report(p_team_id uuid, p_season_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowed_user uuid;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select ts.voting_private_report_user_id into v_allowed_user
  from public.team_settings ts
  where ts.team_id=p_team_id;

  if v_allowed_user is null or v_allowed_user<>(select auth.uid()) then
    raise exception 'This voting report is private';
  end if;

  with events as (
    select ve.id,ve.fixture_id,ve.template_id,f.kick_off
    from public.voting_events ve
    join public.fixtures f on f.id=ve.fixture_id
    where ve.team_id=p_team_id and f.season_id=p_season_id
  ),
  pom_question as (
    select e.id event_id,q.id question_id
    from events e
    cross join lateral (
      select q.id
      from public.voting_questions q
      where q.template_id=e.template_id and q.question_type='ranked'
      order by
        case when lower(q.title) like '%player%match%' or lower(q.title) like '%man%match%' or lower(q.title) like '%motm%' then 0 else 1 end,
        q.sort_order
      limit 1
    ) q
  ),
  dotd_question as (
    select e.id event_id,q.id question_id
    from events e
    cross join lateral (
      select q.id
      from public.voting_questions q
      where q.template_id=e.template_id and q.question_type='single'
      order by
        case when lower(q.title) like '%dick%day%' or lower(q.title) like '%dotd%' then 0 else 1 end,
        q.sort_order
      limit 1
    ) q
  ),
  pom as (
    select b.event_id,s.player_id,p.display_name,
           coalesce(sum(s.points),0)::numeric total_points,
           count(*) filter(where s.rank=1)::int first_votes,
           count(*) filter(where s.rank=2)::int second_votes,
           count(*) filter(where s.rank=3)::int third_votes
    from public.voting_ballots b
    join pom_question pq on pq.event_id=b.event_id
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=pq.question_id
    join public.players p on p.id=s.player_id
    group by b.event_id,s.player_id,p.display_name
  ),
  pom_winners as (
    select x.event_id,x.player_id
    from (
      select pom.*,
             row_number() over(
               partition by event_id
               order by total_points desc,first_votes desc,second_votes desc,third_votes desc,display_name
             ) rn
      from pom
    ) x
    where x.rn=1
  ),
  dotd as (
    select b.event_id,s.player_id,p.display_name,count(*)::int votes
    from public.voting_ballots b
    join dotd_question dq on dq.event_id=b.event_id
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=dq.question_id
    join public.players p on p.id=s.player_id
    group by b.event_id,s.player_id,p.display_name
  ),
  dotd_winners as (
    select x.event_id,x.player_id
    from (
      select dotd.*,dense_rank() over(partition by event_id order by votes desc) rn
      from dotd
    ) x
    where x.rn=1
  ),
  season_fixtures as (
    select f.id
    from public.fixtures f
    where f.team_id=p_team_id and f.season_id=p_season_id
      and lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished')
  ),
  appearances as (
    select ml.fixture_id,ml.player_id
    from public.match_lineups ml join season_fixtures f on f.id=ml.fixture_id
    where ml.starter
    union
    select s.fixture_id,s.player_on_id
    from public.substitutions s join season_fixtures f on f.id=s.fixture_id
    where s.player_on_id is not null
    union
    select s.fixture_id,s.player_off_id
    from public.substitutions s join season_fixtures f on f.id=s.fixture_id
    where s.player_off_id is not null
  ),
  roster as (
    select p.id player_id,p.display_name
    from public.team_players tp
    join public.players p on p.id=tp.player_id
    where tp.team_id=p_team_id and tp.season_id=p_season_id
    union
    select p.player_id,p.display_name from pom p
    union
    select d.player_id,d.display_name from dotd d
  ),
  points_total as (
    select player_id,sum(total_points)::numeric total_points
    from pom group by player_id
  ),
  app_total as (
    select player_id,count(distinct fixture_id)::int games_played
    from appearances group by player_id
  ),
  motm_total as (
    select player_id,count(*)::int motm_awards
    from pom_winners group by player_id
  ),
  dotd_total as (
    select player_id,count(*)::int dotd_awards
    from dotd_winners group by player_id
  ),
  rows as (
    select r.player_id,r.display_name,
           coalesce(pt.total_points,0)::numeric total_points,
           coalesce(at.games_played,0)::int games_played,
           case when coalesce(at.games_played,0)>0
             then round(coalesce(pt.total_points,0)/at.games_played,2)
             else 0::numeric
           end points_per_game,
           coalesce(mt.motm_awards,0)::int motm_awards,
           coalesce(dt.dotd_awards,0)::int dotd_awards
    from roster r
    left join points_total pt on pt.player_id=r.player_id
    left join app_total at on at.player_id=r.player_id
    left join motm_total mt on mt.player_id=r.player_id
    left join dotd_total dt on dt.player_id=r.player_id
  )
  select jsonb_build_object(
    'season',(select jsonb_build_object('id',s.id,'label',s.label) from public.seasons s where s.id=p_season_id),
    'matches_with_votes',(select count(*) from events),
    'ballots',(select count(*) from public.voting_ballots b where b.event_id in (select id from events)),
    'players',coalesce((
      select jsonb_agg(jsonb_build_object(
        'player_id',r.player_id,'name',r.display_name,
        'total_points',r.total_points,'games_played',r.games_played,
        'points_per_game',r.points_per_game,
        'motm_awards',r.motm_awards,'dotd_awards',r.dotd_awards
      ) order by r.total_points desc,r.motm_awards desc,r.points_per_game desc,r.display_name)
      from rows r
    ),'[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$function$
;

-- public.get_subs_dashboard(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.get_subs_dashboard(p_team_id uuid, p_season_id uuid)
 RETURNS TABLE(player_id uuid, display_name text, shirt_number integer, appearances bigint, amount_due_pence bigint, amount_paid_pence bigint, outstanding_pence bigint, charge_model text, charge_amount_pence integer, currency text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.can_manage_subs(p_team_id) then
    raise exception 'Not authorised for this team';
  end if;

  return query
  with cfg as (
    select ss.charge_model,ss.amount_pence,ss.currency
    from public.subs_settings ss
    where ss.team_id=p_team_id and ss.season_id=p_season_id and ss.active
    order by ss.updated_at desc limit 1
  ), roster as (
    select tp.player_id,p.display_name,p.shirt_number
    from public.team_players tp join public.players p on p.id=tp.player_id
    where tp.team_id=p_team_id and tp.season_id=p_season_id and tp.active and p.active
  ), final_fixtures as (
    select f.id from public.fixtures f
    where f.team_id=p_team_id and f.season_id=p_season_id
      and lower(f.status) in ('ft','full_time','completed','complete','finished')
  ), apps as (
    select r.player_id,count(distinct x.fixture_id)::bigint appearances
    from roster r
    left join (
      select ml.fixture_id,ml.player_id from public.match_lineups ml join final_fixtures ff on ff.id=ml.fixture_id where ml.starter
      union
      select s.fixture_id,s.player_on_id from public.substitutions s join final_fixtures ff on ff.id=s.fixture_id where s.player_on_id is not null
    ) x on x.player_id=r.player_id
    group by r.player_id
  ), paid as (
    select sp.player_id,coalesce(sum(sp.amount_pence),0)::bigint paid
    from public.subs_payments sp
    where sp.team_id=p_team_id and sp.season_id=p_season_id
    group by sp.player_id
  )
  select r.player_id,r.display_name,r.shirt_number,a.appearances,
    case when c.charge_model='annual' then c.amount_pence::bigint else (a.appearances*c.amount_pence)::bigint end,
    coalesce(pd.paid,0)::bigint,
    greatest(0,(case when c.charge_model='annual' then c.amount_pence::bigint else (a.appearances*c.amount_pence)::bigint end)-coalesce(pd.paid,0))::bigint,
    c.charge_model,c.amount_pence,c.currency
  from roster r cross join cfg c
  join apps a on a.player_id=r.player_id
  left join paid pd on pd.player_id=r.player_id
  order by r.display_name;
end;
$function$
;

-- public.get_subs_tracker_v2(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.get_subs_tracker_v2(p_team_id uuid, p_season_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cfg public.subs_settings%rowtype;
  v_template text;
  v_amount integer;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_subs(p_team_id) then raise exception 'You do not have Subs Admin permission'; end if;

  select * into v_cfg
  from public.subs_settings ss
  where ss.team_id=p_team_id and ss.season_id=p_season_id and ss.active
  order by ss.updated_at desc limit 1;

  if v_cfg.id is null then
    raise exception 'No active subs configuration';
  end if;

  v_template:=v_cfg.payment_url_template;
  v_amount:=coalesce(v_cfg.amount_pence,0);

  with
  roster as (
    select p.id player_id,p.display_name,p.shirt_number
    from public.team_players tp
    join public.players p on p.id=tp.player_id
    where tp.team_id=p_team_id and tp.season_id=p_season_id
      and tp.active and p.active
  ),
  fx as (
    select f.id,f.opponent,f.venue,f.competition,f.kick_off,f.status,f.include_in_stats,
      lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished') as is_final
    from public.fixtures f
    where f.team_id=p_team_id and f.season_id=p_season_id
      and lower(coalesce(f.status,'')) <> 'cancelled'
  ),
  played as (
    select distinct ml.fixture_id,ml.player_id
    from public.match_lineups ml join fx f on f.id=ml.fixture_id and f.is_final
    where ml.starter
    union
    select distinct s.fixture_id,s.player_on_id
    from public.substitutions s join fx f on f.id=s.fixture_id and f.is_final
    where s.player_on_id is not null
  ),
  selected_squad as (
    select distinct ms.fixture_id,ms.player_id
    from public.match_squads ms join fx f on f.id=ms.fixture_id and not f.is_final
    where ms.selected
  ),
  explicit as (
    select s.fixture_id,s.player_id,s.status
    from public.subs_fixture_statuses s
    where s.team_id=p_team_id and s.season_id=p_season_id
  ),
  paid as (
    select sp.fixture_id,sp.player_id,sp.id payment_id,sp.amount_pence,sp.paid_at
    from public.subs_payments sp
    where sp.team_id=p_team_id and sp.season_id=p_season_id
      and sp.fixture_id is not null
  ),
  pairs as (
    select fixture_id,player_id from played
    union select fixture_id,player_id from selected_squad
    union select fixture_id,player_id from explicit
    union select fixture_id,player_id from paid
  ),
  states as (
    select pr.fixture_id,pr.player_id,r.display_name,r.shirt_number,
      case
        when pd.payment_id is not null then 'Confirmed Paid'
        when ex.status='claimed_paid' then 'Claims Paid'
        when ex.status='not_paid' then 'Not Paid'
        when ex.status='na' then 'N/A'
        else 'Unconfirmed'
      end as display_status,
      pd.amount_pence as paid_amount_pence,pd.paid_at,
      f.opponent,f.venue,f.competition,f.kick_off,f.status fixture_status,f.is_final,
      exists(select 1 from selected_squad sq where sq.fixture_id=pr.fixture_id and sq.player_id=pr.player_id) as in_saved_squad,
      exists(select 1 from played pl where pl.fixture_id=pr.fixture_id and pl.player_id=pr.player_id) as played
    from pairs pr
    join roster r on r.player_id=pr.player_id
    join fx f on f.id=pr.fixture_id
    left join explicit ex on ex.fixture_id=pr.fixture_id and ex.player_id=pr.player_id
    left join paid pd on pd.fixture_id=pr.fixture_id and pd.player_id=pr.player_id
  ),
  player_rollup as (
    select r.player_id,r.display_name,r.shirt_number,
      count(s.fixture_id) filter(where s.display_status in ('Not Paid','Unconfirmed'))::int as payment_due_games,
      count(s.fixture_id) filter(where s.display_status='Claims Paid')::int as claims_paid,
      count(s.fixture_id) filter(where s.display_status='Confirmed Paid')::int as confirmed_paid,
      coalesce(sum(s.paid_amount_pence),0)::int as amount_paid_pence,
      coalesce(jsonb_agg(
        jsonb_build_object(
          'fixture_id',s.fixture_id,'opponent',s.opponent,'venue',s.venue,
          'competition',s.competition,'kick_off',s.kick_off,
          'fixture_status',s.fixture_status,'status',s.display_status,
          'paid_at',s.paid_at,'paid_amount_pence',s.paid_amount_pence
        ) order by s.kick_off desc
      ) filter(where s.fixture_id is not null),'[]'::jsonb) as matches
    from roster r
    left join states s on s.player_id=r.player_id
    group by r.player_id,r.display_name,r.shirt_number
  ),
  players_json as (
    select coalesce(jsonb_agg(
      jsonb_build_object(
        'player_id',pr.player_id,
        'name',pr.display_name,
        'shirt_number',pr.shirt_number,
        'payment_due_games',pr.payment_due_games,
        'claims_paid',pr.claims_paid,
        'confirmed_paid',pr.confirmed_paid,
        'amount_due_pence',pr.payment_due_games*v_amount,
        'amount_paid_pence',pr.amount_paid_pence,
        'payment_link',
          case when pr.payment_due_games>0 and coalesce(v_template,'')<>'' then
            replace(
              replace(v_template,'{amount}',to_char((pr.payment_due_games*v_amount)/100.0,'FM999999990.00')),
              '{reference}',regexp_replace(pr.display_name,'[^A-Za-z0-9]','','g')||'Subs'
            )
          else null end,
        'matches',pr.matches
      )
      order by (pr.payment_due_games*v_amount) desc,pr.display_name
    ),'[]'::jsonb) j
    from player_rollup pr
  ),
  match_json as (
    select coalesce(jsonb_agg(
      jsonb_build_object(
        'fixture_id',f.id,'opponent',f.opponent,'venue',f.venue,'competition',f.competition,
        'kick_off',f.kick_off,'status',f.status,'is_final',f.is_final,
        'has_saved_squad',exists(select 1 from selected_squad sq where sq.fixture_id=f.id),
        'payment_link',
          case when v_amount>0 and coalesce(v_template,'')<>'' then
            replace(
              replace(v_template,'{amount}',to_char(v_amount/100.0,'FM999999990.00')),
              '{reference}',regexp_replace(coalesce(f.opponent,'Match'),'[^A-Za-z0-9]','','g')||'Subs'
            )
          else null end,
        'players',coalesce((
          select jsonb_agg(jsonb_build_object(
            'player_id',s.player_id,'name',s.display_name,'shirt_number',s.shirt_number,
            'status',s.display_status,'paid_at',s.paid_at,
            'paid_amount_pence',s.paid_amount_pence,'played',s.played,'in_saved_squad',s.in_saved_squad
          ) order by s.display_name)
          from states s where s.fixture_id=f.id
        ),'[]'::jsonb)
      ) order by f.kick_off desc
    ),'[]'::jsonb) j
    from fx f
  ),
  roster_json as (
    select coalesce(jsonb_agg(jsonb_build_object(
      'player_id',r.player_id,'name',r.display_name,'shirt_number',r.shirt_number
    ) order by r.display_name),'[]'::jsonb) j
    from roster r
  ),
  totals as (
    select
      coalesce(sum(pr.payment_due_games*v_amount),0)::int outstanding_pence,
      coalesce((select sum(sp.amount_pence) from public.subs_payments sp
                where sp.team_id=p_team_id and sp.season_id=p_season_id),0)::int received_pence,
      count(*) filter(where pr.payment_due_games>0)::int players_owing,
      coalesce(sum(pr.payment_due_games),0)::int unpaid_games,
      coalesce(sum(pr.claims_paid),0)::int claims_paid
    from player_rollup pr
  )
  select jsonb_build_object(
    'charge_model',v_cfg.charge_model,
    'charge_amount_pence',v_amount,
    'currency',v_cfg.currency,
    'summary',jsonb_build_object(
      'outstanding_pence',t.outstanding_pence,
      'received_pence',t.received_pence,
      'players_owing',t.players_owing,
      'unpaid_games',t.unpaid_games,
      'claims_paid',t.claims_paid
    ),
    'roster',(select j from roster_json),
    'players',(select j from players_json),
    'matches',(select j from match_json)
  ) into v_result
  from totals t;

  return v_result;
end;
$function$
;

-- public.get_team_access_context(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.get_team_access_context(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_team_role text;
  v_team_permissions text[];
  v_access_level_id uuid;
  v_access_level_name text;
  v_club_role text;
  v_club_permissions text[];
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select t.club_id into v_club_id
  from public.teams t
  where t.id=p_team_id;

  if v_club_id is null then raise exception 'Team not found'; end if;
  if not public.can_access_team(p_team_id) then raise exception 'You do not have access to this team'; end if;

  select tm.role,coalesce(tm.permissions,'{}'::text[]),tm.access_level_id,l.name
    into v_team_role,v_team_permissions,v_access_level_id,v_access_level_name
  from public.team_memberships tm
  left join public.team_access_levels l on l.id=tm.access_level_id
  where tm.team_id=p_team_id
    and tm.user_id=auth.uid()
    and tm.active
  limit 1;

  select cm.role,coalesce(cm.permissions,'{}'::text[])
    into v_club_role,v_club_permissions
  from public.club_memberships cm
  where cm.club_id=v_club_id
    and cm.user_id=auth.uid()
    and cm.active
  limit 1;

  return jsonb_build_object(
    'team_role',v_team_role,
    'team_permissions',coalesce(v_team_permissions,'{}'::text[]),
    'access_level_id',v_access_level_id,
    'access_level_name',v_access_level_name,
    'club_role',v_club_role,
    'club_permissions',coalesce(v_club_permissions,'{}'::text[]),
    'is_platform_admin',public.is_platform_admin(),
    'can_access_team',true,
    'can_manage_team',public.can_manage_team(p_team_id),
    'can_manage_match',public.team_has_capability(p_team_id,'match'),
    'can_manage_players',public.can_manage_players(p_team_id),
    'can_manage_fixtures',public.can_manage_fixtures(p_team_id),
    'can_manage_voting',public.can_manage_voting(p_team_id),
    'can_manage_subs',public.can_manage_subs(p_team_id),
    'can_manage_access',public.can_manage_access(p_team_id)
  );
end;
$function$
;

-- public.get_team_availability(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.get_team_availability(p_team_id uuid, p_season_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_access_team(p_team_id) then
    raise exception 'You do not have access to this team';
  end if;

  v_result:=private.build_team_availability(p_team_id,p_season_id);

  return v_result || jsonb_build_object(
    'can_manage',public.team_has_capability(p_team_id,'match')
  );
end;
$function$
;

-- public.get_voting_centre(p_team_id uuid, p_season_id uuid)
CREATE OR REPLACE FUNCTION public.get_voting_centre(p_team_id uuid, p_season_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid;
  v_can_manage boolean:=false;
  v_can_private boolean:=false;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select t.club_id into v_club from public.teams t where t.id=p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;

  v_can_manage := public.can_manage_voting(p_team_id);

  if not v_can_manage then raise exception 'You do not have Voting Centre permission'; end if;

  select coalesce(ts.voting_private_report_user_id=(select auth.uid()),false)
  into v_can_private
  from public.team_settings ts
  where ts.team_id=p_team_id;

  with events as (
    select ve.id,ve.title,ve.status,ve.fixture_id,ve.template_id,ve.opens_at,ve.closes_at,
           f.opponent,f.kick_off,f.venue,f.competition
    from public.voting_events ve
    join public.fixtures f on f.id=ve.fixture_id
    where ve.team_id=p_team_id
      and f.season_id=p_season_id
  ),
  pom_question as (
    select e.id event_id,q.id question_id
    from events e
    cross join lateral (
      select q.id
      from public.voting_questions q
      where q.template_id=e.template_id and q.question_type='ranked'
      order by
        case when lower(q.title) like '%player%match%' or lower(q.title) like '%man%match%' or lower(q.title) like '%motm%' then 0 else 1 end,
        q.sort_order
      limit 1
    ) q
  ),
  dotd_question as (
    select e.id event_id,q.id question_id
    from events e
    cross join lateral (
      select q.id
      from public.voting_questions q
      where q.template_id=e.template_id and q.question_type='single'
      order by
        case when lower(q.title) like '%dick%day%' or lower(q.title) like '%dotd%' then 0 else 1 end,
        q.sort_order
      limit 1
    ) q
  ),
  pom as (
    select b.event_id,s.player_id,p.display_name,
           coalesce(sum(s.points),0)::numeric total_points,
           count(*) filter(where s.rank=1)::int first_votes,
           count(*) filter(where s.rank=2)::int second_votes,
           count(*) filter(where s.rank=3)::int third_votes
    from public.voting_ballots b
    join pom_question pq on pq.event_id=b.event_id
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=pq.question_id
    join public.players p on p.id=s.player_id
    group by b.event_id,s.player_id,p.display_name
  ),
  pom_ranked as (
    select pom.*,
           row_number() over(
             partition by event_id
             order by total_points desc,first_votes desc,second_votes desc,third_votes desc,display_name
           ) result_rank
    from pom
  ),
  dotd as (
    select b.event_id,s.player_id,p.display_name,count(*)::int votes,
           coalesce(jsonb_agg(s.reason order by b.submitted_at) filter(where nullif(btrim(coalesce(s.reason,'')),'') is not null),'[]'::jsonb) reasons
    from public.voting_ballots b
    join dotd_question dq on dq.event_id=b.event_id
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=dq.question_id
    join public.players p on p.id=s.player_id
    group by b.event_id,s.player_id,p.display_name
  ),
  dotd_ranked as (
    select dotd.*,
           dense_rank() over(partition by event_id order by votes desc) result_rank
    from dotd
  ),
  event_rows as (
    select e.*,
      (select count(*) from public.voting_ballots b where b.event_id=e.id)::int ballots,
      (select jsonb_build_object(
          'player_id',pr.player_id,'name',pr.display_name,'points',pr.total_points,
          'first_votes',pr.first_votes,'second_votes',pr.second_votes,'third_votes',pr.third_votes
       ) from pom_ranked pr where pr.event_id=e.id and pr.result_rank=1 limit 1) motm_winner,
      coalesce((select jsonb_agg(jsonb_build_object(
          'player_id',dr.player_id,'name',dr.display_name,'votes',dr.votes
       ) order by dr.display_name) from dotd_ranked dr where dr.event_id=e.id and dr.result_rank=1),'[]'::jsonb) dotd_winners,
      coalesce((select jsonb_agg(jsonb_build_object(
          'player_id',pr.player_id,'name',pr.display_name,'points',pr.total_points,
          'first_votes',pr.first_votes,'second_votes',pr.second_votes,'third_votes',pr.third_votes
       ) order by pr.total_points desc,pr.first_votes desc,pr.second_votes desc,pr.third_votes desc,pr.display_name)
       from pom_ranked pr where pr.event_id=e.id),'[]'::jsonb) player_points,
      coalesce((select jsonb_agg(jsonb_build_object(
          'player_id',dr.player_id,'name',dr.display_name,'votes',dr.votes,'reasons',dr.reasons
       ) order by dr.votes desc,dr.display_name)
       from dotd_ranked dr where dr.event_id=e.id),'[]'::jsonb) dotd_results
    from events e
  )
  select jsonb_build_object(
    'can_view_private_report',v_can_private,
    'open_event_id',(select er.id from event_rows er where er.status='open' order by er.opens_at desc nulls last limit 1),
    'total_events',(select count(*) from event_rows),
    'total_ballots',(select coalesce(sum(er.ballots),0) from event_rows er),
    'events',coalesce((
      select jsonb_agg(jsonb_build_object(
        'event_id',er.id,'title',er.title,'status',er.status,
        'fixture_id',er.fixture_id,'opponent',er.opponent,'kick_off',er.kick_off,
        'venue',er.venue,'competition',er.competition,'ballots',er.ballots,
        'motm_winner',er.motm_winner,'dotd_winners',er.dotd_winners,
        'player_points',er.player_points,'dotd_results',er.dotd_results
      ) order by er.kick_off desc)
      from event_rows er
    ),'[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$function$
;

-- public.get_voting_match_snapshot(p_team_id uuid, p_season_id uuid, p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.get_voting_match_snapshot(p_team_id uuid, p_season_id uuid, p_fixture_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid;
  v_event uuid;
  v_template uuid;
  v_title text;
  v_status text;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select t.club_id into v_club from public.teams t where t.id=p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;

  if not public.can_manage_voting(p_team_id) then
    raise exception 'You do not have Voting Centre permission';
  end if;

  select ve.id,ve.template_id,ve.title,ve.status
  into v_event,v_template,v_title,v_status
  from public.voting_events ve
  where ve.team_id=p_team_id and ve.fixture_id=p_fixture_id
  order by ve.created_at desc
  limit 1;

  with
  roster as (
    select p.id player_id,p.display_name,tp.voting_alias
    from public.team_players tp
    join public.players p on p.id=tp.player_id
    where tp.team_id=p_team_id and tp.season_id=p_season_id and tp.active and p.active
  ),
  pom_q as (
    select q.id
    from public.voting_questions q
    where q.template_id=v_template and q.question_type='ranked'
    order by
      case when lower(q.title) like '%player%match%' or lower(q.title) like '%man%match%' or lower(q.title) like '%motm%' then 0 else 1 end,
      q.sort_order
    limit 1
  ),
  dotd_q as (
    select q.id
    from public.voting_questions q
    where q.template_id=v_template and q.question_type='single'
    order by
      case when lower(q.title) like '%dick%day%' or lower(q.title) like '%dotd%' then 0 else 1 end,
      q.sort_order
    limit 1
  ),
  pom as (
    select s.player_id,p.display_name,
           coalesce(sum(s.points),0)::numeric score,
           count(*) filter(where s.rank=1)::int three,
           count(*) filter(where s.rank=2)::int two,
           count(*) filter(where s.rank=3)::int one
    from public.voting_ballots b
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=(select id from pom_q)
    join public.players p on p.id=s.player_id
    where b.event_id=v_event
    group by s.player_id,p.display_name
  ),
  pom_ranked as (
    select p.*,
      rank() over(order by score desc,three desc,two desc,one desc) result_rank
    from pom p
  ),
  dotd as (
    select s.player_id,p.display_name,count(*)::int votes,
      coalesce(jsonb_agg(s.reason order by b.submitted_at)
        filter(where nullif(btrim(coalesce(s.reason,'')),'') is not null),'[]'::jsonb) reasons
    from public.voting_ballots b
    join public.voting_selections s on s.ballot_id=b.id and s.question_id=(select id from dotd_q)
    join public.players p on p.id=s.player_id
    where b.event_id=v_event
    group by s.player_id,p.display_name
  ),
  dotd_cut as (
    select d.*
    from dotd d
    where d.votes >= greatest(1,(select coalesce(max(votes),0)-2 from dotd))
  ),
  raw_voters as (
    select distinct
      b.voter_key,
      nullif(b.metadata->>'voter_name','') voter_name,
      case when b.voter_key like 'portal:%'
        then nullif(split_part(b.voter_key,':',2),'')::uuid
        else null end portal_player_id
    from public.voting_ballots b
    where b.event_id=v_event
  ),
  voter_rows as (
    select distinct
      coalesce(
        pp.display_name,
        rp.display_name,
        rv.voter_name
      ) display_name,
      coalesce(pp.id,rp.player_id) player_id
    from raw_voters rv
    left join public.players pp on pp.id=rv.portal_player_id
    left join lateral (
      select r.player_id,r.display_name
      from roster r
      where lower(btrim(r.display_name))=lower(btrim(coalesce(rv.voter_name,'')))
         or lower(btrim(coalesce(r.voting_alias,'')))=lower(btrim(coalesce(rv.voter_name,'')))
      limit 1
    ) rp on true
    where coalesce(pp.display_name,rp.display_name,rv.voter_name) is not null
  ),
  voted_player_ids as (
    select distinct player_id from voter_rows where player_id is not null
  )
  select jsonb_build_object(
    'event_id',v_event,
    'event_title',v_title,
    'event_status',coalesce(v_status,'closed'),
    'ballots',(select count(*) from public.voting_ballots b where b.event_id=v_event),
    'top3',coalesce((
      select jsonb_agg(jsonb_build_object(
        'player_id',pr.player_id,'player',pr.display_name,'score',pr.score,
        'three',pr.three,'two',pr.two,'one',pr.one,
        'rank',pr.result_rank,
        'joint',(select count(*) from pom_ranked x where x.result_rank=pr.result_rank)>1
      ) order by pr.result_rank,pr.display_name)
      from pom_ranked pr
      where pr.result_rank<=3
    ),'[]'::jsonb),
    'dotd',coalesce((
      select jsonb_agg(jsonb_build_object(
        'player_id',d.player_id,'player',d.display_name,'votes',d.votes,'reasons',d.reasons
      ) order by d.votes desc,d.display_name)
      from dotd_cut d
    ),'[]'::jsonb),
    'voters',coalesce((
      select jsonb_agg(v.display_name order by v.display_name)
      from voter_rows v
    ),'[]'::jsonb),
    'still_to_vote',coalesce((
      select jsonb_agg(r.display_name order by r.display_name)
      from roster r
      where r.player_id not in (select player_id from voted_player_ids)
    ),'[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$function$
;

-- public.give_player_portal_access(p_team_id uuid, p_player_id uuid, p_date_of_birth date)
CREATE OR REPLACE FUNCTION public.give_player_portal_access(p_team_id uuid, p_player_id uuid, p_date_of_birth date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if p_date_of_birth is null then raise exception 'Enter a date of birth'; end if;
  if not exists (select 1 from public.team_players where team_id = p_team_id and player_id = p_player_id) then
    raise exception 'That player is not in this team';
  end if;
  insert into public.player_portal_credentials(team_id, player_id, pin_hash, pin_chosen, date_of_birth, active, failed_attempts, locked_until)
  values (p_team_id, p_player_id,
          extensions.crypt(replace(gen_random_uuid()::text, '-', ''), extensions.gen_salt('bf', 8)),
          false, p_date_of_birth, true, 0, null)
  on conflict (team_id, player_id) do update
    set date_of_birth = excluded.date_of_birth, pin_hash = excluded.pin_hash, pin_chosen = false,
        active = true, failed_attempts = 0, locked_until = null, updated_at = now();
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.grant_core_demo_access()
CREATE OR REPLACE FUNCTION public.grant_core_demo_access()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  demo_club_id uuid;
  demo_team_id uuid;
begin
  -- Skip invited staff.
  if exists (
    select 1 from auth.users u
    where u.id = new.id
      and lower(coalesce(u.raw_user_meta_data->>'footballpa_staff_invite','false')) = 'true'
  ) or exists (
    select 1 from public.pending_team_access p
    join auth.users u on lower(u.email) = lower(p.email)
    where u.id = new.id
  ) then
    return new;
  end if;

  select id into demo_club_id from public.clubs where slug = 'harbour-athletic' limit 1;
  if demo_club_id is null then
    return new;
  end if;

  insert into public.club_memberships (club_id, user_id, role, permissions, active)
  values (demo_club_id, new.id, 'member', array['match','dashboard'], true)
  on conflict (club_id, user_id) do nothing;

  select id into demo_team_id from public.teams where club_id = demo_club_id and slug = 'first-team' limit 1;
  if demo_team_id is not null then
    insert into public.team_memberships (team_id, user_id, role, permissions, active)
    values (demo_team_id, new.id, 'member', array['match','dashboard'], true)
    on conflict (team_id, user_id) do nothing;
  end if;

  return new;
end;
$function$
;

-- public.guest_vote_data(p_token uuid)
CREATE OR REPLACE FUNCTION public.guest_vote_data(p_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ve public.voting_events%rowtype; v_team public.teams%rowtype; v_club public.clubs%rowtype;
  v_has_squad boolean := false; v_candidates jsonb;
begin
  if p_token is null then return jsonb_build_object('status', 'invalid'); end if;
  select * into ve from public.voting_events where public_token = p_token;
  if not found then return jsonb_build_object('status', 'invalid'); end if;
  select * into v_team from public.teams where id = ve.team_id;
  select * into v_club from public.clubs where id = ve.club_id;
  if ve.status <> 'open' or (ve.opens_at is not null and ve.opens_at > now())
     or (ve.closes_at is not null and ve.closes_at <= now()) then
    return jsonb_build_object('status', 'closed', 'title', ve.title,
      'team', jsonb_build_object('name', v_team.name, 'badge_url', v_team.badge_url),
      'club', jsonb_build_object('name', v_club.name, 'primary_colour', v_club.primary_colour));
  end if;
  if ve.fixture_id is not null then
    select exists(select 1 from public.match_squads ms where ms.fixture_id = ve.fixture_id and ms.selected) into v_has_squad;
  end if;
  if v_has_squad then
    select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name) order by x.name), '[]'::jsonb) into v_candidates
    from (select distinct p.id, p.display_name as name from public.match_squads ms
          join public.players p on p.id = ms.player_id
          where ms.fixture_id = ve.fixture_id and ms.selected and p.active) x;
  else
    select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name) order by x.name), '[]'::jsonb) into v_candidates
    from (select distinct p.id, p.display_name as name from public.team_players tp
          join public.players p on p.id = tp.player_id
          where tp.team_id = ve.team_id and tp.active and p.active) x;
  end if;
  return jsonb_build_object('status', 'open', 'title', ve.title,
    'team', jsonb_build_object('name', v_team.name, 'badge_url', v_team.badge_url),
    'club', jsonb_build_object('name', v_club.name, 'primary_colour', v_club.primary_colour),
    'candidates', v_candidates);
end;
$function$
;

-- public.guest_vote_submit(p_token uuid, p_guest_name text, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text)
CREATE OR REPLACE FUNCTION public.guest_vote_submit(p_token uuid, p_guest_name text, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ve public.voting_events%rowtype;
  v_name text := regexp_replace(btrim(coalesce(p_guest_name, '')), '\s+', ' ', 'g');
  v_key text; v_has_squad boolean := false; v_rank_q uuid; v_fun_q uuid; v_ballot uuid;
begin
  if p_token is null then raise exception 'This voting link is not valid'; end if;
  if length(v_name) < 2 or length(v_name) > 60 then raise exception 'Enter your name'; end if;
  select * into ve from public.voting_events where public_token = p_token;
  if not found then raise exception 'This voting link is not valid'; end if;
  if ve.status <> 'open' or (ve.opens_at is not null and ve.opens_at > now())
     or (ve.closes_at is not null and ve.closes_at <= now()) then
    raise exception 'Voting is not open';
  end if;
  if p_rank1 is null or p_rank2 is null or p_rank3 is null
     or p_rank1 = p_rank2 or p_rank1 = p_rank3 or p_rank2 = p_rank3 then
    raise exception 'Choose three different players';
  end if;
  if ve.fixture_id is not null then
    select exists(select 1 from public.match_squads ms where ms.fixture_id = ve.fixture_id and ms.selected) into v_has_squad;
  end if;
  if exists (
    select 1 from (values (p_rank1), (p_rank2), (p_rank3), (p_fun)) x(id)
    where id is not null and not (
      case when v_has_squad then exists (
            select 1 from public.match_squads ms join public.players p on p.id = ms.player_id
            where ms.fixture_id = ve.fixture_id and ms.player_id = x.id and ms.selected and p.active)
           else exists (
            select 1 from public.team_players tp join public.players p on p.id = tp.player_id
            where tp.team_id = ve.team_id and tp.player_id = x.id and tp.active and p.active)
      end)
  ) then raise exception 'Invalid player selection'; end if;
  select id into v_rank_q from public.voting_questions where template_id = ve.template_id and question_type = 'ranked' order by sort_order limit 1;
  select id into v_fun_q from public.voting_questions where template_id = ve.template_id and question_type = 'single' order by sort_order limit 1;
  v_key := 'guest:' || lower(v_name);
  select id into v_ballot from public.voting_ballots where event_id = ve.id and voter_key = v_key limit 1;
  if v_ballot is null then
    insert into public.voting_ballots(event_id, voter_key, metadata)
    values (ve.id, v_key, jsonb_build_object('source', 'guest_link', 'guest_name', v_name)) returning id into v_ballot;
  else
    delete from public.voting_selections where ballot_id = v_ballot;
    update public.voting_ballots set submitted_at = now(),
      metadata = jsonb_build_object('source', 'guest_link', 'guest_name', v_name) where id = v_ballot;
  end if;
  insert into public.voting_selections(ballot_id, question_id, player_id, rank, points)
  values (v_ballot, v_rank_q, p_rank1, 1, 3), (v_ballot, v_rank_q, p_rank2, 2, 2), (v_ballot, v_rank_q, p_rank3, 3, 1);
  if v_fun_q is not null and p_fun is not null then
    insert into public.voting_selections(ballot_id, question_id, player_id, rank, points, reason)
    values (v_ballot, v_fun_q, p_fun, 1, 1, nullif(btrim(p_reason), ''));
  end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.handle_new_user()
CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.profiles (id, display_name, email)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'display_name', new.raw_user_meta_data->>'full_name'),
    new.email
  )
  on conflict (id) do nothing;
  return new;
end;
$function$
;

-- public.is_platform_admin()
CREATE OR REPLACE FUNCTION public.is_platform_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null
     and exists (
       select 1
       from public.platform_admins pa
       where pa.user_id = auth.uid()
         and pa.active
     );
$function$
;

-- public.list_monzo_payments(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_monzo_payments(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_subs(p_team_id) then raise exception 'You do not have permission to manage subs'; end if;
  return jsonb_build_object(
    'connected', exists (select 1 from public.monzo_connections where team_id = p_team_id and active),
    'pending', coalesce((select jsonb_agg(row_to_json(x) order by x.received_at) from (
        select m.id, m.amount_pence, m.payer_name, m.reference, m.received_at, m.player_id, m.match_method, m.status,
               p.display_name as player_name
          from public.monzo_payments m left join public.players p on p.id = m.player_id
         where m.team_id = p_team_id and m.status in ('unmatched', 'matched')) x), '[]'::jsonb),
    'recent', coalesce((select jsonb_agg(row_to_json(x) order by x.handled_at desc) from (
        select m.id, m.amount_pence, m.payer_name, m.received_at, m.status, m.handled_at, m.leftover_pence,
               cardinality(m.applied_fixture_ids) as games, p.display_name as player_name
          from public.monzo_payments m left join public.players p on p.id = m.player_id
         where m.team_id = p_team_id and m.status in ('applied', 'ignored')
         order by m.handled_at desc limit 20) x), '[]'::jsonb),
    'aliases', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'label', a.label, 'player_id', a.player_id,
                                                            'player_name', p.display_name) order by p.display_name)
          from public.monzo_payer_aliases a join public.players p on p.id = a.player_id
         where a.team_id = p_team_id), '[]'::jsonb));
end;
$function$
;

-- public.list_monzo_pot_transfers(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_monzo_pot_transfers(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_subs(p_team_id) then raise exception 'You do not have permission to manage subs'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'amount_pence', t.amount_pence, 'status', t.status,
                     'payer_name', m.payer_name, 'player_name', p.display_name, 'release_at', t.release_at,
                     'completed_at', t.completed_at, 'last_error', t.last_error) order by t.created_at desc)
                   from public.monzo_pot_transfers t
                   join public.monzo_payments m on m.id = t.monzo_payment_id
                   left join public.players p on p.id = m.player_id
                  where m.team_id = p_team_id), '[]'::jsonb);
end;
$function$
;

-- public.list_portal_logins(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_portal_logins(p_team_id uuid)
 RETURNS TABLE(player_id uuid, pin_chosen boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  return query select c.player_id, c.pin_chosen from public.player_portal_credentials c
  where c.team_id = p_team_id and c.active;
end;
$function$
;

-- public.list_subs_player_credits(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_subs_player_credits(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if auth.uid() is null or not public.can_manage_subs(p_team_id) then raise exception 'Subs permission required'; end if;
 return jsonb_build_object(
   'players',coalesce((select jsonb_agg(jsonb_build_object('player_id',p.id,'account',
     public.subs_player_credit_snapshot(p_team_id,p.id)) order by p.display_name)
     from public.team_players tp join public.players p on p.id=tp.player_id
     where tp.team_id=p_team_id and tp.active),'[]'::jsonb),
   'cash_received_pence',
      coalesce((select sum(sp.amount_pence) from public.subs_payments sp
         where sp.team_id=p_team_id and sp.method is distinct from 'Credit'
         and sp.season_id=(select season_id from public.subs_settings where team_id=p_team_id and active order by updated_at desc limit 1)),0)
      + coalesce((select sum(l.amount_pence) from public.subs_credit_ledger l
         where l.team_id=p_team_id and l.origin_payment_id is not null
         and l.season_id=(select season_id from public.subs_settings where team_id=p_team_id and active order by updated_at desc limit 1)),0)
 );
end;
$function$
;

-- public.list_team_access_management(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_team_access_management(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;

  select jsonb_build_object(
    'team',jsonb_build_object('id',t.id,'name',t.name,'club_id',t.club_id),
    'levels',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',l.id,'name',l.name,'description',l.description,
        'permissions',l.permissions,'active',l.active
      ) order by l.name)
      from public.team_access_levels l
      where l.team_id=p_team_id and l.active
    ),'[]'::jsonb),
    'staff',coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id',tm.user_id,
        'role',tm.role,
        'permissions',tm.permissions,
        'active',tm.active,
        'access_level_id',tm.access_level_id,
        'access_level_name',l.name,
        'name',coalesce(pr.display_name,split_part(coalesce(pr.email,u.email,''),'@',1),'User'),
        'email',coalesce(pr.email,u.email),
        'email_confirmed',u.email_confirmed_at is not null,
        'last_sign_in_at',u.last_sign_in_at
      ) order by coalesce(pr.display_name,pr.email,u.email))
      from public.team_memberships tm
      left join public.profiles pr on pr.id=tm.user_id
      left join auth.users u on u.id=tm.user_id
      left join public.team_access_levels l on l.id=tm.access_level_id
      where tm.team_id=p_team_id
        and (tm.role in ('team_admin','manager','coach','treasurer') or tm.access_level_id is not null)
    ),'[]'::jsonb),
    'pending',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',p.id,'email',p.email,'role',p.role,'permissions',p.permissions,
        'access_level_id',p.access_level_id,'access_level_name',l.name,
        'created_at',p.created_at
      ) order by p.created_at desc)
      from public.pending_team_access p
      left join public.team_access_levels l on l.id=p.access_level_id
      where p.team_id=p_team_id and p.active and p.claimed_at is null
    ),'[]'::jsonb),
    'players',coalesce((
      select jsonb_agg(jsonb_build_object(
        'player_id',x.player_id,
        'name',x.display_name,
        'shirt_number',x.shirt_number,
        'roster_active',x.roster_active,
        'portal_status',case
          when c.player_id is null then 'not_set_up'
          when c.active then 'active'
          else 'removed'
        end,
        'active_sessions',coalesce(s.session_count,0)
      ) order by x.display_name)
      from (
        select p.id as player_id,p.display_name,p.shirt_number,bool_or(tp.active) as roster_active
        from public.team_players tp
        join public.players p on p.id=tp.player_id
        where tp.team_id=p_team_id
        group by p.id,p.display_name,p.shirt_number
      ) x
      left join public.player_portal_credentials c
        on c.team_id=p_team_id and c.player_id=x.player_id
      left join lateral (
        select count(*)::int session_count
        from public.player_portal_sessions ps
        where ps.team_id=p_team_id and ps.player_id=x.player_id and ps.expires_at>now()
      ) s on true
    ),'[]'::jsonb)
  ) into v_result
  from public.teams t
  where t.id=p_team_id;

  if v_result is null then raise exception 'Team not found'; end if;
  return v_result;
end;
$function$
;

-- public.list_team_guests(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.list_team_guests(p_team_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('player_id', g.player_id, 'name', p.display_name) order by p.display_name)
    from public.team_guest_players g join public.players p on p.id = g.player_id
    where g.team_id = p_team_id and p.active), '[]'::jsonb);
end;
$function$
;

-- public.load_match_centre_state(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.load_match_centre_state(p_fixture_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    declare
      out_json jsonb;
      now_ts timestamptz := clock_timestamp();
    begin
      if not public.can_access_fixture(p_fixture_id) then
        raise exception 'Not authorised for this match';
      end if;

      select jsonb_build_object(
        'state', coalesce((
          select jsonb_build_object(
            'phase',ms.phase,
            'seconds',
              greatest(coalesce(ms.elapsed_seconds,0),0)
              + case
                  when ms.running and ms.running_started_at is not null
                    then greatest(floor(extract(epoch from (now_ts-ms.running_started_at)))::integer,0)
                  else 0
                end,
            'running',ms.running,
            'home',ms.home_score,
            'away',ms.away_score,
            'formation',ms.formation,
            'updated_at',ms.updated_at,
            'match_started_at',ms.match_started_at,
            'running_started_at',ms.running_started_at,
            'server_now',now_ts
          )
          from public.match_states ms
          where ms.fixture_id=p_fixture_id
        ), '{}'::jsonb),
        'xi', coalesce((
          select case
            when jsonb_typeof(ms.current_xi)='object' and ms.current_xi <> '{}'::jsonb
              then ms.current_xi
            else coalesce((
              select jsonb_object_agg(ml.position_code,ml.player_id::text order by ml.sort_order)
              from public.match_lineups ml
              where ml.fixture_id=p_fixture_id
                and ml.starter
                and ml.position_code is not null
                and btrim(ml.position_code)<>''
            ), '{}'::jsonb)
          end
          from public.match_states ms
          where ms.fixture_id=p_fixture_id
        ), coalesce((
          select jsonb_object_agg(ml.position_code,ml.player_id::text order by ml.sort_order)
          from public.match_lineups ml
          where ml.fixture_id=p_fixture_id
            and ml.starter
            and ml.position_code is not null
            and btrim(ml.position_code)<>''
        ), '{}'::jsonb)),
        'starting_xi', coalesce((
          select jsonb_object_agg(ml.position_code,ml.player_id::text order by ml.sort_order)
          from public.match_lineups ml
          where ml.fixture_id=p_fixture_id
            and ml.starter
            and ml.position_code is not null
            and btrim(ml.position_code)<>''
        ), '{}'::jsonb),
        'events', coalesce((
          select jsonb_agg(jsonb_build_object(
            'type',me.event_type,
            'player_id',me.player_id,
            'related_player_id',me.related_player_id,
            'minute',me.minute,
            'stoppage_minute',me.stoppage_minute,
            'team_side',me.team_side,
            'zone',me.zone,
            'details',me.details,
            'created_at',me.created_at
          ) order by me.created_at)
          from public.match_events me
          where me.fixture_id=p_fixture_id
        ), '[]'::jsonb),
        'substitutions', coalesce((
          select jsonb_agg(jsonb_build_object(
            'player_off_id',s.player_off_id,
            'player_on_id',s.player_on_id,
            'minute',s.minute,
            'stoppage_minute',s.stoppage_minute,
            'created_at',s.created_at
          ) order by s.created_at)
          from public.substitutions s
          where s.fixture_id=p_fixture_id
        ), '[]'::jsonb)
      ) into out_json;

      return out_json;
    end;
    $function$
;

-- public.load_match_centre_state_v2(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.load_match_centre_state_v2(p_fixture_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  base jsonb;
  ev jsonb;
  subs jsonb;
  positions jsonb;
begin
  if not public.can_access_fixture(p_fixture_id) then
    raise exception 'Not authorised for this match';
  end if;

  base := public.load_match_centre_state(p_fixture_id);

  select coalesce(ms.lineup_positions, '{}'::jsonb)
    into positions
  from public.match_states ms
  where ms.fixture_id = p_fixture_id;

  positions := coalesce(positions, '{}'::jsonb);

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', me.id,
    'type', me.event_type,
    'player_id', me.player_id,
    'related_player_id', me.related_player_id,
    'minute', me.minute,
    'stoppage_minute', me.stoppage_minute,
    'team_side', me.team_side,
    'zone', me.zone,
    'details', me.details,
    'created_at', me.created_at,
    'updated_at', me.updated_at
  ) order by me.created_at), '[]'::jsonb)
  into ev
  from public.match_events me
  where me.fixture_id = p_fixture_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', s.id,
    'player_off_id', s.player_off_id,
    'player_on_id', s.player_on_id,
    'minute', s.minute,
    'stoppage_minute', s.stoppage_minute,
    'created_at', s.created_at
  ) order by s.created_at), '[]'::jsonb)
  into subs
  from public.substitutions s
  where s.fixture_id = p_fixture_id;

  return coalesce(base,'{}'::jsonb)
    || jsonb_build_object(
      'events', ev,
      'substitutions', subs,
      'positions', positions
    );
end;
$function$
;

-- public.monzo_normalise_name(p text)
CREATE OR REPLACE FUNCTION public.monzo_normalise_name(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select nullif(btrim(regexp_replace(
    regexp_replace(
      regexp_replace(lower(coalesce(p, '')), '[^a-z ]', '', 'g'),
      '^(mr|mrs|ms|miss|mx|dr) ', ''),
    '\s+', ' ', 'g')), '');
$function$
;

-- public.monzo_oauth_connections()
CREATE OR REPLACE FUNCTION public.monzo_oauth_connections()
 RETURNS TABLE(id uuid, monzo_account_id text, pot_id text, transfers_from timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.id, c.monzo_account_id, c.pot_id, c.transfers_from
    from public.monzo_connections c where c.active order by c.created_at;
$function$
;

-- public.monzo_payments_auto_apply_trg()
CREATE OR REPLACE FUNCTION public.monzo_payments_auto_apply_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    perform public.apply_monzo_payment(new.id);
  exception when others then
    raise warning 'apply_monzo_payment failed for %: %', new.id, sqlerrm;
  end;
  return null;
end;
$function$
;

-- public.monzo_payments_queue_pot_transfer_trg()
CREATE OR REPLACE FUNCTION public.monzo_payments_queue_pot_transfer_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  conn public.monzo_connections;
  v_amount integer := new.amount_pence - coalesce(new.leftover_pence, 0);
  v_live boolean;
begin
  if v_amount <= 0 then return null; end if;
  select * into conn from public.monzo_connections where team_id = new.team_id and active
   order by created_at limit 1;
  if conn.id is null then return null; end if;

  v_live := conn.pot_id is not null and conn.transfers_from is not null and new.received_at >= conn.transfers_from;

  insert into public.monzo_pot_transfers (monzo_payment_id, connection_id, monzo_transaction_id, pot_id, amount_pence,
                                          status, dedupe_id, release_at)
  values (new.id, conn.id, new.monzo_transaction_id, conn.pot_id, v_amount,
          case when v_live then 'pending' else 'dry_run' end,
          'fpa-pot-' || new.id::text,
          now() + make_interval(mins => conn.hold_minutes))
  on conflict (monzo_payment_id) do nothing;
  return null;
exception when others then
  raise warning 'queue pot transfer failed for %: %', new.id, sqlerrm;
  return null;
end;
$function$
;

-- public.monzo_store_initial_tokens(p_monzo_account_id text, p_access text, p_refresh text, p_expires_at timestamp with time zone)
CREATE OR REPLACE FUNCTION public.monzo_store_initial_tokens(p_monzo_account_id text, p_access text, p_refresh text, p_expires_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_conn uuid;
begin
  select id into v_conn from public.monzo_connections where monzo_account_id = p_monzo_account_id and active;
  if v_conn is null then return false; end if;
  insert into public.monzo_oauth_tokens (connection_id, access_token, refresh_token, expires_at, updated_at)
  values (v_conn, p_access, p_refresh, p_expires_at, now())
  on conflict (connection_id) do update
     set access_token = excluded.access_token, refresh_token = excluded.refresh_token,
         expires_at = excluded.expires_at, updated_at = now(), last_error = null,
         locked_until = null, lock_holder = null;
  return true;
end;
$function$
;

-- public.monzo_worker_claim(p_connection_id uuid, p_holder uuid, p_limit integer)
CREATE OR REPLACE FUNCTION public.monzo_worker_claim(p_connection_id uuid, p_holder uuid, p_limit integer DEFAULT 10)
 RETURNS SETOF monzo_pot_transfers
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.monzo_oauth_tokens where connection_id = p_connection_id
                  and lock_holder = p_holder and locked_until > now()) then
    return;
  end if;
  if not exists (select 1 from public.monzo_connections where id = p_connection_id
                  and pot_id is not null and transfers_from is not null and active) then
    return;
  end if;
  -- A manager pressed "Undo paid" on any of the payment's games during the hold: don't move it.
  update public.monzo_pot_transfers t
     set status = 'cancelled', last_error = 'Games no longer marked paid', updated_at = now()
    from public.monzo_payments m
   where m.id = t.monzo_payment_id and t.connection_id = p_connection_id and t.status = 'pending'
     and exists (select 1 from unnest(m.applied_fixture_ids) f(id)
                  where not exists (select 1 from public.subs_payments sp
                                     where sp.fixture_id = f.id and sp.player_id = m.player_id));
  return query
  update public.monzo_pot_transfers t
     set status = 'processing', attempts = t.attempts + 1, updated_at = now()
   where t.id in (select x.id from public.monzo_pot_transfers x
                   where x.connection_id = p_connection_id and x.release_at <= now()
                     and (x.status = 'pending' or (x.status = 'processing' and x.updated_at < now() - interval '15 minutes'))
                   order by x.created_at
                   limit p_limit
                   for update skip locked)
  returning t.*;
end;
$function$
;

-- public.monzo_worker_connections()
CREATE OR REPLACE FUNCTION public.monzo_worker_connections()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.id from public.monzo_connections c join public.monzo_oauth_tokens t on t.connection_id = c.id
   where c.active and c.pot_id is not null and c.transfers_from is not null and t.refresh_token is not null;
$function$
;

-- public.monzo_worker_finish(p_transfer_id uuid, p_status text, p_ref text, p_error text)
CREATE OR REPLACE FUNCTION public.monzo_worker_finish(p_transfer_id uuid, p_status text, p_ref text DEFAULT NULL::text, p_error text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_status not in ('completed', 'failed', 'rejected', 'pending') then raise exception 'Invalid status'; end if;
  update public.monzo_pot_transfers
     set status = case when p_status = 'pending' and attempts >= 10 then 'failed' else p_status end,
         release_at = case when p_status = 'pending'
                           then now() + make_interval(mins => least(attempts * attempts, 360))
                           else release_at end,
         monzo_deposit_ref = coalesce(p_ref, monzo_deposit_ref),
         last_error = p_error,
         updated_at = now(),
         completed_at = case when p_status = 'completed' then now() else completed_at end
   where id = p_transfer_id and status = 'processing';
end;
$function$
;

-- public.monzo_worker_lease(p_connection_id uuid, p_holder uuid, p_seconds integer)
CREATE OR REPLACE FUNCTION public.monzo_worker_lease(p_connection_id uuid, p_holder uuid, p_seconds integer DEFAULT 120)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t public.monzo_oauth_tokens; c public.monzo_connections;
begin
  update public.monzo_oauth_tokens
     set locked_until = now() + make_interval(secs => p_seconds), lock_holder = p_holder
   where connection_id = p_connection_id and (locked_until is null or locked_until < now())
  returning * into t;
  if t.connection_id is null then return null; end if;
  select * into c from public.monzo_connections where id = p_connection_id;
  return jsonb_build_object('connection_id', c.id, 'monzo_account_id', c.monzo_account_id, 'pot_id', c.pot_id,
                            'access_token', t.access_token, 'refresh_token', t.refresh_token, 'expires_at', t.expires_at,
                            'last_error', t.last_error);
end;
$function$
;

-- public.monzo_worker_reconcile_tx(p_connection_id uuid, p_holder uuid, p_tx jsonb)
CREATE OR REPLACE FUNCTION public.monzo_worker_reconcile_tx(p_connection_id uuid, p_holder uuid, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE c public.monzo_connections;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.monzo_oauth_tokens
                WHERE connection_id=p_connection_id AND lock_holder=p_holder AND locked_until>now())
 THEN RAISE EXCEPTION 'Worker lease required'; END IF;
 SELECT * INTO c FROM public.monzo_connections WHERE id=p_connection_id AND active;
 IF c.id IS NULL OR p_tx->>'account_id' IS DISTINCT FROM c.monzo_account_id
 THEN RAISE EXCEPTION 'Transaction account mismatch'; END IF;
 IF NULLIF(p_tx->>'id','') IS NULL THEN RAISE EXCEPTION 'Missing transaction ID'; END IF;
 RETURN public.record_monzo_payment(c.webhook_secret,p_tx);
END
$function$
;

-- public.monzo_worker_release(p_connection_id uuid, p_holder uuid, p_error text)
CREATE OR REPLACE FUNCTION public.monzo_worker_release(p_connection_id uuid, p_holder uuid, p_error text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.monzo_oauth_tokens set locked_until = null, lock_holder = null, last_error = p_error
   where connection_id = p_connection_id and lock_holder = p_holder;
$function$
;

-- public.monzo_worker_save_tokens(p_connection_id uuid, p_holder uuid, p_access text, p_refresh text, p_expires_at timestamp with time zone)
CREATE OR REPLACE FUNCTION public.monzo_worker_save_tokens(p_connection_id uuid, p_holder uuid, p_access text, p_refresh text, p_expires_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.monzo_oauth_tokens
     set access_token = p_access, refresh_token = p_refresh, expires_at = p_expires_at, updated_at = now(), last_error = null
   where connection_id = p_connection_id and lock_holder = p_holder and locked_until > now();
  return found;
end;
$function$
;

-- public.monzo_worker_transfer_label(p_transfer_id uuid)
CREATE OR REPLACE FUNCTION public.monzo_worker_transfer_label(p_transfer_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select left('Subs: ' || coalesce(p.display_name, m.payer_name, 'payment')
              || coalesce(' (' || (select string_agg(f.opponent, ', ' order by f.kick_off)
                                     from public.fixtures f where f.id = any(m.applied_fixture_ids)) || ')', ''), 100)
    from public.monzo_pot_transfers t
    join public.monzo_payments m on m.id = t.monzo_payment_id
    left join public.players p on p.id = m.player_id
   where t.id = p_transfer_id;
$function$
;

-- public.peek_team_invite_link(p_token text)
CREATE OR REPLACE FUNCTION public.peek_team_invite_link(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_link public.team_invite_links%rowtype;
  v_team public.teams%rowtype;
  v_club public.clubs%rowtype;
  v_level_name text;
begin
  select * into v_link from public.team_invite_links
  where token_hash = encode(digest(coalesce(p_token, ''), 'sha256'), 'hex');
  if not found then return jsonb_build_object('valid', false, 'reason', 'This invite link is not valid.'); end if;
  if v_link.used_at is not null then return jsonb_build_object('valid', false, 'reason', 'This invite link has already been used. Ask for a new one.'); end if;
  if v_link.expires_at < now() then return jsonb_build_object('valid', false, 'reason', 'This invite link has expired. Ask for a new one.'); end if;

  select * into v_team from public.teams where id = v_link.team_id;
  select * into v_club from public.clubs where id = v_team.club_id;
  select name into v_level_name from public.team_access_levels where id = v_link.access_level_id;

  return jsonb_build_object(
    'valid', true,
    'team_id', v_team.id,
    'team_name', v_team.name,
    'club_name', v_club.name,
    'level_name', case when v_level_name = 'Manager' then 'Team Owner' else v_level_name end,
    'badge_url', coalesce(v_team.badge_url, v_club.badge_url),
    'primary_colour', v_club.primary_colour
  );
end;
$function$
;

-- public.player_portal_availability(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_availability(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_team uuid;
  v_player uuid;
  v_season uuid;
  v_result jsonb;
begin
  select s.team_id,s.player_id,tseason.id
    into v_team,v_player,v_season
  from public.player_portal_sessions s
  join public.teams t on t.id=s.team_id
  left join public.seasons tseason on tseason.club_id=t.club_id and tseason.label=t.season_label
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();

  if v_team is null or v_player is null then
    raise exception 'Player session expired';
  end if;

  v_result:=private.build_team_availability(v_team,v_season);

  if exists (select 1 from public.portal_player_limits l where l.team_id=v_team and l.player_id=v_player and l.limited) then
    v_result:=jsonb_set(v_result,'{fixtures}',coalesce((
      select jsonb_agg(f order by f->>'kick_off')
      from jsonb_array_elements(v_result->'fixtures') f
      where (f->'saved_squad') ? v_player::text
         or exists (select 1 from public.portal_fixture_invites i
                    where i.player_id=v_player and i.fixture_id=(f->>'fixture_id')::uuid)
    ),'[]'::jsonb));
    v_result:=jsonb_set(v_result,'{player_stats}',coalesce((
      select jsonb_agg(s)
      from jsonb_array_elements(v_result->'player_stats') s
      where (s->>'player_id')::uuid=v_player
    ),'[]'::jsonb));
  end if;

  return v_result || jsonb_build_object('viewer_player_id',v_player);
end;
$function$
;

-- public.player_portal_change_pin(p_token text, p_new_pin text)
CREATE OR REPLACE FUNCTION public.player_portal_change_pin(p_token text, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v_team uuid; v_player uuid;
begin
  if p_new_pin is null or p_new_pin !~ '^[0-9]{4}$' then
    raise exception 'Choose a 4-digit PIN';
  end if;
  select s.team_id,s.player_id into v_team,v_player
  from public.player_portal_sessions s
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();
  if v_player is null then raise exception 'Player session expired'; end if;

  update public.player_portal_credentials
  set pin_hash=extensions.crypt(p_new_pin,extensions.gen_salt('bf',8)),
      pin_chosen=true,failed_attempts=0,locked_until=null,updated_at=now()
  where team_id=v_team and player_id=v_player and active;

  return jsonb_build_object('ok',true);
end;
$function$
;

-- public.player_portal_dashboard(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_dashboard(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
DECLARE
 v_team uuid; v_player uuid; v_season uuid;
 v_result jsonb;
BEGIN
 SELECT s.team_id,s.player_id INTO v_team,v_player
 FROM public.player_portal_sessions s
 JOIN public.player_portal_credentials c
  ON c.team_id=s.team_id AND c.player_id=s.player_id AND c.active
 JOIN public.team_players tp
  ON tp.team_id=s.team_id AND tp.player_id=s.player_id AND tp.active
 WHERE s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
   AND s.expires_at>now()
 LIMIT 1;
 IF v_team IS NULL THEN RAISE EXCEPTION 'Player session expired or access revoked'; END IF;
 -- Limited portal access must not be expanded to whole-squad historical reporting.
 IF EXISTS (SELECT 1 FROM public.portal_player_limits
            WHERE team_id=v_team AND player_id=v_player AND limited)
 THEN RAISE EXCEPTION 'Full dashboard is not available for a limited player account'; END IF;
 SELECT se.id INTO v_season FROM public.teams t
 JOIN public.seasons se ON se.club_id=t.club_id AND se.label=t.season_label
 WHERE t.id=v_team ORDER BY se.created_at DESC LIMIT 1;
 IF v_season IS NULL THEN RAISE EXCEPTION 'No active season available'; END IF;

 WITH safe_fixtures AS (
  SELECT f.id,f.opponent,f.venue,f.competition,f.kick_off,f.status,f.home_score,f.away_score,f.include_in_stats
  FROM public.fixtures f
  WHERE f.team_id=v_team AND f.season_id=v_season AND f.include_in_stats
 ),
 safe_sessions AS (
  SELECT ts.id,ts.session_date FROM public.training_sessions ts
  WHERE ts.team_id=v_team
    AND ts.session_date >= coalesce((SELECT starts_on FROM public.seasons WHERE id=v_season),date_trunc('year',now())::date)
    AND ts.session_date <= coalesce((SELECT ends_on FROM public.seasons WHERE id=v_season),now()::date + interval '1 year')
 )
 SELECT jsonb_build_object(
  'team',jsonb_build_object('id',t.id,'name',t.name,'match_format',t.match_format,'season_label',t.season_label),
  'club',jsonb_build_object('name',c.name,'primary_colour',c.primary_colour),
  'season',jsonb_build_object('id',v_season,'label',se.label),
  'settings',jsonb_build_object('capture_assists',ts.capture_assists,'period_count',ts.period_count,'period_minutes',ts.period_minutes),
  'fixtures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY f.kick_off) FROM safe_fixtures f),'[]'::jsonb),
  'players',coalesce((SELECT jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name,
    'first_name',p.first_name,'last_name',p.last_name,'shirt_number',p.shirt_number,'rosterActive',tp.active)
    ORDER BY tp.active DESC,p.display_name)
    FROM public.team_players tp JOIN public.players p ON p.id=tp.player_id
    WHERE tp.team_id=v_team AND tp.season_id=v_season),'[]'::jsonb),
  'events',coalesce((SELECT jsonb_agg(jsonb_build_object(
    'fixture_id',e.fixture_id,'event_type',e.event_type,'player_id',e.player_id,
    'related_player_id',e.related_player_id,'minute',e.minute,'stoppage_minute',e.stoppage_minute,
    'zone',e.zone,'team_side',e.team_side,'created_at',e.created_at,
    'details',jsonb_build_object('goal_type',e.details->>'goal_type',
                                'origin_zone',e.details->>'origin_zone',
                                'assist_zone',e.details->>'assist_zone'))
    ORDER BY e.created_at)
    FROM public.match_events e JOIN safe_fixtures f ON f.id=e.fixture_id
    WHERE e.event_type IN ('goal','red','red_card')),'[]'::jsonb),
  'lineups',coalesce((SELECT jsonb_agg(jsonb_build_object('fixture_id',ml.fixture_id,
    'player_id',ml.player_id,'starter',ml.starter))
    FROM public.match_lineups ml JOIN safe_fixtures f ON f.id=ml.fixture_id),'[]'::jsonb),
  'subs',coalesce((SELECT jsonb_agg(jsonb_build_object('fixture_id',su.fixture_id,
    'player_on_id',su.player_on_id,'player_off_id',su.player_off_id,'minute',su.minute,
    'stoppage_minute',su.stoppage_minute,'created_at',su.created_at))
    FROM public.substitutions su JOIN safe_fixtures f ON f.id=su.fixture_id),'[]'::jsonb),
  'sessions',coalesce((SELECT jsonb_agg(jsonb_build_object('id',ss.id,'session_date',ss.session_date))
    FROM safe_sessions ss),'[]'::jsonb),
  'attendance',coalesce((SELECT jsonb_agg(jsonb_build_object('session_id',ta.session_id,
    'player_id',ta.player_id,'status',ta.status))
    FROM public.training_attendance ta JOIN safe_sessions ss ON ss.id=ta.session_id
    WHERE ta.player_id IN (SELECT tp.player_id FROM public.team_players tp
      WHERE tp.team_id=v_team AND tp.season_id=v_season)),'[]'::jsonb)
 ) INTO v_result
 FROM public.teams t JOIN public.clubs c ON c.id=t.club_id
 JOIN public.seasons se ON se.id=v_season
 LEFT JOIN public.team_settings ts ON ts.team_id=t.id
 WHERE t.id=v_team;
 RETURN v_result;
END
$function$
;

-- public.player_portal_data(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_data(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_team uuid; v_player uuid; v_club uuid; v_season uuid; v_prev_season uuid;
  v_match_minutes integer:=90; v_cfg public.subs_settings%rowtype; v_result jsonb;
begin
  select s.team_id,s.player_id,t.club_id,se.id
    into v_team,v_player,v_club,v_season
  from public.player_portal_sessions s
  join public.teams t on t.id=s.team_id
  left join public.seasons se on se.club_id=t.club_id and se.label=t.season_label
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();

  if v_player is null then raise exception 'Player session expired'; end if;

  update public.player_portal_sessions set last_seen_at=now()
  where token_hash=encode(extensions.digest(p_token,'sha256'),'hex');

  select s.id into v_prev_season from public.seasons s
  where s.club_id=v_club and s.id<>v_season and s.starts_on < coalesce((select starts_on from public.seasons where id=v_season),current_date)
  order by s.starts_on desc nulls last, s.label desc limit 1;

  select greatest(1,coalesce(ts.period_count,2))*greatest(1,coalesce(ts.period_minutes,45))
  into v_match_minutes from public.team_settings ts where ts.team_id=v_team;
  v_match_minutes:=coalesce(v_match_minutes,90);

  select * into v_cfg from public.subs_settings
  where team_id=v_team and season_id=v_season and active order by updated_at desc limit 1;

  with final_fixtures as (
    select f.* from public.fixtures f
    where f.team_id=v_team and f.season_id=v_season and f.include_in_stats
      and lower(f.status) in ('ft','full_time','completed','complete','finished')
  ), app_fixtures as (
    select distinct x.fixture_id from (
      select ml.fixture_id from public.match_lineups ml join final_fixtures f on f.id=ml.fixture_id where ml.player_id=v_player and ml.starter
      union all
      select s.fixture_id from public.substitutions s join final_fixtures f on f.id=s.fixture_id where s.player_on_id=v_player
    ) x
  ), player_matches as (
    select f.id,
      exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=v_player and ml.starter) as starter,
      public.calculate_player_fixture_minutes(f.id,v_player,v_match_minutes) as minutes
    from final_fixtures f
    where exists(select 1 from app_fixtures a where a.fixture_id=f.id)
  ), pstats as (
    select count(*)::int appearances,
      count(*) filter(where starter)::int starts,
      coalesce(sum(minutes),0)::int minutes
    from player_matches
  ), events as (
    select count(*) filter(where lower(me.event_type)='goal' and me.team_side='us' and me.player_id=v_player)::int goals,
      count(*) filter(where lower(me.event_type)='goal' and me.team_side='us' and me.related_player_id=v_player)::int assists,
      count(*) filter(where lower(me.event_type) in ('yellow','yellow_card') and me.player_id=v_player)::int yellows,
      count(*) filter(where lower(me.event_type) in ('red','red_card') and me.player_id=v_player)::int reds
    from public.match_events me join final_fixtures f on f.id=me.fixture_id
  ), paid as (
    select coalesce(sum(amount_pence),0)::int amount_paid from public.subs_payments
    where team_id=v_team and season_id=v_season and player_id=v_player
  ), vote as (
    select ve.id,ve.title,ve.closes_at,ve.template_id,
      exists(select 1 from public.voting_ballots vb where vb.event_id=ve.id and vb.voter_key='portal:'||v_player::text) already_voted
    from public.voting_events ve
    where ve.team_id=v_team and ve.status='open'
      and (ve.opens_at is null or ve.opens_at<=now()) and (ve.closes_at is null or ve.closes_at>now())
    order by ve.created_at desc limit 1
  ), oriented as (
    select f.*,
      case when lower(f.venue)='away' then f.away_score else f.home_score end our_score,
      case when lower(f.venue)='away' then f.home_score else f.away_score end their_score
    from final_fixtures f
  )
  select jsonb_build_object(
    'club',jsonb_build_object('id',c.id,'name',c.name,'short_name',c.short_name,'primary_colour',c.primary_colour),
    'team',jsonb_build_object('id',t.id,'name',t.name,'badge_url',coalesce(t.badge_url,c.badge_url),'season_label',t.season_label),
    'season',jsonb_build_object('id',se.id,'label',se.label),
    'player',jsonb_build_object('id',p.id,'name',p.display_name,'shirt_number',p.shirt_number,'position',p.preferred_position),
    'stats',jsonb_build_object('appearances',ps.appearances,'starts',ps.starts,'minutes',ps.minutes,'goals',ev.goals,'assists',ev.assists,'yellows',ev.yellows,'reds',ev.reds),
    'historical',(select case when snap.player_id is null then null else jsonb_build_object(
       'season',prev.label,'appearances',snap.appearances,'starts',snap.starts,'minutes',snap.minutes,
       'goals',snap.goals,'assists',snap.assists,'clean_sheets',snap.clean_sheets) end
       from public.seasons prev
       left join public.player_season_snapshots snap on snap.season_id=prev.id and snap.team_id=v_team and snap.player_id=v_player
       where prev.id=v_prev_season),
    'subs',jsonb_build_object(
      'charge_model',coalesce(v_cfg.charge_model,'per_game'),
      'charge_amount_pence',coalesce(v_cfg.amount_pence,0),
      'amount_due_pence',case when v_cfg.charge_model='annual' then coalesce(v_cfg.amount_pence,0) else ps.appearances*coalesce(v_cfg.amount_pence,0) end,
      'amount_paid_pence',pd.amount_paid,
      'outstanding_pence',greatest(0,(case when v_cfg.charge_model='annual' then coalesce(v_cfg.amount_pence,0) else ps.appearances*coalesce(v_cfg.amount_pence,0) end)-pd.amount_paid)
    ),
    'vote',(select case when v.id is null then null else jsonb_build_object(
      'id',v.id,'title',v.title,'closes_at',v.closes_at,'already_voted',v.already_voted,
      'questions',(select coalesce(jsonb_agg(jsonb_build_object(
        'id',q.id,'title',q.title,'question_type',q.question_type,'sort_order',q.sort_order,
        'point_scheme',q.point_scheme,'reason_mode',q.reason_mode,'allow_self_vote',q.allow_self_vote
      ) order by q.sort_order),'[]'::jsonb) from public.voting_questions q where q.template_id=v.template_id),
      'candidates',(select coalesce(jsonb_agg(jsonb_build_object('id',pp.id,'name',pp.display_name) order by pp.display_name),'[]'::jsonb)
        from public.team_players tpp join public.players pp on pp.id=tpp.player_id
        where tpp.team_id=v_team and tpp.season_id=v_season and tpp.active and pp.active)
    ) end from vote v),
    'recent_fixtures',coalesce((select jsonb_agg(to_jsonb(q) order by case when lower(q.status) in ('ft','full_time','completed','complete','finished') then 0 else 1 end, case when lower(q.status) in ('ft','full_time','completed','complete','finished') then q.kick_off end desc nulls last, q.kick_off asc nulls last, q.id) from (
      select f.id,f.opponent,f.venue,f.competition,f.kick_off,f.status,f.home_score,f.away_score
      from public.fixtures f where f.team_id=v_team and f.season_id=v_season
    ) q),'[]'::jsonb),
    'team_stats',jsonb_build_object(
      'games',(select count(*) from oriented),
      'wins',(select count(*) from oriented where our_score>their_score),
      'draws',(select count(*) from oriented where our_score=their_score),
      'losses',(select count(*) from oriented where our_score<their_score),
      'goals_for',(select coalesce(sum(our_score),0) from oriented),
      'goals_against',(select coalesce(sum(their_score),0) from oriented)
    )
  ) into v_result
  from public.players p join public.teams t on t.id=v_team join public.clubs c on c.id=v_club
  join public.seasons se on se.id=v_season cross join pstats ps cross join events ev cross join paid pd
  where p.id=v_player;

  return v_result;
end;
$function$
;

-- public.player_portal_data_v2(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_data_v2(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_base jsonb;
  v_team uuid;
  v_club uuid;
  v_current_season uuid;
  v_player uuid;
  v_player_clean_sheets integer:=0;
  v_team_clean_sheets integer:=0;
  v_previous_season uuid;
  v_previous_label text;
  v_hist jsonb;
  v_open_fixture uuid;
  v_candidates jsonb;
begin
  v_base:=public.player_portal_data(p_token);

  select s.team_id,t.club_id,se.id,s.player_id
    into v_team,v_club,v_current_season,v_player
  from public.player_portal_sessions s
  join public.teams t on t.id=s.team_id
  left join public.seasons se on se.club_id=t.club_id and se.label=t.season_label
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();

  if v_team is null then raise exception 'Player session expired'; end if;

  select ve.fixture_id
    into v_open_fixture
  from public.voting_events ve
  where ve.team_id=v_team
    and ve.status='open'
    and (ve.opens_at is null or ve.opens_at<=now())
    and (ve.closes_at is null or ve.closes_at>now())
  order by ve.created_at desc
  limit 1;

  if v_open_fixture is not null and (v_base->'vote') is not null then
    if exists (
      select 1
      from public.match_squads ms
      where ms.fixture_id=v_open_fixture
        and ms.selected
    ) then
      select coalesce(jsonb_agg(
        jsonb_build_object('id',p.id,'name',p.display_name)
        order by p.display_name
      ),'[]'::jsonb)
      into v_candidates
      from public.match_squads ms
      join public.players p on p.id=ms.player_id
      where ms.fixture_id=v_open_fixture
        and ms.selected
        and p.active;
    else
      select coalesce(jsonb_agg(
        jsonb_build_object('id',p.id,'name',p.display_name)
        order by p.display_name
      ),'[]'::jsonb)
      into v_candidates
      from public.team_players tp
      join public.players p on p.id=tp.player_id
      where tp.team_id=v_team
        and tp.season_id=v_current_season
        and tp.active
        and p.active;
    end if;

    v_base:=jsonb_set(v_base,'{vote,candidates}',coalesce(v_candidates,'[]'::jsonb),true);
  end if;

  select s.id,s.label into v_previous_season,v_previous_label
  from public.seasons s
  where s.club_id=v_club and s.id is distinct from v_current_season
    and coalesce(s.starts_on,'1900-01-01'::date) <
        coalesce((select starts_on from public.seasons where id=v_current_season),current_date)
  order by s.starts_on desc nulls last,s.label desc
  limit 1;

  if v_previous_season is not null then
    with oriented as (
      select f.*,
        case when lower(f.venue)='away' then f.away_score else f.home_score end our_score,
        case when lower(f.venue)='away' then f.home_score else f.away_score end their_score
      from public.fixtures f
      where f.team_id=v_team and f.season_id=v_previous_season and f.include_in_stats
        and lower(f.status) in ('ft','full_time','completed','complete','finished')
    )
    select jsonb_build_object(
      'season',v_previous_label,
      'games',count(*)::int,
      'wins',count(*) filter(where our_score>their_score)::int,
      'draws',count(*) filter(where our_score=their_score)::int,
      'losses',count(*) filter(where our_score<their_score)::int,
      'goals_for',coalesce(sum(our_score),0)::int,
      'goals_against',coalesce(sum(their_score),0)::int
    ) into v_hist
    from oriented;
  end if;

  -- Only completed, included results count. Player must actually appear.
  select count(*)::int into v_team_clean_sheets
  from public.fixtures f
  where f.team_id=v_team and f.season_id=v_current_season and f.include_in_stats
    and lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished')
    and f.home_score is not null and f.away_score is not null
    and (case when lower(f.venue)='away' then f.home_score else f.away_score end)=0;

  select count(*)::int into v_player_clean_sheets
  from public.fixtures f
  where f.team_id=v_team and f.season_id=v_current_season and f.include_in_stats
    and lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished')
    and f.home_score is not null and f.away_score is not null
    and (case when lower(f.venue)='away' then f.home_score else f.away_score end)=0
    and (
      exists(select 1 from public.match_lineups ml
        where ml.fixture_id=f.id and ml.player_id=v_player and ml.starter)
      or exists(select 1 from public.substitutions su
        where su.fixture_id=f.id and su.player_on_id=v_player)
    );
  v_base:=jsonb_set(v_base,'{stats,clean_sheets}',to_jsonb(v_player_clean_sheets),true);
  v_base:=jsonb_set(v_base,'{team_stats,clean_sheets}',to_jsonb(v_team_clean_sheets),true);
  if v_hist is not null then
    v_hist:=jsonb_set(v_hist,'{clean_sheets}',to_jsonb(
      (select count(*)::int from public.fixtures f
       where f.team_id=v_team and f.season_id=v_previous_season and f.include_in_stats
         and lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished')
         and f.home_score is not null and f.away_score is not null
         and (case when lower(f.venue)='away' then f.home_score else f.away_score end)=0)
    ),true);
  end if;
  return v_base || jsonb_build_object('historical_team',v_hist,'achievement_stats',(with played as (
 select f.id,f.season_id,f.kick_off,case when lower(f.venue)='away' then f.home_score else f.away_score end conceded
 from public.fixtures f where f.team_id=v_team and f.include_in_stats and lower(f.status) in ('ft','full_time','completed','complete','finished')
 and (exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=v_player and ml.starter) or exists(select 1 from public.substitutions su where su.fixture_id=f.id and su.player_on_id=v_player))
), season_counts as (
 select season_id,count(*)::int apps from played group by season_id
), historical_counts as (
 select coalesce(sum(greatest(coalesce(sc.apps,0),coalesce(snap.appearances,0))),0)::int apps
 from public.seasons se left join season_counts sc on sc.season_id=se.id
 left join public.player_season_snapshots snap on snap.season_id=se.id and snap.team_id=v_team and snap.player_id=v_player
 where se.id is distinct from v_current_season and (sc.season_id is not null or snap.season_id is not null)
), streaks as (
 select conceded,count(*) filter(where conceded is distinct from 0) over(order by kick_off,id) grp from played where season_id=v_current_season
), streak_max as (select coalesce(max(n),0)::int n from (select count(*) n from streaks where conceded=0 group by grp) a)
 select jsonb_build_object(
 'career_appearances',(select apps from historical_counts)+(select count(*) from played where season_id=v_current_season),
 'clean_sheets',(select count(*) from played where season_id=v_current_season and conceded=0),
 'clean_sheet_streak',(select n from streak_max),
 'max_goals_in_match',coalesce((select max(n) from (select count(*) n from public.match_events me join public.fixtures f on f.id=me.fixture_id where f.team_id=v_team and f.season_id=v_current_season and f.include_in_stats and lower(f.status) in ('ft','full_time','completed','complete','finished') and lower(me.event_type)='goal' and me.team_side='us' and me.player_id=v_player group by f.id) g),0)
 )));
end;
$function$
;

-- public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text)
CREATE OR REPLACE FUNCTION public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not private.player_portal_legacy_allowed(p_team_id) then
    raise exception 'Player portal link is incomplete';
  end if;
  return private.player_portal_first_time_setup_internal(
    p_team_id,p_player_id,p_date_of_birth,p_new_pin
  );
end;
$function$
;

-- public.player_portal_first_time_setup_v2(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text, p_portal_token uuid)
CREATE OR REPLACE FUNCTION public.player_portal_first_time_setup_v2(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text, p_portal_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not private.player_portal_token_valid(p_team_id,p_portal_token) then
    raise exception 'Player portal link is invalid';
  end if;
  return private.player_portal_first_time_setup_internal(
    p_team_id,p_player_id,p_date_of_birth,p_new_pin
  );
end;
$function$
;

-- public.player_portal_list_players(p_team_id uuid)
CREATE OR REPLACE FUNCTION public.player_portal_list_players(p_team_id uuid)
 RETURNS TABLE(player_id uuid, display_name text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not private.player_portal_legacy_allowed(p_team_id) then
    raise exception 'Player portal link is incomplete';
  end if;

  return query
  select p.id,p.display_name
  from public.player_portal_credentials c
  join public.players p on p.id=c.player_id
  join public.team_players tp on tp.team_id=c.team_id and tp.player_id=c.player_id and tp.active
  where c.team_id=p_team_id and c.active and p.active
  order by p.display_name;
end;
$function$
;

-- public.player_portal_list_players_v2(p_team_id uuid, p_portal_token uuid)
CREATE OR REPLACE FUNCTION public.player_portal_list_players_v2(p_team_id uuid, p_portal_token uuid)
 RETURNS TABLE(player_id uuid, display_name text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not private.player_portal_token_valid(p_team_id,p_portal_token) then
    raise exception 'Player portal link is invalid';
  end if;

  return query
  select p.id,p.display_name
  from public.player_portal_credentials c
  join public.players p on p.id=c.player_id
  join public.team_players tp on tp.team_id=c.team_id and tp.player_id=c.player_id and tp.active
  where c.team_id=p_team_id and c.active and p.active
  order by p.display_name;
end;
$function$
;

-- public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text)
CREATE OR REPLACE FUNCTION public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not private.player_portal_legacy_allowed(p_team_id) then
    raise exception 'Player portal link is incomplete';
  end if;
  return private.player_portal_login_internal(p_team_id,p_player_id,p_pin);
end;
$function$
;

-- public.player_portal_login_v2(p_team_id uuid, p_player_id uuid, p_pin text, p_portal_token uuid)
CREATE OR REPLACE FUNCTION public.player_portal_login_v2(p_team_id uuid, p_player_id uuid, p_pin text, p_portal_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if not private.player_portal_token_valid(p_team_id,p_portal_token) then
    raise exception 'Player portal link is invalid';
  end if;
  return private.player_portal_login_internal(p_team_id,p_player_id,p_pin);
end;
$function$
;

-- public.player_portal_logout(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_logout(p_token text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  delete from public.player_portal_sessions
  where token_hash=encode(extensions.digest(p_token,'sha256'),'hex');
$function$
;

-- public.player_portal_payment_link(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_payment_link(p_token text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_data jsonb;
  v_team uuid;
  v_season uuid;
  v_template text;
  v_amount integer;
  v_link text;
begin
  select s.team_id,se.id into v_team,v_season
  from public.player_portal_sessions s
  join public.teams t on t.id=s.team_id
  left join public.seasons se on se.club_id=t.club_id and se.label=t.season_label
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();
  if v_team is null then raise exception 'Player session expired'; end if;

  select payment_url_template into v_template
  from public.subs_settings
  where team_id=v_team and season_id=v_season and active
  order by updated_at desc limit 1;

  if coalesce(v_template,'')='' then return null; end if;
  v_data:=public.player_portal_data(p_token);
  v_amount:=coalesce((v_data->'subs'->>'outstanding_pence')::integer,0);
  if v_amount<=0 then return null; end if;

  v_link:=replace(v_template,'{amount}',to_char(v_amount/100.0,'FM999999990.00'));
  v_link:=replace(v_link,'{reference}','FootballPASubs');
  return v_link;
end;
$function$
;

-- public.player_portal_resolve_team(p_portal_token uuid)
CREATE OR REPLACE FUNCTION public.player_portal_resolve_team(p_portal_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    declare
      v_result jsonb;
    begin
      select jsonb_build_object(
        'team_id', t.id,
        'team_name', t.name,
        'club_name', c.name,
        'badge_url', coalesce(t.badge_url,c.badge_url,''),
        'primary_colour', coalesce(c.primary_colour,'')
      )
      into v_result
      from public.team_settings ts
      join public.teams t on t.id=ts.team_id
      join public.clubs c on c.id=t.club_id
      where ts.player_portal_token=p_portal_token
        and t.active
      limit 1;

      if v_result is null then
        raise exception 'This player portal link is not valid.';
      end if;

      return v_result;
    end;
    $function$
;

-- public.player_portal_set_availability(p_token text, p_fixture_id uuid, p_available boolean)
CREATE OR REPLACE FUNCTION public.player_portal_set_availability(p_token text, p_fixture_id uuid, p_available boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_team uuid;
  v_player uuid;
  v_fixture_team uuid;
  v_season uuid;
  v_kick_off timestamptz;
  v_status text;
begin
  select s.team_id,s.player_id
    into v_team,v_player
  from public.player_portal_sessions s
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
    and s.expires_at>now();

  if v_team is null or v_player is null then
    raise exception 'Player session expired';
  end if;

  select f.team_id,f.season_id,f.kick_off,f.status
    into v_fixture_team,v_season,v_kick_off,v_status
  from public.fixtures f
  join public.fixture_availability_polls ap on ap.fixture_id=f.id
  where f.id=p_fixture_id;

  if v_fixture_team is null or v_fixture_team is distinct from v_team then
    raise exception 'Availability poll not found';
  end if;
  if v_kick_off is not null and v_kick_off<=now() then
    raise exception 'Availability has closed for this match';
  end if;
  if lower(coalesce(v_status,'')) in ('cancelled','postponed') then
    raise exception 'Availability is closed for this match';
  end if;

  insert into public.fixture_availability_responses(
    fixture_id,team_id,season_id,player_id,available,responded_at,updated_at
  )
  values(p_fixture_id,v_team,v_season,v_player,p_available,now(),now())
  on conflict(fixture_id,player_id) do update set
    available=excluded.available,
    responded_at=now(),
    updated_at=now();
end;
$function$
;

-- public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text, p_paid_subs boolean)
CREATE OR REPLACE FUNCTION public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text DEFAULT NULL::text, p_paid_subs boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_team uuid;
  v_player uuid;
  v_template uuid;
  v_fixture uuid;
  v_ballot uuid;
  v_rank_q uuid;
  v_fun_q uuid;
  v_has_saved_squad boolean := false;
begin
  select s.team_id,s.player_id into v_team,v_player
  from public.player_portal_sessions s
  where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex') and s.expires_at>now();

  if v_player is null then raise exception 'Player session expired'; end if;

  select ve.template_id,ve.fixture_id
    into v_template,v_fixture
  from public.voting_events ve
  where ve.id=p_event_id and ve.team_id=v_team and ve.status='open'
    and (ve.opens_at is null or ve.opens_at<=now())
    and (ve.closes_at is null or ve.closes_at>now());

  if v_template is null then raise exception 'Voting is not open'; end if;

  if p_rank1 is null or p_rank2 is null or p_rank3 is null
     or p_rank1=p_rank2 or p_rank1=p_rank3 or p_rank2=p_rank3 then
    raise exception 'Choose three different players';
  end if;

  if v_fixture is not null then
    select exists(
      select 1 from public.match_squads ms
      where ms.fixture_id=v_fixture and ms.selected
    ) into v_has_saved_squad;
  end if;

  if exists(
    select 1
    from (values(p_rank1),(p_rank2),(p_rank3),(p_fun)) x(id)
    where id is not null
      and not (
        case
          when v_has_saved_squad then exists(
            select 1
            from public.match_squads ms
            join public.players p on p.id=ms.player_id
            where ms.fixture_id=v_fixture
              and ms.player_id=x.id
              and ms.selected
              and p.active
          )
          else exists(
            select 1
            from public.team_players tp
            join public.players p on p.id=tp.player_id
            where tp.team_id=v_team
              and tp.player_id=x.id
              and tp.active
              and p.active
          )
        end
      )
  ) then
    raise exception 'Invalid player selection';
  end if;

  select id into v_rank_q
  from public.voting_questions
  where template_id=v_template and question_type='ranked'
  order by sort_order
  limit 1;

  select id into v_fun_q
  from public.voting_questions
  where template_id=v_template and question_type='single'
  order by sort_order
  limit 1;

  select id into v_ballot
  from public.voting_ballots
  where event_id=p_event_id and voter_key='portal:'||v_player::text
  limit 1;

  if v_ballot is null then
    insert into public.voting_ballots(event_id,voter_key,metadata)
    values(
      p_event_id,
      'portal:'||v_player::text,
      jsonb_build_object('paid_subs',p_paid_subs,'source','player_portal')
    )
    returning id into v_ballot;
  else
    delete from public.voting_selections where ballot_id=v_ballot;
    update public.voting_ballots
    set submitted_at=now(),
        metadata=jsonb_build_object('paid_subs',p_paid_subs,'source','player_portal')
    where id=v_ballot;
  end if;

  insert into public.voting_selections(ballot_id,question_id,player_id,rank,points)
  values
    (v_ballot,v_rank_q,p_rank1,1,3),
    (v_ballot,v_rank_q,p_rank2,2,2),
    (v_ballot,v_rank_q,p_rank3,3,1);

  if v_fun_q is not null and p_fun is not null then
    insert into public.voting_selections(ballot_id,question_id,player_id,rank,points,reason)
    values(v_ballot,v_fun_q,p_fun,1,1,nullif(trim(p_reason),''));
  end if;

  return jsonb_build_object('ok',true,'ballot_id',v_ballot);
end;
$function$
;

-- public.player_portal_subs_credit(p_token text)
CREATE OR REPLACE FUNCTION public.player_portal_subs_credit(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v_team uuid;v_player uuid;
begin
 select s.team_id,s.player_id into v_team,v_player from public.player_portal_sessions s
 where s.token_hash=encode(extensions.digest(p_token,'sha256'),'hex')
 and s.expires_at>now();
 if v_player is null then raise exception 'Player session expired';end if;
 return public.subs_player_credit_snapshot(v_team,v_player);
end;
$function$
;

-- public.prepare_team_access_invite(p_team_id uuid, p_email text, p_role text, p_access_level_id uuid)
CREATE OR REPLACE FUNCTION public.prepare_team_access_invite(p_team_id uuid, p_email text, p_role text, p_access_level_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_email text:=lower(trim(coalesce(p_email,'')));
  v_role text:=lower(trim(coalesce(p_role,'')));
  v_permissions text[]:='{}'::text[];
  v_user auth.users%rowtype;
  v_pending public.pending_team_access%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  if v_email='' or position('@' in v_email)=0 then raise exception 'Enter a valid email address'; end if;
  if v_role not in ('team_admin','manager','coach','treasurer') then raise exception 'Unsupported staff role'; end if;

  if p_access_level_id is not null then
    select permissions into v_permissions
    from public.team_access_levels
    where id=p_access_level_id and team_id=p_team_id and active;
    if not found then raise exception 'Access level not found'; end if;
  end if;

  insert into public.pending_team_access(
    team_id,email,role,permissions,access_level_id,active,claimed_at,created_by,updated_at
  )
  values(
    p_team_id,v_email,v_role,coalesce(v_permissions,'{}'::text[]),p_access_level_id,true,null,auth.uid(),now()
  )
  on conflict(team_id,email) do update
    set role=excluded.role,
        permissions=excluded.permissions,
        access_level_id=excluded.access_level_id,
        active=true,
        claimed_at=null,
        created_by=excluded.created_by,
        updated_at=now()
  returning * into v_pending;

  select * into v_user
  from auth.users
  where lower(email)=v_email
  limit 1;

  if found then
    insert into public.team_memberships(team_id,user_id,role,permissions,active,access_level_id)
    values(p_team_id,v_user.id,v_role,coalesce(v_permissions,'{}'::text[]),true,p_access_level_id)
    on conflict(team_id,user_id) do update
      set role=excluded.role,
          permissions=excluded.permissions,
          access_level_id=excluded.access_level_id,
          active=true,
          updated_at=now();

    update public.pending_team_access
    set claimed_at=now(),updated_at=now()
    where id=v_pending.id;

    return jsonb_build_object(
      'status','existing_account',
      'email',v_email,
      'user_id',v_user.id,
      'email_confirmed',v_user.email_confirmed_at is not null
    );
  end if;

  return jsonb_build_object(
    'status','pending',
    'email',v_email,
    'pending_id',v_pending.id
  );
end;
$function$
;

-- public.prevent_locked_training_attendance_change()
CREATE OR REPLACE FUNCTION public.prevent_locked_training_attendance_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_session_id uuid;
  v_locked_at timestamptz;
begin
  v_session_id := case when tg_op = 'DELETE' then old.session_id else new.session_id end;

  select locked_at
  into v_locked_at
  from public.training_sessions
  where id = v_session_id;

  if v_locked_at is not null then
    raise exception 'This training session is locked. Unlock it before changing attendance.';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$
;

-- public.preview_player_dashboard(p_team_id uuid, p_player_id uuid)
CREATE OR REPLACE FUNCTION public.preview_player_dashboard(p_team_id uuid, p_player_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
DECLARE
 v_team uuid; v_player uuid; v_season uuid;
 v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.can_manage_players(p_team_id) THEN
  RAISE EXCEPTION 'Manager permission required for player preview';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.team_players tp JOIN public.teams t ON t.id=tp.team_id
 JOIN public.seasons se ON se.club_id=t.club_id AND se.label=t.season_label
 WHERE tp.team_id=p_team_id AND tp.player_id=p_player_id AND tp.season_id=se.id AND tp.active) THEN
  RAISE EXCEPTION 'Selected player is not active in this team season';
 END IF;
 v_team:=p_team_id;
 v_player:=p_player_id;
 -- Limited portal access must not be expanded to whole-squad historical reporting.
 IF EXISTS (SELECT 1 FROM public.portal_player_limits
            WHERE team_id=v_team AND player_id=v_player AND limited)
 THEN RAISE EXCEPTION 'Full dashboard is not available for a limited player account'; END IF;
 SELECT se.id INTO v_season FROM public.teams t
 JOIN public.seasons se ON se.club_id=t.club_id AND se.label=t.season_label
 WHERE t.id=v_team ORDER BY se.created_at DESC LIMIT 1;
 IF v_season IS NULL THEN RAISE EXCEPTION 'No active season available'; END IF;

 WITH safe_fixtures AS (
  SELECT f.id,f.opponent,f.venue,f.competition,f.kick_off,f.status,f.home_score,f.away_score,f.include_in_stats
  FROM public.fixtures f
  WHERE f.team_id=v_team AND f.season_id=v_season AND f.include_in_stats
 ),
 safe_sessions AS (
  SELECT ts.id,ts.session_date FROM public.training_sessions ts
  WHERE ts.team_id=v_team
    AND ts.session_date >= coalesce((SELECT starts_on FROM public.seasons WHERE id=v_season),date_trunc('year',now())::date)
    AND ts.session_date <= coalesce((SELECT ends_on FROM public.seasons WHERE id=v_season),now()::date + interval '1 year')
 )
 SELECT jsonb_build_object(
  'team',jsonb_build_object('id',t.id,'name',t.name,'match_format',t.match_format,'season_label',t.season_label),
  'club',jsonb_build_object('name',c.name,'primary_colour',c.primary_colour),
  'season',jsonb_build_object('id',v_season,'label',se.label),
  'settings',jsonb_build_object('capture_assists',ts.capture_assists,'period_count',ts.period_count,'period_minutes',ts.period_minutes),
  'fixtures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY f.kick_off) FROM safe_fixtures f),'[]'::jsonb),
  'players',coalesce((SELECT jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name,
    'first_name',p.first_name,'last_name',p.last_name,'shirt_number',p.shirt_number,'rosterActive',tp.active)
    ORDER BY tp.active DESC,p.display_name)
    FROM public.team_players tp JOIN public.players p ON p.id=tp.player_id
    WHERE tp.team_id=v_team AND tp.season_id=v_season),'[]'::jsonb),
  'events',coalesce((SELECT jsonb_agg(jsonb_build_object(
    'fixture_id',e.fixture_id,'event_type',e.event_type,'player_id',e.player_id,
    'related_player_id',e.related_player_id,'minute',e.minute,'stoppage_minute',e.stoppage_minute,
    'zone',e.zone,'team_side',e.team_side,'created_at',e.created_at,
    'details',jsonb_build_object('goal_type',e.details->>'goal_type',
                                'origin_zone',e.details->>'origin_zone',
                                'assist_zone',e.details->>'assist_zone'))
    ORDER BY e.created_at)
    FROM public.match_events e JOIN safe_fixtures f ON f.id=e.fixture_id
    WHERE e.event_type IN ('goal','red','red_card')),'[]'::jsonb),
  'lineups',coalesce((SELECT jsonb_agg(jsonb_build_object('fixture_id',ml.fixture_id,
    'player_id',ml.player_id,'starter',ml.starter))
    FROM public.match_lineups ml JOIN safe_fixtures f ON f.id=ml.fixture_id),'[]'::jsonb),
  'subs',coalesce((SELECT jsonb_agg(jsonb_build_object('fixture_id',su.fixture_id,
    'player_on_id',su.player_on_id,'player_off_id',su.player_off_id,'minute',su.minute,
    'stoppage_minute',su.stoppage_minute,'created_at',su.created_at))
    FROM public.substitutions su JOIN safe_fixtures f ON f.id=su.fixture_id),'[]'::jsonb),
  'sessions',coalesce((SELECT jsonb_agg(jsonb_build_object('id',ss.id,'session_date',ss.session_date))
    FROM safe_sessions ss),'[]'::jsonb),
  'attendance',coalesce((SELECT jsonb_agg(jsonb_build_object('session_id',ta.session_id,
    'player_id',ta.player_id,'status',ta.status))
    FROM public.training_attendance ta JOIN safe_sessions ss ON ss.id=ta.session_id
    WHERE ta.player_id IN (SELECT tp.player_id FROM public.team_players tp
      WHERE tp.team_id=v_team AND tp.season_id=v_season)),'[]'::jsonb)
 ) INTO v_result
 FROM public.teams t JOIN public.clubs c ON c.id=t.club_id
 JOIN public.seasons se ON se.id=v_season
 LEFT JOIN public.team_settings ts ON ts.team_id=t.id
 WHERE t.id=v_team;
 RETURN v_result;
END
$function$
;

-- public.preview_player_portal(p_team_id uuid, p_player_id uuid)
CREATE OR REPLACE FUNCTION public.preview_player_portal(p_team_id uuid, p_player_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
DECLARE v_token text; v_hash text; v_data jsonb; v_credit jsonb; v_availability jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.can_manage_players(p_team_id) THEN
  RAISE EXCEPTION 'Manager permission required for player preview';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.team_players tp JOIN public.teams t ON t.id=tp.team_id
   JOIN public.seasons s ON s.club_id=t.club_id AND s.label=t.season_label
   WHERE tp.team_id=p_team_id AND tp.player_id=p_player_id AND tp.season_id=s.id AND tp.active)
 THEN RAISE EXCEPTION 'Selected player is not active in this team season'; END IF;
 v_token:=encode(gen_random_bytes(32),'hex');
 v_hash:=encode(extensions.digest(v_token,'sha256'),'hex');
 INSERT INTO public.player_portal_sessions(token_hash,team_id,player_id,expires_at)
 VALUES(v_hash,p_team_id,p_player_id,now()+interval '2 minutes');
 BEGIN
   v_data:=public.player_portal_data_v2(v_token);
   v_credit:=public.player_portal_subs_credit(v_token);
   v_availability:=public.player_portal_availability(v_token);
 EXCEPTION WHEN OTHERS THEN
   DELETE FROM public.player_portal_sessions WHERE token_hash=v_hash;
   RAISE;
 END;
 DELETE FROM public.player_portal_sessions WHERE token_hash=v_hash;
 -- No impersonation token or session is returned to the browser; only a read-only snapshot.
 RETURN jsonb_build_object('data',v_data,'credit',v_credit,'availability',v_availability);
END
$function$
;

-- public.record_monzo_payment(p_secret text, p_tx jsonb)
CREATE OR REPLACE FUNCTION public.record_monzo_payment(p_secret text, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  conn public.monzo_connections;
  v_amount integer := coalesce((p_tx->>'amount')::integer, 0);
  v_cp jsonb := coalesce(p_tx->'counterparty', '{}'::jsonb);
  v_name text := nullif(btrim(coalesce(v_cp->>'name', v_cp->>'preferred_name', '')), '');
  v_norm text;
  v_keys text[] := '{}';
  v_ref text := nullif(btrim(concat_ws(' ', nullif(p_tx->>'description', ''), nullif(p_tx->>'notes', ''))), '');
  v_charge integer;
  v_player uuid;
  v_method text;
  v_count integer;
  v_id uuid;
begin
  select * into conn from public.monzo_connections
   where monzo_account_id = p_tx->>'account_id' and active;
  if conn.id is null or conn.webhook_secret is distinct from p_secret then
    return jsonb_build_object('ok', false, 'reason', 'unknown_account');
  end if;

  -- Money in, in pounds, and not a pot transfer or top-up.
  if v_amount <= 0 or coalesce(p_tx->>'currency', '') <> 'GBP'
     or coalesce(p_tx->>'scheme', '') = 'uk_retail_pot' then
    return jsonb_build_object('ok', true, 'skipped', 'not_incoming_payment');
  end if;

  if exists (select 1 from public.monzo_payments where monzo_transaction_id = p_tx->>'id') then
    return jsonb_build_object('ok', true, 'skipped', 'duplicate');
  end if;

  -- Only explicit subs references enter the subs pipeline. Names or amount alone are insufficient.
  if coalesce(v_ref, '') !~* 'subs([^a-z]|$)' then
    return jsonb_build_object('ok', true, 'skipped', 'not_subs');
  end if;

  v_norm := public.monzo_normalise_name(v_name);
  if nullif(v_cp->>'user_id', '') is not null then v_keys := v_keys || ('monzo:' || (v_cp->>'user_id')); end if;
  if nullif(v_cp->>'account_number', '') is not null then
    v_keys := v_keys || ('acct:' || regexp_replace(coalesce(v_cp->>'sort_code', ''), '\D', '', 'g') || ':' || regexp_replace(v_cp->>'account_number', '\D', '', 'g'));
  end if;
  if v_norm is not null then v_keys := v_keys || ('name:' || v_norm); end if;

  -- 1. A remembered payer (account first, then name).
  select a.player_id into v_player
    from public.monzo_payer_aliases a
   where a.team_id = conn.team_id and a.match_key = any(v_keys)
   order by (a.match_key like 'name:%'), a.created_at desc
   limit 1;
  if v_player is not null then v_method := 'alias'; end if;

  -- 2. The account name is exactly one current player's name.
  if v_player is null and v_norm is not null then
    select count(distinct p.id), min(p.id::text)::uuid into v_count, v_player
      from public.team_players tp join public.players p on p.id = tp.player_id
     where tp.team_id = conn.team_id and tp.active
       and (public.monzo_normalise_name(p.display_name) = v_norm
            or public.monzo_normalise_name(concat_ws(' ', p.first_name, p.last_name)) = v_norm);
    if v_count = 1 then v_method := 'name'; else v_player := null; end if;
  end if;

  -- 2b. The payment reference contains exactly one current player's full name
  --     (payment links from the app put the player's name in the reference, and a parent
  --     paying for a player usually writes the player's name).
  if v_player is null and v_ref is not null then
    select count(distinct p.id), min(p.id::text)::uuid into v_count, v_player
      from public.team_players tp join public.players p on p.id = tp.player_id
     where tp.team_id = conn.team_id and tp.active
       and exists (select 1 from unnest(array[public.monzo_normalise_name(p.display_name),
                                              public.monzo_normalise_name(concat_ws(' ', p.first_name, p.last_name))]) n(v)
                    where n.v ~ ' ' and (' ' || public.monzo_normalise_name(v_ref) || ' ' like '% ' || n.v || ' %'
                           -- the app's own player link: "<PlayerName>Subs", e.g. "DanGilbertSubs"
                           or lower(regexp_replace(v_ref, '[^A-Za-z0-9]', '', 'g'))
                              like '%' || replace(n.v, ' ', '') || 'subs%'));
    if v_count = 1 then v_method := 'reference'; else v_player := null; end if;
  end if;

  -- 3. "J SMITH" style: first initial + surname, only if exactly one player fits.
  if v_player is null and v_norm ~ '^[a-z] [a-z]' then
    select count(distinct p.id), min(p.id::text)::uuid into v_count, v_player
      from public.team_players tp join public.players p on p.id = tp.player_id
     where tp.team_id = conn.team_id and tp.active
       and p.first_name is not null and p.last_name is not null
       and left(public.monzo_normalise_name(p.first_name), 1) = left(v_norm, 1)
       and public.monzo_normalise_name(p.last_name) = substr(v_norm, 3);
    if v_count = 1 then v_method := 'initial_surname'; else v_player := null; end if;
  end if;

  -- 4. Short and long first names with the same surname ("DANIEL GILBERT" <-> Dan Gilbert,
  --    "TOM SMITH" <-> Thomas Smith). Uses the first and last word of the account name, and
  --    only matches if exactly one player fits.
  if v_player is null and v_norm ~ ' ' then
    select count(distinct p.id), min(p.id::text)::uuid into v_count, v_player
      from public.team_players tp join public.players p on p.id = tp.player_id
      cross join lateral (select split_part(public.monzo_normalise_name(coalesce(p.first_name, split_part(p.display_name, ' ', 1))), ' ', 1) as fn,
                                 public.monzo_normalise_name(coalesce(p.last_name, regexp_replace(p.display_name, '^.* ', ''))) as ln) n
     where tp.team_id = conn.team_id and tp.active
       and length(n.fn) >= 2 and length(split_part(v_norm, ' ', 1)) >= 2
       and n.ln = regexp_replace(v_norm, '^.* ', '')
       and (n.fn like split_part(v_norm, ' ', 1) || '%' or split_part(v_norm, ' ', 1) like n.fn || '%');
    if v_count = 1 then v_method := 'short_name'; else v_player := null; end if;
  end if;

  -- Personal accounts receive other money too. Only keep an unknown payer's payment if it looks
  -- like subs: a whole number of games, or "sub" in the reference. Anything else is not stored.
  if v_player is null then
    select s.amount_pence into v_charge from public.subs_settings s
     where s.team_id = conn.team_id and s.active order by s.updated_at desc limit 1;
    if not (coalesce(v_ref, '') ~* 'sub'
            or (coalesce(v_charge, 0) > 0 and v_amount % v_charge = 0 and v_amount / v_charge <= 10)) then
      return jsonb_build_object('ok', true, 'skipped', 'not_subs');
    end if;
  end if;

  insert into public.monzo_payments (club_id, team_id, monzo_transaction_id, amount_pence, payer_name, payer_keys,
                                     reference, received_at, player_id, match_method, status)
  values (conn.club_id, conn.team_id, p_tx->>'id', v_amount, v_name, v_keys, v_ref,
          coalesce((p_tx->>'created')::timestamptz, now()), v_player, v_method,
          case when v_player is null then 'unmatched' else 'matched' end)
  on conflict (monzo_transaction_id) do nothing
  returning id into v_id;

  return jsonb_build_object('ok', true, 'payment_id', v_id, 'matched', v_player is not null, 'method', v_method);
end;
$function$
;

-- public.record_subs_payment(p_team_id uuid, p_season_id uuid, p_player_id uuid, p_amount_pence integer, p_method text, p_note text)
CREATE OR REPLACE FUNCTION public.record_subs_payment(p_team_id uuid, p_season_id uuid, p_player_id uuid, p_amount_pence integer, p_method text DEFAULT NULL::text, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid; v_club uuid;
begin
  if p_amount_pence is null or p_amount_pence <= 0 then raise exception 'Payment amount must be greater than zero'; end if;
  if not public.can_manage_subs(p_team_id) then raise exception 'You do not have Subs Admin permission'; end if;

  select t.club_id into v_club from public.teams t where t.id=p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;

  if not exists (
    select 1 from public.team_players tp
    where tp.team_id=p_team_id and tp.season_id=p_season_id and tp.player_id=p_player_id
  ) then raise exception 'Player is not in this team/season'; end if;

  insert into public.subs_payments(club_id,team_id,season_id,player_id,amount_pence,method,note,created_by)
  values(v_club,p_team_id,p_season_id,p_player_id,p_amount_pence,nullif(trim(p_method),''),nullif(trim(p_note),''),auth.uid())
  returning id into v_id;

  return v_id;
end;
$function$
;

-- public.remove_monzo_payer_alias(p_alias_id uuid)
CREATE OR REPLACE FUNCTION public.remove_monzo_payer_alias(p_alias_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select team_id into v_team from public.monzo_payer_aliases where id = p_alias_id;
  if v_team is null then raise exception 'Remembered payer not found'; end if;
  if not public.can_manage_subs(v_team) then raise exception 'You do not have permission to manage subs'; end if;
  delete from public.monzo_payer_aliases where id = p_alias_id;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.remove_team_staff_access(p_team_id uuid, p_user_id uuid)
CREATE OR REPLACE FUNCTION public.remove_team_staff_access(p_team_id uuid, p_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  update public.team_memberships
  set active=false,updated_at=now()
  where team_id=p_team_id and user_id=p_user_id
    and (role in ('team_admin','manager','coach','treasurer') or access_level_id is not null);
  return found;
end;
$function$
;

-- public.reset_match_centre_state(p_fixture_id uuid, p_formation text, p_xi jsonb)
CREATE OR REPLACE FUNCTION public.reset_match_centre_state(p_fixture_id uuid, p_formation text, p_xi jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz := clock_timestamp();
  v_team_id uuid;
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  select f.team_id into v_team_id
  from public.fixtures f
  where f.id=p_fixture_id;

  if v_team_id is null then
    raise exception 'Fixture not found';
  end if;

  delete from public.match_events where fixture_id=p_fixture_id;
  delete from public.substitutions where fixture_id=p_fixture_id;

  insert into public.match_states(
    fixture_id,phase,elapsed_seconds,running,home_score,away_score,formation,current_xi,
    match_started_at,running_started_at,updated_by,updated_at
  )
  values(
    p_fixture_id,'PRE-MATCH',0,false,0,0,
    coalesce(nullif(p_formation,''),'4-2-3-1'),
    case when p_xi is not null and jsonb_typeof(p_xi)='object' then p_xi else '{}'::jsonb end,
    null,null,auth.uid(),v_now
  )
  on conflict(fixture_id) do update set
    phase='PRE-MATCH',
    elapsed_seconds=0,
    running=false,
    home_score=0,
    away_score=0,
    formation=excluded.formation,
    current_xi=excluded.current_xi,
    match_started_at=null,
    running_started_at=null,
    updated_by=auth.uid(),
    updated_at=v_now;

  update public.fixtures
     set status='scheduled',home_score=0,away_score=0,updated_at=v_now
   where id=p_fixture_id;

  if public.can_manage_voting(v_team_id) then
    update public.voting_events
       set status='closed',closes_at=v_now,updated_at=v_now
     where fixture_id=p_fixture_id and status='open';
  end if;

  return jsonb_build_object(
    'phase','PRE-MATCH',
    'running',false,
    'home_score',0,
    'away_score',0,
    'status','scheduled',
    'updated_at',v_now
  );
end;
$function$
;

-- public.rotate_team_public_token(p_team_id uuid, p_kind text)
CREATE OR REPLACE FUNCTION public.rotate_team_public_token(p_team_id uuid, p_kind text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_token uuid:=gen_random_uuid();
  v_kind text:=lower(trim(coalesce(p_kind,'')));
begin
  if not public.can_manage_team(p_team_id) then
    raise exception 'You do not have permission to rotate public links for this team';
  end if;

  if not exists(select 1 from public.team_settings where team_id=p_team_id) then
    raise exception 'Team settings not found';
  end if;

  if v_kind='portal' then
    update public.team_settings
    set player_portal_token=v_token,updated_at=now(),updated_by=auth.uid()
    where team_id=p_team_id;
    delete from public.player_portal_sessions where team_id=p_team_id;
  elsif v_kind='scoreboard' then
    update public.team_settings
    set scoreboard_token=v_token,updated_at=now(),updated_by=auth.uid()
    where team_id=p_team_id;
  elsif v_kind='calendar' then
    update public.team_settings
    set fixture_calendar_token=v_token,updated_at=now(),updated_by=auth.uid()
    where team_id=p_team_id;
  else
    raise exception 'Unknown public link type';
  end if;

  return v_token;
end;
$function$
;

-- public.save_fixture_squad(p_fixture_id uuid, p_player_ids uuid[])
CREATE OR REPLACE FUNCTION public.save_fixture_squad(p_fixture_id uuid, p_player_ids uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_team uuid;
  v_season uuid;
  v_count integer:=0;
begin
  select f.team_id,f.season_id into v_team,v_season
  from public.fixtures f where f.id=p_fixture_id;

  if v_team is null then raise exception 'Fixture not found'; end if;
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'You do not have permission to manage this match';
  end if;

  if exists (
    select 1
    from unnest(coalesce(p_player_ids,'{}'::uuid[])) x(player_id)
    where not exists (
      select 1 from public.team_players tp
      where tp.team_id=v_team
        and tp.player_id=x.player_id
        and tp.active
        and (v_season is null or tp.season_id=v_season or tp.season_id is null)
    )
  ) then
    raise exception 'Squad contains a player who is not active for this team/season';
  end if;

  delete from public.match_squads where fixture_id=p_fixture_id;

  insert into public.match_squads(fixture_id,player_id,squad_role,selected,created_at,updated_at)
  select p_fixture_id,x.player_id,'outfield',true,now(),now()
  from (
    select distinct player_id
    from unnest(coalesce(p_player_ids,'{}'::uuid[])) u(player_id)
  ) x;

  get diagnostics v_count=row_count;
  return v_count;
end;
$function$
;

-- public.save_match_centre_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_home_score integer, p_away_score integer, p_formation text, p_xi jsonb, p_events jsonb, p_substitutions jsonb)
CREATE OR REPLACE FUNCTION public.save_match_centre_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_home_score integer, p_away_score integer, p_formation text, p_xi jsonb, p_events jsonb, p_substitutions jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  phase_text text := coalesce(p_phase,'PRE-MATCH');
  fixture_status text;
  existing_status text;
  v_team_id uuid;
  v_season_id uuid;
  v_voting_enabled boolean := false;
  v_should_open_voting boolean := false;
  v_now timestamptz := clock_timestamp();
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  if exists (
    select 1
    from public.match_events me
    where me.fixture_id = p_fixture_id
      and coalesce(me.details->>'server_protected','false') = 'true'
  ) and not exists (
    select 1
    from jsonb_array_elements(
      case when p_events is not null and jsonb_typeof(p_events)='array'
           then p_events else '[]'::jsonb end
    ) e
    where coalesce(e->'details'->>'server_protected','false') = 'true'
  ) then
    raise exception 'Match data changed on the server. Refresh Match Centre before continuing.';
  end if;

  select f.status,f.team_id,f.season_id
  into existing_status,v_team_id,v_season_id
  from public.fixtures f
  where f.id=p_fixture_id;

  if existing_status='completed'
     and upper(phase_text) not in ('FULL-TIME','FULL TIME','FT') then
    return;
  end if;

  fixture_status := case
    when upper(phase_text) in ('FULL-TIME','FULL TIME','FT') then 'completed'
    when upper(phase_text)='PRE-MATCH' then 'scheduled'
    else 'live'
  end;

  v_should_open_voting := fixture_status='completed';

  insert into public.match_states(
    fixture_id,phase,elapsed_seconds,running,home_score,away_score,formation,current_xi,
    match_started_at,running_started_at,updated_by,updated_at
  )
  values(
    p_fixture_id,
    phase_text,
    greatest(coalesce(p_elapsed_seconds,0),0),
    case when fixture_status='completed' then false else coalesce(p_running,false) end,
    greatest(coalesce(p_home_score,0),0),
    greatest(coalesce(p_away_score,0),0),
    coalesce(nullif(p_formation,''),'4-2-3-1'),
    case when p_xi is not null and jsonb_typeof(p_xi)='object' then p_xi else '{}'::jsonb end,
    case when fixture_status in ('live','completed') then v_now else null end,
    case when fixture_status='live' and coalesce(p_running,false) then v_now else null end,
    auth.uid(),
    v_now
  )
  on conflict(fixture_id) do update set
    phase=excluded.phase,
    elapsed_seconds=excluded.elapsed_seconds,
    running=excluded.running,
    home_score=excluded.home_score,
    away_score=excluded.away_score,
    formation=excluded.formation,
    current_xi=excluded.current_xi,
    match_started_at=case
      when fixture_status in ('live','completed')
        then coalesce(public.match_states.match_started_at,excluded.match_started_at)
      else public.match_states.match_started_at
    end,
    running_started_at=case
      when fixture_status='live' and excluded.running then v_now
      else null
    end,
    updated_by=auth.uid(),
    updated_at=v_now;

  update public.fixtures
  set home_score=greatest(coalesce(p_home_score,0),0),
      away_score=greatest(coalesce(p_away_score,0),0),
      status=fixture_status,
      updated_at=v_now
  where id=p_fixture_id;

  delete from public.match_events where fixture_id=p_fixture_id;
  if p_events is not null and jsonb_typeof(p_events)='array' then
    insert into public.match_events(
      fixture_id,event_type,player_id,related_player_id,minute,stoppage_minute,zone,team_side,details,created_by,updated_at
    )
    select
      p_fixture_id,
      coalesce(nullif(e->>'type',''),'note'),
      case when nullif(e->>'player_id','') is null then null else (e->>'player_id')::uuid end,
      case when nullif(e->>'related_player_id','') is null then null else (e->>'related_player_id')::uuid end,
      nullif(e->>'minute','')::integer,
      coalesce(nullif(e->>'stoppage_minute','')::integer,0),
      case
        when nullif(regexp_replace(coalesce(e->>'zone',''),'[^0-9]','','g'),'') is null then null
        else regexp_replace(e->>'zone','[^0-9]','','g')::integer
      end,
      coalesce(nullif(e->>'team_side',''),'us'),
      coalesce(e->'details','{}'::jsonb),
      auth.uid(),
      v_now
    from jsonb_array_elements(p_events) e;
  end if;

  delete from public.substitutions where fixture_id=p_fixture_id;
  if p_substitutions is not null and jsonb_typeof(p_substitutions)='array' then
    insert into public.substitutions(
      fixture_id,player_off_id,player_on_id,minute,stoppage_minute,created_by
    )
    select
      p_fixture_id,
      case when nullif(s->>'player_off_id','') is null then null else (s->>'player_off_id')::uuid end,
      case when nullif(s->>'player_on_id','') is null then null else (s->>'player_on_id')::uuid end,
      greatest(coalesce(nullif(s->>'minute','')::integer,0),0),
      greatest(coalesce(nullif(s->>'stoppage_minute','')::integer,0),0),
      auth.uid()
    from jsonb_array_elements(p_substitutions) s;
  end if;

  select coalesce(tf.voting,false)
  into v_voting_enabled
  from public.team_features tf
  where tf.team_id=v_team_id;

  if v_should_open_voting
     and coalesce(v_voting_enabled,false)
     and public.can_manage_voting(v_team_id) then
    begin
      perform public.set_voting_open_event(v_team_id,v_season_id,p_fixture_id,true);
    exception when others then
      raise notice 'Voting did not auto-open for fixture %: %',p_fixture_id,sqlerrm;
    end;
  end if;
end;
$function$
;

-- public.save_match_lineup_positions(p_fixture_id uuid, p_positions jsonb)
CREATE OR REPLACE FUNCTION public.save_match_lineup_positions(p_fixture_id uuid, p_positions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz := clock_timestamp();
  v_positions jsonb := coalesce(p_positions, '{}'::jsonb);
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  if jsonb_typeof(v_positions) <> 'object' then
    raise exception 'Lineup positions must be a JSON object';
  end if;

  insert into public.match_states(
    fixture_id,
    lineup_positions,
    updated_by,
    updated_at
  )
  values(
    p_fixture_id,
    v_positions,
    auth.uid(),
    v_now
  )
  on conflict(fixture_id) do update set
    lineup_positions = excluded.lineup_positions,
    updated_by = auth.uid(),
    updated_at = v_now;

  return jsonb_build_object(
    'positions', v_positions,
    'updated_at', v_now
  );
end;
$function$
;

-- public.save_match_runtime_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_formation text, p_xi jsonb)
CREATE OR REPLACE FUNCTION public.save_match_runtime_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_formation text, p_xi jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  phase_text text := coalesce(p_phase,'PRE-MATCH');
  fixture_status text;
  existing_status text;
  v_team_id uuid;
  v_season_id uuid;
  v_voting_enabled boolean := false;
  v_now timestamptz := clock_timestamp();
  v_score jsonb;
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  select f.status,f.team_id,f.season_id
    into existing_status,v_team_id,v_season_id
  from public.fixtures f
  where f.id = p_fixture_id;

  if existing_status is null then
    raise exception 'Fixture not found';
  end if;

  if existing_status='completed'
     and upper(phase_text) not in ('FULL-TIME','FULL TIME','FT') then
    return jsonb_build_object('ignored',true,'reason','completed_match');
  end if;

  fixture_status := case
    when upper(phase_text) in ('FULL-TIME','FULL TIME','FT') then 'completed'
    when upper(phase_text)='PRE-MATCH' then 'scheduled'
    else 'live'
  end;

  insert into public.match_states(
    fixture_id,phase,elapsed_seconds,running,home_score,away_score,formation,current_xi,
    match_started_at,running_started_at,updated_by,updated_at
  )
  values(
    p_fixture_id,
    phase_text,
    greatest(coalesce(p_elapsed_seconds,0),0),
    case when fixture_status='completed' then false else coalesce(p_running,false) end,
    0,
    0,
    coalesce(nullif(p_formation,''),'4-2-3-1'),
    case when p_xi is not null and jsonb_typeof(p_xi)='object' then p_xi else '{}'::jsonb end,
    case when fixture_status in ('live','completed') then v_now else null end,
    case when fixture_status='live' and coalesce(p_running,false) then v_now else null end,
    auth.uid(),
    v_now
  )
  on conflict(fixture_id) do update set
    phase=excluded.phase,
    elapsed_seconds=excluded.elapsed_seconds,
    running=excluded.running,
    formation=excluded.formation,
    current_xi=excluded.current_xi,
    match_started_at=case
      when fixture_status in ('live','completed')
        then coalesce(public.match_states.match_started_at,excluded.match_started_at)
      else public.match_states.match_started_at
    end,
    running_started_at=case
      when fixture_status='live' and excluded.running then v_now
      else null
    end,
    updated_by=auth.uid(),
    updated_at=v_now;

  update public.fixtures
     set status=fixture_status,
         updated_at=v_now
   where id=p_fixture_id;

  v_score := public.sync_match_event_score(p_fixture_id);

  select coalesce(tf.voting,false)
    into v_voting_enabled
  from public.team_features tf
  where tf.team_id=v_team_id;

  if fixture_status='completed'
     and coalesce(v_voting_enabled,false)
     and public.can_manage_voting(v_team_id) then
    begin
      perform public.set_voting_open_event(v_team_id,v_season_id,p_fixture_id,true);
    exception when others then
      raise notice 'Voting did not auto-open for fixture %: %',p_fixture_id,sqlerrm;
    end;
  end if;

  return coalesce(v_score,'{}'::jsonb)
    || jsonb_build_object(
      'phase',phase_text,
      'running',case when fixture_status='completed' then false else coalesce(p_running,false) end,
      'status',fixture_status
    );
end;
$function$
;

-- public.save_subs_settings(p_team_id uuid, p_season_id uuid, p_charge_model text, p_amount_pence integer)
CREATE OR REPLACE FUNCTION public.save_subs_settings(p_team_id uuid, p_season_id uuid, p_charge_model text, p_amount_pence integer)
 RETURNS subs_settings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_team public.teams%rowtype;
  v_setting public.subs_settings%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if p_charge_model not in ('per_game','annual') then
    raise exception 'Invalid charge model';
  end if;

  if p_amount_pence is null or p_amount_pence < 0 then
    raise exception 'Invalid amount';
  end if;

  select * into v_team from public.teams where id = p_team_id;
  if not found then raise exception 'Team not found'; end if;

  if not exists (
    select 1 from public.seasons s where s.id = p_season_id and s.club_id = v_team.club_id
  ) then
    raise exception 'Season does not belong to this club';
  end if;

  if not public.can_manage_subs(p_team_id) then
    raise exception 'You do not have permission to manage subs';
  end if;

  insert into public.subs_settings(club_id,team_id,season_id,charge_model,amount_pence,currency,active,created_by)
  values(v_team.club_id,p_team_id,p_season_id,p_charge_model,p_amount_pence,'GBP',true,auth.uid())
  on conflict(team_id,season_id) do update set
    charge_model=excluded.charge_model,
    amount_pence=excluded.amount_pence,
    currency=excluded.currency,
    active=true,
    updated_at=now()
  returning * into v_setting;

  return v_setting;
end;
$function$
;

-- public.save_team_access_level(p_team_id uuid, p_level_id uuid, p_name text, p_description text, p_permissions text[])
CREATE OR REPLACE FUNCTION public.save_team_access_level(p_team_id uuid, p_level_id uuid, p_name text, p_description text, p_permissions text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_name text:=trim(coalesce(p_name,''));
  v_permissions text[];
  v_row public.team_access_levels%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  if v_name='' then raise exception 'Access level name is required'; end if;

  select coalesce(array_agg(distinct lower(trim(x))) filter(where trim(x)<>''),'{}'::text[])
    into v_permissions
  from unnest(coalesce(p_permissions,'{}'::text[])) x;

  if exists (
    select 1 from unnest(v_permissions) x
    where x not in ('match','players','fixtures','settings','voting','subs','access','admin')
  ) then raise exception 'Unsupported permission'; end if;

  if p_level_id is null then
    insert into public.team_access_levels(team_id,name,description,permissions,created_by)
    values(p_team_id,v_name,nullif(trim(coalesce(p_description,'')),''),v_permissions,auth.uid())
    returning * into v_row;
  else
    update public.team_access_levels
    set name=v_name,
        description=nullif(trim(coalesce(p_description,'')),''),
        permissions=v_permissions,
        updated_at=now()
    where id=p_level_id and team_id=p_team_id
    returning * into v_row;
    if not found then raise exception 'Access level not found'; end if;
  end if;

  return to_jsonb(v_row);
end;
$function$
;

-- public.set_fixture_subs_paid(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_paid boolean)
CREATE OR REPLACE FUNCTION public.set_fixture_subs_paid(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_paid boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_club uuid;
  v_amount integer;
  v_opponent text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select t.club_id into v_club
  from public.teams t
  where t.id=p_team_id;

  if v_club is null then
    raise exception 'Team not found';
  end if;

  if not public.can_manage_subs(p_team_id) then
    raise exception 'You do not have Subs Admin permission';
  end if;

  select f.opponent into v_opponent
  from public.fixtures f
  where f.id=p_fixture_id
    and f.team_id=p_team_id
    and f.season_id=p_season_id
    and lower(coalesce(f.status,'')) <> 'cancelled';

  if v_opponent is null then
    raise exception 'Fixture not found for this team/season';
  end if;

  if not exists (
    select 1 from public.team_players tp
    where tp.team_id=p_team_id
      and tp.season_id=p_season_id
      and tp.player_id=p_player_id
      and tp.active
  ) then
    raise exception 'Player is not active in this team/season';
  end if;

  if not coalesce(p_paid,false) then
    delete from public.subs_payments sp
    where sp.team_id=p_team_id
      and sp.season_id=p_season_id
      and sp.fixture_id=p_fixture_id
      and sp.player_id=p_player_id
    returning sp.id into v_id;
    return v_id;
  end if;

  select ss.amount_pence into v_amount
  from public.subs_settings ss
  where ss.team_id=p_team_id
    and ss.season_id=p_season_id
    and ss.active
    and ss.charge_model='per_game'
  order by ss.updated_at desc
  limit 1;

  if v_amount is null or v_amount <= 0 then
    raise exception 'No active per-game subs charge is configured';
  end if;

  select sp.id into v_id
  from public.subs_payments sp
  where sp.fixture_id=p_fixture_id
    and sp.player_id=p_player_id
  limit 1;

  if v_id is not null then
    return v_id;
  end if;

  insert into public.subs_payments(
    club_id,team_id,season_id,player_id,fixture_id,
    amount_pence,method,note,created_by
  )
  values(
    v_club,p_team_id,p_season_id,p_player_id,p_fixture_id,
    v_amount,'Match subs','Paid for '||v_opponent,auth.uid()
  )
  returning id into v_id;

  return v_id;
end;
$function$
;

-- public.set_match_starting_lineup(p_fixture_id uuid, p_formation text, p_xi jsonb)
CREATE OR REPLACE FUNCTION public.set_match_starting_lineup(p_fixture_id uuid, p_formation text, p_xi jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k text;
  v jsonb;
  i integer := 0;
  player_uuid uuid;
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  if p_xi is null or jsonb_typeof(p_xi) <> 'object' then
    raise exception 'Starting lineup must be a JSON object';
  end if;

  delete from public.match_lineups
  where fixture_id=p_fixture_id
    and starter;

  for k,v in select * from jsonb_each(p_xi) loop
    if jsonb_typeof(v)='string' and trim(both '"' from v::text)<>'' then
      player_uuid := trim(both '"' from v::text)::uuid;
      insert into public.match_lineups(
        fixture_id,player_id,position_code,starter,sort_order,updated_at
      )
      values(
        p_fixture_id,player_uuid,k,true,i,now()
      );
      i := i + 1;
    end if;
  end loop;

  update public.match_states
  set formation=coalesce(nullif(p_formation,''),formation),
      current_xi=p_xi,
      updated_by=auth.uid(),
      updated_at=now()
  where fixture_id=p_fixture_id;
end;
$function$
;

-- public.set_my_fixture_availability(p_fixture_id uuid, p_available boolean)
CREATE OR REPLACE FUNCTION public.set_my_fixture_availability(p_fixture_id uuid, p_available boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_team uuid;
  v_season uuid;
  v_player uuid;
  v_kick_off timestamptz;
  v_status text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select f.team_id,f.season_id,f.kick_off,f.status
    into v_team,v_season,v_kick_off,v_status
  from public.fixtures f
  join public.fixture_availability_polls ap on ap.fixture_id=f.id
  where f.id=p_fixture_id;

  if v_team is null then raise exception 'Availability poll not found'; end if;
  if v_kick_off is not null and v_kick_off<=now() then
    raise exception 'Availability has closed for this match';
  end if;
  if lower(coalesce(v_status,'')) in ('cancelled','postponed') then
    raise exception 'Availability is closed for this match';
  end if;

  select tm.player_id into v_player
  from public.team_memberships tm
  where tm.team_id=v_team
    and tm.user_id=auth.uid()
    and tm.active
    and tm.player_id is not null
  limit 1;

  if v_player is null then
    raise exception 'No player profile is linked to this account for this team';
  end if;

  insert into public.fixture_availability_responses(
    fixture_id,team_id,season_id,player_id,available,responded_at,updated_at
  )
  values(p_fixture_id,v_team,v_season,v_player,p_available,now(),now())
  on conflict(fixture_id,player_id) do update set
    available=excluded.available,
    responded_at=now(),
    updated_at=now();
end;
$function$
;

-- public.set_player_fixture_availability(p_fixture_id uuid, p_player_id uuid, p_available boolean)
CREATE OR REPLACE FUNCTION public.set_player_fixture_availability(p_fixture_id uuid, p_player_id uuid, p_available boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_team uuid;
  v_season uuid;
  v_kick_off timestamptz;
  v_status text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select f.team_id,f.season_id,f.kick_off,f.status
    into v_team,v_season,v_kick_off,v_status
  from public.fixtures f
  join public.fixture_availability_polls ap on ap.fixture_id=f.id
  where f.id=p_fixture_id;

  if v_team is null then raise exception 'Availability poll not found'; end if;

  if not public.team_has_capability(v_team,'match') then
    raise exception 'You do not have permission to manage availability for this team';
  end if;

  if v_kick_off is not null and v_kick_off<=now() then
    raise exception 'Availability has closed for this match';
  end if;

  if lower(coalesce(v_status,'')) in ('cancelled','postponed') then
    raise exception 'Availability is closed for this match';
  end if;

  if not exists (
    select 1
    from public.team_players tp
    where tp.team_id=v_team
      and tp.player_id=p_player_id
      and tp.active
      and (v_season is null or tp.season_id=v_season or tp.season_id is null)
  ) then
    raise exception 'Player is not active for this team/season';
  end if;

  insert into public.fixture_availability_responses(
    fixture_id,team_id,season_id,player_id,available,responded_at,updated_at
  )
  values(p_fixture_id,v_team,v_season,p_player_id,p_available,now(),now())
  on conflict(fixture_id,player_id) do update set
    available=excluded.available,
    responded_at=now(),
    updated_at=now();
end;
$function$
;

-- public.set_player_guest(p_team_id uuid, p_player_id uuid, p_guest boolean)
CREATE OR REPLACE FUNCTION public.set_player_guest(p_team_id uuid, p_player_id uuid, p_guest boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if coalesce(p_guest, false) then
    insert into public.team_guest_players(team_id, player_id) values (p_team_id, p_player_id) on conflict do nothing;
    insert into public.portal_player_limits(team_id, player_id, limited, updated_at) values (p_team_id, p_player_id, true, now())
    on conflict (team_id, player_id) do update set limited = true, updated_at = now();
  else
    delete from public.team_guest_players where team_id = p_team_id and player_id = p_player_id;
    insert into public.portal_player_limits(team_id, player_id, limited, updated_at) values (p_team_id, p_player_id, false, now())
    on conflict (team_id, player_id) do update set limited = false, updated_at = now();
  end if;
  return jsonb_build_object('ok', true, 'guest', coalesce(p_guest, false));
end;
$function$
;

-- public.set_player_portal_access(p_team_id uuid, p_player_id uuid, p_active boolean)
CREATE OR REPLACE FUNCTION public.set_player_portal_access(p_team_id uuid, p_player_id uuid, p_active boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_has_credential boolean;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  if not exists(
    select 1 from public.team_players where team_id=p_team_id and player_id=p_player_id
  ) then raise exception 'Player is not linked to this team'; end if;

  select exists(
    select 1 from public.player_portal_credentials
    where team_id=p_team_id and player_id=p_player_id
  ) into v_has_credential;

  if p_active then
    update public.player_portal_credentials
    set active=true,failed_attempts=0,locked_until=null,updated_at=now()
    where team_id=p_team_id and player_id=p_player_id;

    update public.team_memberships
    set active=true,updated_at=now()
    where team_id=p_team_id and player_id=p_player_id and role in ('player','member');
  else
    update public.player_portal_credentials
    set active=false,updated_at=now()
    where team_id=p_team_id and player_id=p_player_id;

    delete from public.player_portal_sessions
    where team_id=p_team_id and player_id=p_player_id;

    update public.team_memberships
    set active=false,updated_at=now()
    where team_id=p_team_id and player_id=p_player_id and role in ('player','member');
  end if;

  return jsonb_build_object(
    'player_id',p_player_id,
    'active',p_active and v_has_credential,
    'has_credential',v_has_credential
  );
end;
$function$
;

-- public.set_player_portal_limited(p_team_id uuid, p_player_id uuid, p_limited boolean)
CREATE OR REPLACE FUNCTION public.set_player_portal_limited(p_team_id uuid, p_player_id uuid, p_limited boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  insert into public.portal_player_limits(team_id, player_id, limited, updated_at)
  values (p_team_id, p_player_id, coalesce(p_limited, false), now())
  on conflict (team_id, player_id) do update set limited = excluded.limited, updated_at = now();
  return jsonb_build_object('ok', true, 'limited', coalesce(p_limited, false));
end;
$function$
;

-- public.set_portal_fixture_invite(p_team_id uuid, p_fixture_id uuid, p_player_id uuid, p_invited boolean)
CREATE OR REPLACE FUNCTION public.set_portal_fixture_invite(p_team_id uuid, p_fixture_id uuid, p_player_id uuid, p_invited boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_players(p_team_id) then raise exception 'You do not have permission to manage players'; end if;
  if not exists (select 1 from public.fixtures f where f.id = p_fixture_id and f.team_id = p_team_id) then
    raise exception 'Fixture not found for this team';
  end if;
  if coalesce(p_invited, false) then
    insert into public.portal_fixture_invites(team_id, fixture_id, player_id) values (p_team_id, p_fixture_id, p_player_id)
    on conflict (fixture_id, player_id) do nothing;
  else
    delete from public.portal_fixture_invites where fixture_id = p_fixture_id and player_id = p_player_id;
  end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- public.set_subs_match_status(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text)
CREATE OR REPLACE FUNCTION public.set_subs_match_status(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid;
  v_amount integer;
  v_opponent text;
  v_payment uuid;
  v_status text:=lower(trim(coalesce(p_status,'')));
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_subs(p_team_id) then raise exception 'You do not have Subs Admin permission'; end if;

  select t.club_id into v_club from public.teams t where t.id=p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;

  select f.opponent into v_opponent
  from public.fixtures f
  where f.id=p_fixture_id and f.team_id=p_team_id and f.season_id=p_season_id;
  if v_opponent is null then raise exception 'Fixture not found for this team/season'; end if;

  if not exists (
    select 1 from public.team_players tp
    where tp.team_id=p_team_id and tp.season_id=p_season_id
      and tp.player_id=p_player_id
  ) then raise exception 'Player is not in this team/season'; end if;

  if v_status not in ('confirmed_paid','not_paid','na','claimed_paid','reset') then
    raise exception 'Invalid subs status';
  end if;

  if v_status='confirmed_paid' then
    delete from public.subs_fixture_statuses
    where fixture_id=p_fixture_id and player_id=p_player_id;

    select ss.amount_pence into v_amount
    from public.subs_settings ss
    where ss.team_id=p_team_id and ss.season_id=p_season_id and ss.active
    order by ss.updated_at desc limit 1;
    if coalesce(v_amount,0)<=0 then raise exception 'No active subs charge is configured'; end if;

    select sp.id into v_payment
    from public.subs_payments sp
    where sp.fixture_id=p_fixture_id and sp.player_id=p_player_id
    limit 1;

    if v_payment is null then
      insert into public.subs_payments(
        club_id,team_id,season_id,fixture_id,player_id,amount_pence,
        method,note,created_by
      )
      values(
        v_club,p_team_id,p_season_id,p_fixture_id,p_player_id,v_amount,
        'Match subs','Paid for '||v_opponent,auth.uid()
      )
      returning id into v_payment;
    end if;
  elsif v_status='reset' then
    delete from public.subs_payments
    where fixture_id=p_fixture_id and player_id=p_player_id;
    delete from public.subs_fixture_statuses
    where fixture_id=p_fixture_id and player_id=p_player_id;
  else
    delete from public.subs_payments
    where fixture_id=p_fixture_id and player_id=p_player_id;

    insert into public.subs_fixture_statuses(
      club_id,team_id,season_id,fixture_id,player_id,status,updated_by
    )
    values(v_club,p_team_id,p_season_id,p_fixture_id,p_player_id,v_status,auth.uid())
    on conflict(fixture_id,player_id) do update
      set status=excluded.status,updated_by=excluded.updated_by,updated_at=now();
  end if;

  return jsonb_build_object('ok',true,'status',v_status,'payment_id',v_payment);
end;
$function$
;

-- public.set_subs_match_status_with_credit(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text)
CREATE OR REPLACE FUNCTION public.set_subs_match_status_with_credit(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 v_payment public.subs_payments%rowtype;
 v_result jsonb;
begin
 if auth.uid() is null or not public.can_manage_subs(p_team_id) then
   raise exception 'Subs permission required';
 end if;
 if lower(trim(coalesce(p_status,'')))='na' then
   select * into v_payment from public.subs_payments
   where fixture_id=p_fixture_id and player_id=p_player_id for update;
 end if;
 v_result:=public.set_subs_match_status(p_team_id,p_season_id,p_fixture_id,p_player_id,p_status);
 if lower(trim(coalesce(p_status,'')))='na' and v_payment.id is not null then
   if v_payment.method is distinct from 'Credit' then
     insert into public.subs_credit_ledger
       (club_id,team_id,season_id,player_id,fixture_id,origin_payment_id,amount_pence,note)
     values(v_payment.club_id,v_payment.team_id,v_payment.season_id,v_payment.player_id,
       v_payment.fixture_id,v_payment.id,v_payment.amount_pence,
       'Credit: manager marked fixture N/A')
     on conflict(origin_payment_id) do nothing;
   end if;
   perform public.apply_subs_credit(p_team_id,p_player_id);
 end if;
 return v_result;
end;
$function$
;

-- public.set_team_staff_access(p_team_id uuid, p_user_id uuid, p_role text, p_access_level_id uuid)
CREATE OR REPLACE FUNCTION public.set_team_staff_access(p_team_id uuid, p_user_id uuid, p_role text, p_access_level_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_role text:=lower(trim(coalesce(p_role,'')));
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.can_manage_access(p_team_id) then raise exception 'You do not have permission to manage access'; end if;
  if v_role not in ('team_admin','manager','coach','treasurer') then raise exception 'Unsupported staff role'; end if;
  if p_access_level_id is not null and not exists(
    select 1 from public.team_access_levels
    where id=p_access_level_id and team_id=p_team_id and active
  ) then raise exception 'Access level not found'; end if;

  update public.team_memberships
  set role=v_role,
      access_level_id=p_access_level_id,
      permissions='{}'::text[],
      active=true,
      updated_at=now()
  where team_id=p_team_id and user_id=p_user_id;

  if not found then raise exception 'Team membership not found'; end if;
  return true;
end;
$function$
;

-- public.set_updated_at()
CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$
;

-- public.set_voting_open_event(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_open boolean)
CREATE OR REPLACE FUNCTION public.set_voting_open_event(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_open boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club uuid;
  v_template uuid;
  v_event uuid;
  v_title text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select t.club_id into v_club from public.teams t where t.id=p_team_id;
  if v_club is null then raise exception 'Team not found'; end if;

  if not public.can_manage_voting(p_team_id) then
    raise exception 'You do not have Voting Centre permission';
  end if;

  if not exists(
    select 1 from public.fixtures f
    where f.id=p_fixture_id and f.team_id=p_team_id and f.season_id=p_season_id
  ) then
    raise exception 'Fixture not found for this team/season';
  end if;

  if coalesce(p_open,false) then
    update public.voting_events
    set status='closed',closes_at=coalesce(closes_at,now()),updated_at=now()
    where team_id=p_team_id and status='open' and fixture_id<>p_fixture_id;

    select ve.id into v_event
    from public.voting_events ve
    where ve.team_id=p_team_id and ve.fixture_id=p_fixture_id
    order by ve.created_at desc
    limit 1;

    if v_event is null then
      select vt.id into v_template
      from public.voting_templates vt
      where vt.active
        and (vt.team_id=p_team_id or (vt.team_id is null and vt.club_id=v_club))
      order by case when vt.team_id=p_team_id then 0 else 1 end,vt.updated_at desc
      limit 1;

      if v_template is null then raise exception 'No active voting template is configured'; end if;

      select f.opponent||
        case lower(coalesce(f.venue,'')) when 'home' then ' (H)' when 'away' then ' (A)' when 'neutral' then ' (N)' else '' end
      into v_title
      from public.fixtures f where f.id=p_fixture_id;

      insert into public.voting_events(
        club_id,team_id,fixture_id,template_id,title,status,opens_at,created_by
      )
      values(v_club,p_team_id,p_fixture_id,v_template,v_title,'open',now(),auth.uid())
      returning id into v_event;
    else
      update public.voting_events
      set status='open',opens_at=coalesce(opens_at,now()),closes_at=null,updated_at=now()
      where id=v_event;
    end if;
  else
    update public.voting_events
    set status='closed',closes_at=coalesce(closes_at,now()),updated_at=now()
    where team_id=p_team_id and status='open';

    select ve.id into v_event
    from public.voting_events ve
    where ve.team_id=p_team_id and ve.fixture_id=p_fixture_id
    order by ve.created_at desc
    limit 1;
  end if;

  return jsonb_build_object('ok',true,'event_id',v_event,'open',coalesce(p_open,false));
end;
$function$
;

-- public.submit_voting_ballot(p_event_id uuid, p_answers jsonb)
CREATE OR REPLACE FUNCTION public.submit_voting_ballot(p_event_id uuid, p_answers jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user uuid := auth.uid();
  v_event public.voting_events%rowtype;
  v_template public.voting_templates%rowtype;
  v_ballot_id uuid;
  v_answer jsonb;
  v_sel jsonb;
  v_question public.voting_questions%rowtype;
  v_count int;
  v_rank int;
  v_points numeric;
  v_player uuid;
begin
  if v_user is null then raise exception 'Not signed in'; end if;
  select * into v_event from public.voting_events where id=p_event_id;
  if not found then raise exception 'Voting event not found'; end if;
  if v_event.status <> 'open' then raise exception 'Voting is not open'; end if;
  if v_event.opens_at is not null and now() < v_event.opens_at then raise exception 'Voting has not opened yet'; end if;
  if v_event.closes_at is not null and now() > v_event.closes_at then raise exception 'Voting has closed'; end if;

  if not public.can_access_team(v_event.team_id) then
    raise exception 'You do not have access to this vote';
  end if;

  if v_event.template_id is null then raise exception 'Voting event has no template'; end if;
  select * into v_template from public.voting_templates where id=v_event.template_id;
  if not found then raise exception 'Voting template not found'; end if;

  if v_template.one_ballot_per_voter and exists(select 1 from public.voting_ballots b where b.event_id=p_event_id and b.voter_user_id=v_user) then
    raise exception 'You have already submitted this vote';
  end if;

  insert into public.voting_ballots(event_id,voter_user_id,metadata)
  values(p_event_id,case when v_template.anonymous then null else v_user end,'{}'::jsonb)
  returning id into v_ballot_id;

  for v_answer in select value from jsonb_array_elements(coalesce(p_answers,'[]'::jsonb)) loop
    select * into v_question from public.voting_questions
      where id=(v_answer->>'question_id')::uuid and template_id=v_event.template_id;
    if not found then raise exception 'Invalid voting question'; end if;

    select count(*) into v_count from jsonb_array_elements(coalesce(v_answer->'selections','[]'::jsonb));
    if v_question.required and v_count < v_question.min_selections then raise exception 'Not enough selections for %',v_question.title; end if;
    if v_count > v_question.max_selections then raise exception 'Too many selections for %',v_question.title; end if;

    for v_sel in select value from jsonb_array_elements(coalesce(v_answer->'selections','[]'::jsonb)) loop
      v_player := nullif(v_sel->>'player_id','')::uuid;
      v_rank := nullif(v_sel->>'rank','')::int;
      if v_player is not null and not exists(select 1 from public.team_players tp where tp.team_id=v_event.team_id and tp.player_id=v_player and tp.active) then
        raise exception 'Invalid player selection';
      end if;
      if v_question.reason_mode='required' and coalesce(trim(v_sel->>'reason'),'')='' then raise exception 'A reason is required for %',v_question.title; end if;
      v_points := coalesce((v_question.point_scheme->>coalesce(v_rank,1)::text)::numeric,1);
      insert into public.voting_selections(ballot_id,question_id,player_id,custom_value,rank,points,reason)
      values(v_ballot_id,v_question.id,v_player,nullif(v_sel->>'custom_value',''),v_rank,v_points,nullif(trim(v_sel->>'reason'),''));
    end loop;
  end loop;
  return v_ballot_id;
exception when others then
  if v_ballot_id is not null then delete from public.voting_ballots where id=v_ballot_id; end if;
  raise;
end;
$function$
;

-- public.subs_credit_payment_undo_trg()
CREATE OR REPLACE FUNCTION public.subs_credit_payment_undo_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if old.method='Credit' and old.fixture_id is not null then
   delete from public.subs_credit_ledger
   where team_id=old.team_id and player_id=old.player_id
     and usage_fixture_id=old.fixture_id;
 end if;
 return old;
end;
$function$
;

-- public.subs_credit_squad_trg()
CREATE OR REPLACE FUNCTION public.subs_credit_squad_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid;
begin
 if new.selected then
   select team_id into v_team from public.fixtures where id=new.fixture_id;
   if v_team is not null then perform public.apply_subs_credit(v_team,new.player_id); end if;
 end if;
 return new;
end;
$function$
;

-- public.subs_min_minutes_trg()
CREATE OR REPLACE FUNCTION public.subs_min_minutes_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_fixture uuid;
begin
  begin
    if tg_table_name = 'fixtures' then
      v_fixture := new.id;
    elsif tg_op = 'DELETE' then
      v_fixture := old.fixture_id;
    else
      v_fixture := new.fixture_id;
    end if;
    perform public.apply_subs_min_minutes(v_fixture);
  exception when others then
    -- Never block saving a match because of subs.
    raise warning 'apply_subs_min_minutes failed for %: %', v_fixture, sqlerrm;
  end;
  return null;
end;
$function$
;

-- public.subs_minutes_played(p_fixture_id uuid, p_player_id uuid)
CREATE OR REPLACE FUNCTION public.subs_minutes_played(p_fixture_id uuid, p_player_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total integer;
  v_active boolean;
  v_on integer;
  v_mins integer := 0;
  v_appeared boolean;
  e record;
begin
  select greatest(1, coalesce(ts.period_count, 2) * coalesce(ts.period_minutes, 45)) into v_total
    from public.fixtures f left join public.team_settings ts on ts.team_id = f.team_id
   where f.id = p_fixture_id;
  if v_total is null then return null; end if;

  v_active := exists (select 1 from public.match_lineups ml
                       where ml.fixture_id = p_fixture_id and ml.player_id = p_player_id and ml.starter);
  v_appeared := v_active or exists (select 1 from public.substitutions s
                                     where s.fixture_id = p_fixture_id and s.player_on_id = p_player_id);
  if not v_appeared then return null; end if;
  v_on := case when v_active then 0 end;

  for e in
    select kind, least(v_total, greatest(0, minute)) as minute from (
      select case when s.player_off_id = p_player_id then 'off' else 'on' end as kind,
             coalesce(s.minute, 0) as minute, coalesce(s.stoppage_minute, 0) as stoppage, s.created_at
        from public.substitutions s
       where s.fixture_id = p_fixture_id and (s.player_on_id = p_player_id or s.player_off_id = p_player_id)
      union all
      select 'off', coalesce(me.minute, 0), coalesce(me.stoppage_minute, 0), me.created_at
        from public.match_events me
       where me.fixture_id = p_fixture_id and me.player_id = p_player_id
         and lower(coalesce(me.event_type, '')) in ('red', 'red_card')
    ) x
    order by x.minute, x.stoppage, x.created_at
  loop
    if e.kind = 'off' and v_active then
      v_mins := v_mins + greatest(0, e.minute - v_on); v_active := false; v_on := null;
    elsif e.kind = 'on' and not v_active then
      v_active := true; v_on := e.minute;
    end if;
  end loop;
  if v_active then v_mins := v_mins + greatest(0, v_total - v_on); end if;
  return v_mins;
end;
$function$
;

-- public.subs_player_credit_snapshot(p_team uuid, p_player uuid)
CREATE OR REPLACE FUNCTION public.subs_player_credit_snapshot(p_team uuid, p_player uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_cfg public.subs_settings%rowtype; v_balance integer; v_due integer;
 v_paid integer; v_events jsonb; v_link text;
begin
 select * into v_cfg from public.subs_settings
 where team_id=p_team and active order by updated_at desc limit 1;
 if v_cfg.id is null then return jsonb_build_object('credit_pence',0,'outstanding_pence',0,'events','[]'::jsonb); end if;
 select coalesce(sum(amount_pence),0)::int into v_balance
 from public.subs_credit_ledger where team_id=p_team and player_id=p_player;
 select coalesce(sum(amount_pence),0)::int into v_paid
 from public.subs_payments where team_id=p_team and season_id=v_cfg.season_id and player_id=p_player;
 select count(*)::int * v_cfg.amount_pence into v_due
 from public.fixtures f
 where f.team_id=p_team and f.season_id=v_cfg.season_id
   and lower(coalesce(f.status,''))<>'cancelled'
   and not exists(select 1 from public.subs_payments sp where sp.fixture_id=f.id and sp.player_id=p_player)
   and not exists(select 1 from public.subs_fixture_statuses st where st.fixture_id=f.id
     and st.player_id=p_player and st.status in ('na','claimed_paid'))
   and (
     (lower(coalesce(f.status,'')) in ('ft','full_time','completed','complete','finished') and
       (exists(select 1 from public.match_lineups ml where ml.fixture_id=f.id and ml.player_id=p_player and ml.starter)
        or exists(select 1 from public.substitutions su where su.fixture_id=f.id and su.player_on_id=p_player)))
     or (lower(coalesce(f.status,'')) not in ('ft','full_time','completed','complete','finished') and
        exists(select 1 from public.match_squads ms where ms.fixture_id=f.id and ms.player_id=p_player and ms.selected))
     or exists(select 1 from public.subs_fixture_statuses st where st.fixture_id=f.id and st.player_id=p_player and st.status='not_paid')
   );
 select coalesce(jsonb_agg(jsonb_build_object('amount_pence',l.amount_pence,'note',l.note,
 'created_at',l.created_at,'opponent',f.opponent) order by l.created_at desc),'[]'::jsonb)
 into v_events from (select * from public.subs_credit_ledger
 where team_id=p_team and player_id=p_player order by created_at desc limit 30) l
 left join public.fixtures f on f.id=l.fixture_id;
 if greatest(0,v_due-v_balance)>0 and coalesce(v_cfg.payment_url_template,'')<>'' then
   v_link:=replace(v_cfg.payment_url_template,'{amount}',
        to_char(greatest(0,v_due-v_balance)/100.0,'FM999999990.00'));
   v_link:=replace(v_link,'{reference}',
        coalesce((select regexp_replace(display_name,'[^A-Za-z0-9]','','g') from public.players where id=p_player),'Player')||'Subs');
 end if;
 return jsonb_build_object('credit_pence',greatest(0,v_balance),'outstanding_pence',greatest(0,v_due-v_balance),
  'amount_due_pence',v_due,'amount_paid_pence',v_paid,'payment_link',v_link,'events',v_events);
end;
$function$
;

-- public.sync_match_event_score(p_fixture_id uuid)
CREATE OR REPLACE FUNCTION public.sync_match_event_score(p_fixture_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_venue text;
  v_us integer := 0;
  v_opp integer := 0;
  v_home integer := 0;
  v_away integer := 0;
  v_now timestamptz := clock_timestamp();
begin
  select lower(coalesce(f.venue,'away'))
    into v_venue
  from public.fixtures f
  where f.id = p_fixture_id;

  if v_venue is null then
    raise exception 'Fixture not found';
  end if;

  select
    count(*) filter (where me.event_type='goal' and coalesce(me.team_side,'us') <> 'opponent'),
    count(*) filter (where me.event_type='goal' and coalesce(me.team_side,'us') = 'opponent')
  into v_us, v_opp
  from public.match_events me
  where me.fixture_id = p_fixture_id;

  if v_venue in ('home','h') then
    v_home := v_us;
    v_away := v_opp;
  else
    v_home := v_opp;
    v_away := v_us;
  end if;

  update public.match_states
     set home_score = v_home,
         away_score = v_away,
         updated_at = v_now
   where fixture_id = p_fixture_id;

  update public.fixtures
     set home_score = v_home,
         away_score = v_away,
         updated_at = v_now
   where id = p_fixture_id;

  return jsonb_build_object(
    'home_score', v_home,
    'away_score', v_away,
    'updated_at', v_now
  );
end;
$function$
;

-- public.sync_team_domain_snapshot()
CREATE OR REPLACE FUNCTION public.sync_team_domain_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name='teams' then
    update public.team_domains d
    set team_name=new.name,
        badge_url=coalesce(new.badge_url,c.badge_url),
        club_name=c.name,
        primary_colour=c.primary_colour,
        secondary_colour=c.secondary_colour,
        updated_at=now()
    from public.clubs c
    where d.team_id=new.id and c.id=new.club_id;
    return new;
  end if;

  if tg_table_name='clubs' then
    update public.team_domains d
    set club_name=new.name,
        badge_url=coalesce(t.badge_url,new.badge_url),
        primary_colour=new.primary_colour,
        secondary_colour=new.secondary_colour,
        updated_at=now()
    from public.teams t
    where t.id=d.team_id and t.club_id=new.id;
    return new;
  end if;

  return new;
end;
$function$
;

-- public.team_has_capability(p_team_id uuid, p_capability text)
CREATE OR REPLACE FUNCTION public.team_has_capability(p_team_id uuid, p_capability text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_cap text := lower(trim(coalesce(p_capability,'')));
  v_level_id uuid;
begin
  if v_uid is null or v_cap = '' then return false; end if;
  if public.is_platform_admin() then return true; end if;

  if exists (
    select 1
    from public.teams t
    join public.club_memberships cm on cm.club_id=t.club_id
    where t.id=p_team_id
      and cm.user_id=v_uid
      and cm.active
      and cm.role in ('owner','club_admin')
  ) then return true; end if;

  select tm.access_level_id
    into v_level_id
  from public.team_memberships tm
  where tm.team_id=p_team_id
    and tm.user_id=v_uid
    and tm.active
  limit 1;

  if v_level_id is not null then
    return exists (
      select 1
      from public.team_access_levels l
      where l.id=v_level_id
        and l.team_id=p_team_id
        and l.active
        and (
          'admin'=any(coalesce(l.permissions,'{}'::text[]))
          or v_cap=any(coalesce(l.permissions,'{}'::text[]))
          or (v_cap='subs' and 'subs_admin'=any(coalesce(l.permissions,'{}'::text[])))
        )
    );
  end if;

  if exists (
    select 1
    from public.team_memberships tm
    where tm.team_id=p_team_id
      and tm.user_id=v_uid
      and tm.active
      and (
        (tm.role in ('team_admin','manager') and v_cap in ('match','players','fixtures','settings','voting','subs','access'))
        or (tm.role='coach' and v_cap in ('match','players','fixtures','settings','voting'))
        or (tm.role='treasurer' and v_cap='subs')
      )
  ) then return true; end if;

  if exists (
    select 1
    from public.team_memberships tm
    where tm.team_id=p_team_id
      and tm.user_id=v_uid
      and tm.active
      and (
        'admin'=any(coalesce(tm.permissions,'{}'::text[]))
        or v_cap=any(coalesce(tm.permissions,'{}'::text[]))
        or (v_cap='subs' and 'subs_admin'=any(coalesce(tm.permissions,'{}'::text[])))
      )
  ) then return true; end if;

  if exists (
    select 1
    from public.teams t
    join public.club_memberships cm on cm.club_id=t.club_id
    where t.id=p_team_id
      and cm.user_id=v_uid
      and cm.active
      and (
        'admin'=any(coalesce(cm.permissions,'{}'::text[]))
        or v_cap=any(coalesce(cm.permissions,'{}'::text[]))
        or (v_cap='subs' and 'subs_admin'=any(coalesce(cm.permissions,'{}'::text[])))
      )
  ) then return true; end if;

  return false;
end;
$function$
;

-- public.touch_match_activity()
CREATE OR REPLACE FUNCTION public.touch_match_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_fixture_id uuid := coalesce(new.fixture_id, old.fixture_id);
begin
  if tg_table_name = 'match_events' then
    perform public.sync_match_event_score(v_fixture_id);
  else
    update public.match_states
       set updated_at = clock_timestamp()
     where fixture_id = v_fixture_id;
  end if;
  return coalesce(new, old);
end;
$function$
;

-- public.update_club_branding(p_club_id uuid, p_primary_colour text, p_secondary_colour text)
CREATE OR REPLACE FUNCTION public.update_club_branding(p_club_id uuid, p_primary_colour text, p_secondary_colour text)
 RETURNS clubs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_allowed boolean := false;
  v_club public.clubs;
begin
  if v_uid is null then
    raise exception 'Not signed in';
  end if;

  if p_primary_colour !~ '^#[0-9A-Fa-f]{6}$' or p_secondary_colour !~ '^#[0-9A-Fa-f]{6}$' then
    raise exception 'Colours must be valid 6-digit hex values';
  end if;

  v_allowed := public.can_manage_club_branding(p_club_id);

  if not v_allowed then
    raise exception 'You do not have permission to update club branding';
  end if;

  update public.clubs
  set primary_colour=upper(p_primary_colour),
      secondary_colour=upper(p_secondary_colour),
      updated_at=now()
  where id=p_club_id
  returning * into v_club;

  if v_club.id is null then
    raise exception 'Club not found';
  end if;

  return v_club;
end;
$function$
;

-- public.upsert_match_event(p_fixture_id uuid, p_event_id uuid, p_type text, p_player_id uuid, p_related_player_id uuid, p_minute integer, p_stoppage_minute integer, p_team_side text, p_zone text, p_details jsonb)
CREATE OR REPLACE FUNCTION public.upsert_match_event(p_fixture_id uuid, p_event_id uuid, p_type text, p_player_id uuid, p_related_player_id uuid, p_minute integer, p_stoppage_minute integer, p_team_side text, p_zone text, p_details jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_id uuid := coalesce(p_event_id,gen_random_uuid());
  v_existing_fixture uuid;
  v_zone integer;
  v_score jsonb;
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  select me.fixture_id into v_existing_fixture
  from public.match_events me
  where me.id=v_id;

  if v_existing_fixture is not null and v_existing_fixture <> p_fixture_id then
    raise exception 'Event belongs to another fixture';
  end if;

  v_zone := case
    when nullif(regexp_replace(coalesce(p_zone,''),'[^0-9]','','g'),'') is null then null
    else regexp_replace(p_zone,'[^0-9]','','g')::integer
  end;

  insert into public.match_events(
    id,fixture_id,event_type,player_id,related_player_id,minute,stoppage_minute,
    zone,team_side,details,created_by,updated_at
  )
  values(
    v_id,p_fixture_id,coalesce(nullif(p_type,''),'note'),p_player_id,p_related_player_id,
    greatest(coalesce(p_minute,0),0),greatest(coalesce(p_stoppage_minute,0),0),
    v_zone,case when p_team_side='opponent' then 'opponent' else 'us' end,
    coalesce(p_details,'{}'::jsonb),auth.uid(),clock_timestamp()
  )
  on conflict(id) do update set
    event_type=excluded.event_type,
    player_id=excluded.player_id,
    related_player_id=excluded.related_player_id,
    minute=excluded.minute,
    stoppage_minute=excluded.stoppage_minute,
    zone=excluded.zone,
    team_side=excluded.team_side,
    details=excluded.details,
    updated_at=clock_timestamp();

  select jsonb_build_object(
    'home_score',ms.home_score,
    'away_score',ms.away_score,
    'updated_at',ms.updated_at
  ) into v_score
  from public.match_states ms
  where ms.fixture_id=p_fixture_id;

  return jsonb_build_object('id',v_id) || coalesce(v_score,'{}'::jsonb);
end;
$function$
;

-- public.upsert_match_substitutions(p_fixture_id uuid, p_substitutions jsonb)
CREATE OR REPLACE FUNCTION public.upsert_match_substitutions(p_fixture_id uuid, p_substitutions jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s jsonb;
  v_id uuid;
  v_existing_fixture uuid;
  v_now timestamptz := clock_timestamp();
begin
  if not public.can_manage_match(p_fixture_id) then
    raise exception 'Not authorised to manage this match';
  end if;

  if p_substitutions is null or jsonb_typeof(p_substitutions) <> 'array' then
    raise exception 'Substitutions must be a JSON array';
  end if;

  for s in select * from jsonb_array_elements(p_substitutions)
  loop
    v_id := coalesce(nullif(s->>'id','')::uuid,gen_random_uuid());

    select sub.fixture_id into v_existing_fixture
    from public.substitutions sub
    where sub.id=v_id;

    if v_existing_fixture is not null and v_existing_fixture <> p_fixture_id then
      raise exception 'Substitution belongs to another fixture';
    end if;

    if nullif(s->>'player_off_id','') is null
       or nullif(s->>'player_on_id','') is null
       or s->>'player_off_id'=s->>'player_on_id' then
      raise exception 'Choose different players off and on';
    end if;

    insert into public.substitutions(
      id,fixture_id,player_off_id,player_on_id,minute,stoppage_minute,created_by
    )
    values(
      v_id,
      p_fixture_id,
      (s->>'player_off_id')::uuid,
      (s->>'player_on_id')::uuid,
      greatest(coalesce(nullif(s->>'minute','')::integer,0),0),
      greatest(coalesce(nullif(s->>'stoppage_minute','')::integer,0),0),
      auth.uid()
    )
    on conflict(id) do update set
      player_off_id=excluded.player_off_id,
      player_on_id=excluded.player_on_id,
      minute=excluded.minute,
      stoppage_minute=excluded.stoppage_minute;
  end loop;

  update public.match_states
     set updated_at=v_now
   where fixture_id=p_fixture_id;

  return jsonb_build_object('updated_at',v_now);
end;
$function$
;

-- public.voting_guest_link(p_event_id uuid, p_regenerate boolean)
CREATE OR REPLACE FUNCTION public.voting_guest_link(p_event_id uuid, p_regenerate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid; v_token uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select ve.team_id, ve.public_token into v_team, v_token from public.voting_events ve where ve.id = p_event_id;
  if v_team is null then raise exception 'Voting event not found'; end if;
  if not public.can_manage_voting(v_team) then raise exception 'You do not have Voting Centre permission'; end if;
  if v_token is null or coalesce(p_regenerate, false) then
    v_token := gen_random_uuid();
    update public.voting_events set public_token = v_token, updated_at = now() where id = p_event_id;
  end if;
  return jsonb_build_object('token', v_token);
end;
$function$
;

-- public.voting_guest_voters(p_event_id uuid)
CREATE OR REPLACE FUNCTION public.voting_guest_voters(p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_team uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select ve.team_id into v_team from public.voting_events ve where ve.id = p_event_id;
  if v_team is null then raise exception 'Voting event not found'; end if;
  if not public.can_manage_voting(v_team) then raise exception 'You do not have Voting Centre permission'; end if;
  return coalesce((select jsonb_agg(b.metadata->>'guest_name' order by b.submitted_at)
    from public.voting_ballots b where b.event_id = p_event_id and b.voter_key like 'guest:%'), '[]'::jsonb);
end;
$function$
;


-- 3. Row-level security switched on ----------------------------------------------------------------------

alter table public.club_memberships enable row level security;
alter table public.clubs enable row level security;
alter table public.competitions enable row level security;
alter table public.fixture_availability_polls enable row level security;
alter table public.fixture_availability_responses enable row level security;
alter table public.fixtures enable row level security;
alter table public.match_events enable row level security;
alter table public.match_lineups enable row level security;
alter table public.match_squads enable row level security;
alter table public.match_states enable row level security;
alter table public.monzo_connections enable row level security;
alter table public.monzo_oauth_tokens enable row level security;
alter table public.monzo_payer_aliases enable row level security;
alter table public.monzo_payments enable row level security;
alter table public.monzo_pot_transfers enable row level security;
alter table public.pending_team_access enable row level security;
alter table public.platform_admins enable row level security;
alter table public.player_portal_credentials enable row level security;
alter table public.player_portal_sessions enable row level security;
alter table public.player_season_snapshots enable row level security;
alter table public.players enable row level security;
alter table public.portal_fixture_invites enable row level security;
alter table public.portal_player_limits enable row level security;
alter table public.profiles enable row level security;
alter table public.seasons enable row level security;
alter table public.subs_credit_ledger enable row level security;
alter table public.subs_fixture_statuses enable row level security;
alter table public.subs_payments enable row level security;
alter table public.subs_settings enable row level security;
alter table public.substitutions enable row level security;
alter table public.team_access_levels enable row level security;
alter table public.team_domains enable row level security;
alter table public.team_features enable row level security;
alter table public.team_guest_players enable row level security;
alter table public.team_invite_links enable row level security;
alter table public.team_memberships enable row level security;
alter table public.team_players enable row level security;
alter table public.team_settings enable row level security;
alter table public.teams enable row level security;
alter table public.training_attendance enable row level security;
alter table public.training_sessions enable row level security;
alter table public.voting_ballots enable row level security;
alter table public.voting_events enable row level security;
alter table public.voting_questions enable row level security;
alter table public.voting_selections enable row level security;
alter table public.voting_templates enable row level security;


-- 4. Security policies ---------------------------------------------------------------------------------

drop policy if exists users_can_read_own_club_memberships on public.club_memberships;
create policy users_can_read_own_club_memberships on public.club_memberships as PERMISSIVE for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists clubs_read_access on public.clubs;
create policy clubs_read_access on public.clubs as PERMISSIVE for SELECT to authenticated using (can_access_club(id));

drop policy if exists members_can_read_competitions on public.competitions;
create policy members_can_read_competitions on public.competitions as PERMISSIVE for SELECT to authenticated using ((EXISTS ( SELECT 1
   FROM club_memberships cm
  WHERE ((cm.club_id = competitions.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active))));

drop policy if exists availability_polls_read_team on public.fixture_availability_polls;
create policy availability_polls_read_team on public.fixture_availability_polls as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists availability_responses_read_team on public.fixture_availability_responses;
create policy availability_responses_read_team on public.fixture_availability_responses as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists fixtures_insert_manage on public.fixtures;
create policy fixtures_insert_manage on public.fixtures as PERMISSIVE for INSERT to authenticated with check (can_manage_fixtures(team_id));

drop policy if exists fixtures_read_access on public.fixtures;
create policy fixtures_read_access on public.fixtures as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists fixtures_update_manage on public.fixtures;
create policy fixtures_update_manage on public.fixtures as PERMISSIVE for UPDATE to authenticated using (can_manage_fixtures(team_id)) with check (can_manage_fixtures(team_id));

drop policy if exists match_events_read_access on public.match_events;
create policy match_events_read_access on public.match_events as PERMISSIVE for SELECT to authenticated using (can_access_fixture(fixture_id));

drop policy if exists match_lineups_read_access on public.match_lineups;
create policy match_lineups_read_access on public.match_lineups as PERMISSIVE for SELECT to authenticated using (can_access_fixture(fixture_id));

drop policy if exists match_squads_read_access on public.match_squads;
create policy match_squads_read_access on public.match_squads as PERMISSIVE for SELECT to authenticated using (can_access_fixture(fixture_id));

drop policy if exists match_states_read_access on public.match_states;
create policy match_states_read_access on public.match_states as PERMISSIVE for SELECT to authenticated using (can_access_fixture(fixture_id));

drop policy if exists platform_admins_can_read_self on public.platform_admins;
create policy platform_admins_can_read_self on public.platform_admins as PERMISSIVE for SELECT to authenticated using (((( SELECT ( SELECT auth.uid() AS uid) AS uid) = user_id) AND (active = true)));

drop policy if exists players_insert_manage on public.players;
create policy players_insert_manage on public.players as PERMISSIVE for INSERT to authenticated with check (can_manage_players_in_club(club_id));

drop policy if exists players_read_access on public.players;
create policy players_read_access on public.players as PERMISSIVE for SELECT to authenticated using (can_access_player(id));

drop policy if exists players_update_manage on public.players;
create policy players_update_manage on public.players as PERMISSIVE for UPDATE to authenticated using (can_manage_players_in_club(club_id)) with check (can_manage_players_in_club(club_id));

drop policy if exists users_can_read_own_profile on public.profiles;
create policy users_can_read_own_profile on public.profiles as PERMISSIVE for SELECT to authenticated using ((id = ( SELECT auth.uid() AS uid)));

drop policy if exists users_can_update_own_profile on public.profiles;
create policy users_can_update_own_profile on public.profiles as PERMISSIVE for UPDATE to authenticated using ((id = ( SELECT auth.uid() AS uid))) with check ((id = ( SELECT auth.uid() AS uid)));

drop policy if exists seasons_read_access on public.seasons;
create policy seasons_read_access on public.seasons as PERMISSIVE for SELECT to authenticated using (can_access_club(club_id));

drop policy if exists subs_fixture_statuses_read_access on public.subs_fixture_statuses;
create policy subs_fixture_statuses_read_access on public.subs_fixture_statuses as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists subs_payments_read_access on public.subs_payments;
create policy subs_payments_read_access on public.subs_payments as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists subs_settings_read_access on public.subs_settings;
create policy subs_settings_read_access on public.subs_settings as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists substitutions_read_access on public.substitutions;
create policy substitutions_read_access on public.substitutions as PERMISSIVE for SELECT to authenticated using (can_access_fixture(fixture_id));

drop policy if exists platform_admins_can_delete_team_domains on public.team_domains;
create policy platform_admins_can_delete_team_domains on public.team_domains as PERMISSIVE for DELETE to authenticated using ((EXISTS ( SELECT 1
   FROM platform_admins pa
  WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active))));

drop policy if exists platform_admins_can_insert_team_domains on public.team_domains;
create policy platform_admins_can_insert_team_domains on public.team_domains as PERMISSIVE for INSERT to authenticated with check ((EXISTS ( SELECT 1
   FROM platform_admins pa
  WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active))));

drop policy if exists platform_admins_can_update_team_domains on public.team_domains;
create policy platform_admins_can_update_team_domains on public.team_domains as PERMISSIVE for UPDATE to authenticated using ((EXISTS ( SELECT 1
   FROM platform_admins pa
  WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active)))) with check ((EXISTS ( SELECT 1
   FROM platform_admins pa
  WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active))));

drop policy if exists public_can_read_active_team_domains on public.team_domains;
create policy public_can_read_active_team_domains on public.team_domains as PERMISSIVE for SELECT to anon, authenticated using (active);

drop policy if exists team_features_insert_manage on public.team_features;
create policy team_features_insert_manage on public.team_features as PERMISSIVE for INSERT to authenticated with check (can_manage_team(team_id));

drop policy if exists team_features_read_access on public.team_features;
create policy team_features_read_access on public.team_features as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists team_features_update_manage on public.team_features;
create policy team_features_update_manage on public.team_features as PERMISSIVE for UPDATE to authenticated using (can_manage_team(team_id)) with check (can_manage_team(team_id));

drop policy if exists users_can_read_own_team_memberships on public.team_memberships;
create policy users_can_read_own_team_memberships on public.team_memberships as PERMISSIVE for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists team_players_insert_manage on public.team_players;
create policy team_players_insert_manage on public.team_players as PERMISSIVE for INSERT to authenticated with check (can_manage_players(team_id));

drop policy if exists team_players_read_access on public.team_players;
create policy team_players_read_access on public.team_players as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists team_players_update_manage on public.team_players;
create policy team_players_update_manage on public.team_players as PERMISSIVE for UPDATE to authenticated using (can_manage_players(team_id)) with check (can_manage_players(team_id));

drop policy if exists team_settings_insert_manage on public.team_settings;
create policy team_settings_insert_manage on public.team_settings as PERMISSIVE for INSERT to authenticated with check (can_manage_team(team_id));

drop policy if exists team_settings_read_access on public.team_settings;
create policy team_settings_read_access on public.team_settings as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists team_settings_update_manage on public.team_settings;
create policy team_settings_update_manage on public.team_settings as PERMISSIVE for UPDATE to authenticated using (can_manage_team(team_id)) with check (can_manage_team(team_id));

drop policy if exists teams_read_access on public.teams;
create policy teams_read_access on public.teams as PERMISSIVE for SELECT to authenticated using (can_access_team(id));

drop policy if exists teams_update_manage on public.teams;
create policy teams_update_manage on public.teams as PERMISSIVE for UPDATE to authenticated using (can_manage_team(id)) with check (can_manage_team(id));

drop policy if exists training_attendance_delete_manage on public.training_attendance;
create policy training_attendance_delete_manage on public.training_attendance as PERMISSIVE for DELETE to authenticated using ((EXISTS ( SELECT 1
   FROM training_sessions s
  WHERE ((s.id = training_attendance.session_id) AND can_manage_players(s.team_id)))));

drop policy if exists training_attendance_insert_manage on public.training_attendance;
create policy training_attendance_insert_manage on public.training_attendance as PERMISSIVE for INSERT to authenticated with check ((EXISTS ( SELECT 1
   FROM training_sessions s
  WHERE ((s.id = training_attendance.session_id) AND can_manage_players(s.team_id)))));

drop policy if exists training_attendance_read_access on public.training_attendance;
create policy training_attendance_read_access on public.training_attendance as PERMISSIVE for SELECT to authenticated using ((EXISTS ( SELECT 1
   FROM training_sessions s
  WHERE ((s.id = training_attendance.session_id) AND can_access_team(s.team_id)))));

drop policy if exists training_attendance_update_manage on public.training_attendance;
create policy training_attendance_update_manage on public.training_attendance as PERMISSIVE for UPDATE to authenticated using ((EXISTS ( SELECT 1
   FROM training_sessions s
  WHERE ((s.id = training_attendance.session_id) AND can_manage_players(s.team_id))))) with check ((EXISTS ( SELECT 1
   FROM training_sessions s
  WHERE ((s.id = training_attendance.session_id) AND can_manage_players(s.team_id)))));

drop policy if exists training_sessions_delete_manage on public.training_sessions;
create policy training_sessions_delete_manage on public.training_sessions as PERMISSIVE for DELETE to authenticated using (can_manage_players(team_id));

drop policy if exists training_sessions_insert_manage on public.training_sessions;
create policy training_sessions_insert_manage on public.training_sessions as PERMISSIVE for INSERT to authenticated with check (can_manage_players(team_id));

drop policy if exists training_sessions_read_access on public.training_sessions;
create policy training_sessions_read_access on public.training_sessions as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists training_sessions_update_manage on public.training_sessions;
create policy training_sessions_update_manage on public.training_sessions as PERMISSIVE for UPDATE to authenticated using (can_manage_players(team_id)) with check (can_manage_players(team_id));

drop policy if exists voting_ballots_insert_own on public.voting_ballots;
create policy voting_ballots_insert_own on public.voting_ballots as PERMISSIVE for INSERT to authenticated with check (((voter_user_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM voting_events ve
  WHERE ((ve.id = voting_ballots.event_id) AND (ve.status = 'open'::text) AND ((ve.opens_at IS NULL) OR (ve.opens_at <= now())) AND ((ve.closes_at IS NULL) OR (ve.closes_at >= now())) AND (EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = ve.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active))))))));

drop policy if exists voting_ballots_read_own on public.voting_ballots;
create policy voting_ballots_read_own on public.voting_ballots as PERMISSIVE for SELECT to authenticated using ((voter_user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists voting_events_delete_manage on public.voting_events;
create policy voting_events_delete_manage on public.voting_events as PERMISSIVE for DELETE to authenticated using (can_manage_voting(team_id));

drop policy if exists voting_events_insert_manage on public.voting_events;
create policy voting_events_insert_manage on public.voting_events as PERMISSIVE for INSERT to authenticated with check (can_manage_voting(team_id));

drop policy if exists voting_events_read_access on public.voting_events;
create policy voting_events_read_access on public.voting_events as PERMISSIVE for SELECT to authenticated using (can_access_team(team_id));

drop policy if exists voting_events_update_manage on public.voting_events;
create policy voting_events_update_manage on public.voting_events as PERMISSIVE for UPDATE to authenticated using (can_manage_voting(team_id)) with check (can_manage_voting(team_id));

drop policy if exists voting_questions_manage on public.voting_questions;
create policy voting_questions_manage on public.voting_questions as PERMISSIVE for ALL to authenticated using ((EXISTS ( SELECT 1
   FROM voting_templates vt
  WHERE ((vt.id = voting_questions.template_id) AND ((EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = vt.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND ((cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text, 'team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (cm.permissions)))))) OR (EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = vt.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND ((tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (tm.permissions))))))))))) with check ((EXISTS ( SELECT 1
   FROM voting_templates vt
  WHERE ((vt.id = voting_questions.template_id) AND ((EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = vt.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND ((cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text, 'team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (cm.permissions)))))) OR (EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = vt.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND ((tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (tm.permissions)))))))))));

drop policy if exists voting_questions_read_member on public.voting_questions;
create policy voting_questions_read_member on public.voting_questions as PERMISSIVE for SELECT to authenticated using ((EXISTS ( SELECT 1
   FROM voting_templates vt
  WHERE ((vt.id = voting_questions.template_id) AND ((EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = vt.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active))) OR (EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = vt.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active))))))));

drop policy if exists voting_selections_insert_own on public.voting_selections;
create policy voting_selections_insert_own on public.voting_selections as PERMISSIVE for INSERT to authenticated with check ((EXISTS ( SELECT 1
   FROM voting_ballots vb
  WHERE ((vb.id = voting_selections.ballot_id) AND (vb.voter_user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists voting_selections_read_own on public.voting_selections;
create policy voting_selections_read_own on public.voting_selections as PERMISSIVE for SELECT to authenticated using ((EXISTS ( SELECT 1
   FROM voting_ballots vb
  WHERE ((vb.id = voting_selections.ballot_id) AND (vb.voter_user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists voting_templates_manage on public.voting_templates;
create policy voting_templates_manage on public.voting_templates as PERMISSIVE for ALL to authenticated using (((EXISTS ( SELECT 1
   FROM club_memberships cm
  WHERE ((cm.club_id = voting_templates.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND ((cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text, 'team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (cm.permissions)))))) OR (EXISTS ( SELECT 1
   FROM team_memberships tm
  WHERE ((tm.team_id = voting_templates.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND ((tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (tm.permissions)))))))) with check (((EXISTS ( SELECT 1
   FROM club_memberships cm
  WHERE ((cm.club_id = voting_templates.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND ((cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text, 'team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (cm.permissions)))))) OR (EXISTS ( SELECT 1
   FROM team_memberships tm
  WHERE ((tm.team_id = voting_templates.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND ((tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text])) OR ('voting'::text = ANY (tm.permissions))))))));

drop policy if exists voting_templates_read_member on public.voting_templates;
create policy voting_templates_read_member on public.voting_templates as PERMISSIVE for SELECT to authenticated using (((EXISTS ( SELECT 1
   FROM club_memberships cm
  WHERE ((cm.club_id = voting_templates.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active))) OR (EXISTS ( SELECT 1
   FROM team_memberships tm
  WHERE ((tm.team_id = voting_templates.team_id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active)))));

drop policy if exists team_logo_public_read on storage.objects;
create policy team_logo_public_read on storage.objects as PERMISSIVE for SELECT to public using ((bucket_id = 'footballpa-team-logos'::text));

drop policy if exists team_managers_delete_logo on storage.objects;
create policy team_managers_delete_logo on storage.objects as PERMISSIVE for DELETE to authenticated using (((bucket_id = 'footballpa-team-logos'::text) AND (EXISTS ( SELECT 1
   FROM teams t
  WHERE (((t.id)::text = (storage.foldername(objects.name))[1]) AND ((EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = t.id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND (tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text]))))) OR (EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = t.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND (cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text]))))) OR (EXISTS ( SELECT 1
           FROM platform_admins pa
          WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active)))))))));

drop policy if exists team_managers_update_logo on storage.objects;
create policy team_managers_update_logo on storage.objects as PERMISSIVE for UPDATE to authenticated using (((bucket_id = 'footballpa-team-logos'::text) AND (EXISTS ( SELECT 1
   FROM teams t
  WHERE (((t.id)::text = (storage.foldername(objects.name))[1]) AND ((EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = t.id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND (tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text]))))) OR (EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = t.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND (cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text]))))) OR (EXISTS ( SELECT 1
           FROM platform_admins pa
          WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active))))))))) with check (((bucket_id = 'footballpa-team-logos'::text) AND (EXISTS ( SELECT 1
   FROM teams t
  WHERE (((t.id)::text = (storage.foldername(objects.name))[1]) AND ((EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = t.id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND (tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text]))))) OR (EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = t.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND (cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text]))))) OR (EXISTS ( SELECT 1
           FROM platform_admins pa
          WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active)))))))));

drop policy if exists team_managers_upload_logo on storage.objects;
create policy team_managers_upload_logo on storage.objects as PERMISSIVE for INSERT to authenticated with check (((bucket_id = 'footballpa-team-logos'::text) AND (EXISTS ( SELECT 1
   FROM teams t
  WHERE (((t.id)::text = (storage.foldername(objects.name))[1]) AND ((EXISTS ( SELECT 1
           FROM team_memberships tm
          WHERE ((tm.team_id = t.id) AND (tm.user_id = ( SELECT auth.uid() AS uid)) AND tm.active AND (tm.role = ANY (ARRAY['team_admin'::text, 'manager'::text, 'coach'::text]))))) OR (EXISTS ( SELECT 1
           FROM club_memberships cm
          WHERE ((cm.club_id = t.club_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)) AND cm.active AND (cm.role = ANY (ARRAY['owner'::text, 'club_admin'::text]))))) OR (EXISTS ( SELECT 1
           FROM platform_admins pa
          WHERE ((pa.user_id = ( SELECT auth.uid() AS uid)) AND pa.active)))))))));


-- 5. Triggers ------------------------------------------------------------------------------------------

drop trigger if exists club_memberships_set_updated_at on public.club_memberships;
CREATE TRIGGER club_memberships_set_updated_at BEFORE UPDATE ON public.club_memberships FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists clubs_set_updated_at on public.clubs;
CREATE TRIGGER clubs_set_updated_at BEFORE UPDATE ON public.clubs FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists fpa_sync_team_domain_from_club on public.clubs;
CREATE TRIGGER fpa_sync_team_domain_from_club AFTER UPDATE OF name, badge_url, primary_colour, secondary_colour ON public.clubs FOR EACH ROW EXECUTE FUNCTION sync_team_domain_snapshot();

drop trigger if exists fixture_availability_polls_integrity_guard on public.fixture_availability_polls;
CREATE TRIGGER fixture_availability_polls_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, team_id, season_id ON public.fixture_availability_polls FOR EACH ROW EXECUTE FUNCTION private.assert_availability_poll_integrity();

drop trigger if exists fixture_availability_responses_integrity_guard on public.fixture_availability_responses;
CREATE TRIGGER fixture_availability_responses_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, team_id, season_id, player_id ON public.fixture_availability_responses FOR EACH ROW EXECUTE FUNCTION private.assert_availability_response_integrity();

drop trigger if exists fixtures_availability_poll_guard on public.fixtures;
CREATE TRIGGER fixtures_availability_poll_guard AFTER INSERT OR UPDATE OF team_id, season_id, kick_off, status ON public.fixtures FOR EACH ROW EXECUTE FUNCTION private.ensure_fixture_availability_poll();

drop trigger if exists fixtures_integrity_guard on public.fixtures;
CREATE TRIGGER fixtures_integrity_guard BEFORE INSERT OR UPDATE OF team_id, season_id ON public.fixtures FOR EACH ROW EXECUTE FUNCTION private.assert_fixture_integrity();

drop trigger if exists subs_min_minutes_fixture on public.fixtures;
CREATE TRIGGER subs_min_minutes_fixture AFTER UPDATE OF status ON public.fixtures FOR EACH ROW WHEN ((new.status IS DISTINCT FROM old.status)) EXECUTE FUNCTION subs_min_minutes_trg();

drop trigger if exists match_events_integrity_guard on public.match_events;
CREATE TRIGGER match_events_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, player_id, related_player_id ON public.match_events FOR EACH ROW EXECUTE FUNCTION private.assert_match_event_integrity();

drop trigger if exists match_events_touch_match_state on public.match_events;
CREATE TRIGGER match_events_touch_match_state AFTER INSERT OR DELETE OR UPDATE ON public.match_events FOR EACH ROW EXECUTE FUNCTION touch_match_activity();

drop trigger if exists subs_min_minutes_events on public.match_events;
CREATE TRIGGER subs_min_minutes_events AFTER INSERT OR DELETE OR UPDATE ON public.match_events FOR EACH ROW EXECUTE FUNCTION subs_min_minutes_trg();

drop trigger if exists match_lineups_integrity_guard on public.match_lineups;
CREATE TRIGGER match_lineups_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, player_id ON public.match_lineups FOR EACH ROW EXECUTE FUNCTION private.assert_match_lineup_integrity();

drop trigger if exists subs_min_minutes_lineups on public.match_lineups;
CREATE TRIGGER subs_min_minutes_lineups AFTER INSERT OR DELETE OR UPDATE ON public.match_lineups FOR EACH ROW EXECUTE FUNCTION subs_min_minutes_trg();

drop trigger if exists match_squads_integrity_guard on public.match_squads;
CREATE TRIGGER match_squads_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, player_id ON public.match_squads FOR EACH ROW EXECUTE FUNCTION private.assert_match_squad_integrity();

drop trigger if exists subs_credit_squad on public.match_squads;
CREATE TRIGGER subs_credit_squad AFTER INSERT OR UPDATE OF selected ON public.match_squads FOR EACH ROW EXECUTE FUNCTION subs_credit_squad_trg();

drop trigger if exists monzo_payments_auto_apply on public.monzo_payments;
CREATE TRIGGER monzo_payments_auto_apply AFTER INSERT OR UPDATE OF status, player_id ON public.monzo_payments FOR EACH ROW WHEN ((new.status = 'matched'::text)) EXECUTE FUNCTION monzo_payments_auto_apply_trg();

drop trigger if exists monzo_payments_queue_pot_transfer on public.monzo_payments;
CREATE TRIGGER monzo_payments_queue_pot_transfer AFTER UPDATE OF status ON public.monzo_payments FOR EACH ROW WHEN (((new.status = 'applied'::text) AND (old.status IS DISTINCT FROM 'applied'::text))) EXECUTE FUNCTION monzo_payments_queue_pot_transfer_trg();

drop trigger if exists player_portal_credentials_integrity_guard on public.player_portal_credentials;
CREATE TRIGGER player_portal_credentials_integrity_guard BEFORE INSERT OR UPDATE OF team_id, player_id ON public.player_portal_credentials FOR EACH ROW EXECUTE FUNCTION private.assert_portal_credential_integrity();

drop trigger if exists grant_core_demo_access_after_profile on public.profiles;
CREATE TRIGGER grant_core_demo_access_after_profile AFTER INSERT ON public.profiles FOR EACH ROW EXECUTE FUNCTION grant_core_demo_access();

drop trigger if exists profiles_set_updated_at on public.profiles;
CREATE TRIGGER profiles_set_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists subs_fixture_statuses_integrity_guard on public.subs_fixture_statuses;
CREATE TRIGGER subs_fixture_statuses_integrity_guard BEFORE INSERT OR UPDATE OF club_id, team_id, season_id, fixture_id, player_id ON public.subs_fixture_statuses FOR EACH ROW EXECUTE FUNCTION private.assert_subs_status_integrity();

drop trigger if exists subs_credit_payment_undo on public.subs_payments;
CREATE TRIGGER subs_credit_payment_undo AFTER DELETE ON public.subs_payments FOR EACH ROW EXECUTE FUNCTION subs_credit_payment_undo_trg();

drop trigger if exists subs_payments_integrity_guard on public.subs_payments;
CREATE TRIGGER subs_payments_integrity_guard BEFORE INSERT OR UPDATE OF club_id, team_id, season_id, player_id, fixture_id ON public.subs_payments FOR EACH ROW EXECUTE FUNCTION private.assert_subs_payment_integrity();

drop trigger if exists subs_min_minutes_subs on public.substitutions;
CREATE TRIGGER subs_min_minutes_subs AFTER INSERT OR DELETE OR UPDATE ON public.substitutions FOR EACH ROW EXECUTE FUNCTION subs_min_minutes_trg();

drop trigger if exists substitutions_integrity_guard on public.substitutions;
CREATE TRIGGER substitutions_integrity_guard BEFORE INSERT OR UPDATE OF fixture_id, player_on_id, player_off_id ON public.substitutions FOR EACH ROW EXECUTE FUNCTION private.assert_substitution_integrity();

drop trigger if exists substitutions_touch_match_state on public.substitutions;
CREATE TRIGGER substitutions_touch_match_state AFTER INSERT OR DELETE OR UPDATE ON public.substitutions FOR EACH ROW EXECUTE FUNCTION touch_match_activity();

drop trigger if exists team_memberships_integrity_guard on public.team_memberships;
CREATE TRIGGER team_memberships_integrity_guard BEFORE INSERT OR UPDATE OF team_id, player_id ON public.team_memberships FOR EACH ROW EXECUTE FUNCTION private.assert_team_membership_integrity();

drop trigger if exists team_memberships_set_updated_at on public.team_memberships;
CREATE TRIGGER team_memberships_set_updated_at BEFORE UPDATE ON public.team_memberships FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists team_players_integrity_guard on public.team_players;
CREATE TRIGGER team_players_integrity_guard BEFORE INSERT OR UPDATE OF team_id, player_id, season_id ON public.team_players FOR EACH ROW EXECUTE FUNCTION private.assert_team_player_integrity();

drop trigger if exists team_settings_legacy_portal_guard on public.team_settings;
CREATE TRIGGER team_settings_legacy_portal_guard BEFORE UPDATE OF player_portal_legacy_open ON public.team_settings FOR EACH ROW EXECUTE FUNCTION private.guard_player_portal_legacy_mode();

drop trigger if exists fpa_sync_team_domain_from_team on public.teams;
CREATE TRIGGER fpa_sync_team_domain_from_team AFTER UPDATE OF name, badge_url, club_id ON public.teams FOR EACH ROW EXECUTE FUNCTION sync_team_domain_snapshot();

drop trigger if exists teams_set_updated_at on public.teams;
CREATE TRIGGER teams_set_updated_at BEFORE UPDATE ON public.teams FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists training_attendance_integrity_guard on public.training_attendance;
CREATE TRIGGER training_attendance_integrity_guard BEFORE INSERT OR UPDATE OF session_id, player_id ON public.training_attendance FOR EACH ROW EXECUTE FUNCTION private.assert_training_attendance_integrity();

drop trigger if exists training_attendance_locked_guard on public.training_attendance;
CREATE TRIGGER training_attendance_locked_guard BEFORE INSERT OR DELETE OR UPDATE ON public.training_attendance FOR EACH ROW EXECUTE FUNCTION prevent_locked_training_attendance_change();

drop trigger if exists set_voting_events_updated_at on public.voting_events;
CREATE TRIGGER set_voting_events_updated_at BEFORE UPDATE ON public.voting_events FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists voting_events_integrity_guard on public.voting_events;
CREATE TRIGGER voting_events_integrity_guard BEFORE INSERT OR UPDATE OF club_id, team_id, fixture_id, template_id ON public.voting_events FOR EACH ROW EXECUTE FUNCTION private.assert_voting_event_integrity();

drop trigger if exists set_voting_questions_updated_at on public.voting_questions;
CREATE TRIGGER set_voting_questions_updated_at BEFORE UPDATE ON public.voting_questions FOR EACH ROW EXECUTE FUNCTION set_updated_at();

drop trigger if exists set_voting_templates_updated_at on public.voting_templates;
CREATE TRIGGER set_voting_templates_updated_at BEFORE UPDATE ON public.voting_templates FOR EACH ROW EXECUTE FUNCTION set_updated_at();


-- 6. Permissions ---------------------------------------------------------------------------------------

-- Everything is first taken away from the app roles, then exactly the live permissions are given back,
-- so the result matches live whatever the defaults were.

revoke all on table public.club_memberships from anon, authenticated, service_role;
revoke all on table public.clubs from anon, authenticated, service_role;
revoke all on table public.competitions from anon, authenticated, service_role;
revoke all on table public.fixture_availability_polls from anon, authenticated, service_role;
revoke all on table public.fixture_availability_responses from anon, authenticated, service_role;
revoke all on table public.fixtures from anon, authenticated, service_role;
revoke all on table public.match_events from anon, authenticated, service_role;
revoke all on table public.match_lineups from anon, authenticated, service_role;
revoke all on table public.match_squads from anon, authenticated, service_role;
revoke all on table public.match_states from anon, authenticated, service_role;
revoke all on table public.monzo_connections from anon, authenticated, service_role;
revoke all on table public.monzo_oauth_tokens from anon, authenticated, service_role;
revoke all on table public.monzo_payer_aliases from anon, authenticated, service_role;
revoke all on table public.monzo_payments from anon, authenticated, service_role;
revoke all on table public.monzo_pot_transfers from anon, authenticated, service_role;
revoke all on table public.pending_team_access from anon, authenticated, service_role;
revoke all on table public.platform_admins from anon, authenticated, service_role;
revoke all on table public.player_portal_credentials from anon, authenticated, service_role;
revoke all on table public.player_portal_sessions from anon, authenticated, service_role;
revoke all on table public.player_season_snapshots from anon, authenticated, service_role;
revoke all on table public.players from anon, authenticated, service_role;
revoke all on table public.portal_fixture_invites from anon, authenticated, service_role;
revoke all on table public.portal_player_limits from anon, authenticated, service_role;
revoke all on table public.profiles from anon, authenticated, service_role;
revoke all on table public.seasons from anon, authenticated, service_role;
revoke all on table public.subs_credit_ledger from anon, authenticated, service_role;
revoke all on table public.subs_fixture_statuses from anon, authenticated, service_role;
revoke all on table public.subs_payments from anon, authenticated, service_role;
revoke all on table public.subs_settings from anon, authenticated, service_role;
revoke all on table public.substitutions from anon, authenticated, service_role;
revoke all on table public.team_access_levels from anon, authenticated, service_role;
revoke all on table public.team_domains from anon, authenticated, service_role;
revoke all on table public.team_features from anon, authenticated, service_role;
revoke all on table public.team_guest_players from anon, authenticated, service_role;
revoke all on table public.team_invite_links from anon, authenticated, service_role;
revoke all on table public.team_memberships from anon, authenticated, service_role;
revoke all on table public.team_players from anon, authenticated, service_role;
revoke all on table public.team_settings from anon, authenticated, service_role;
revoke all on table public.teams from anon, authenticated, service_role;
revoke all on table public.training_attendance from anon, authenticated, service_role;
revoke all on table public.training_sessions from anon, authenticated, service_role;
revoke all on table public.voting_ballots from anon, authenticated, service_role;
revoke all on table public.voting_events from anon, authenticated, service_role;
revoke all on table public.voting_questions from anon, authenticated, service_role;
revoke all on table public.voting_selections from anon, authenticated, service_role;
revoke all on table public.voting_templates from anon, authenticated, service_role;
revoke all on function private.assert_availability_poll_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_availability_response_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_fixture_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_match_event_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_match_lineup_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_match_squad_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_portal_credential_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_subs_payment_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_subs_status_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_substitution_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_team_membership_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_team_player_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_training_attendance_integrity() from public, anon, authenticated, service_role;
revoke all on function private.assert_voting_event_integrity() from public, anon, authenticated, service_role;
revoke all on function private.build_team_availability(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function private.ensure_fixture_availability_poll() from public, anon, authenticated, service_role;
revoke all on function private.guard_player_portal_legacy_mode() from public, anon, authenticated, service_role;
revoke all on function private.player_portal_first_time_setup_internal(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text) from public, anon, authenticated, service_role;
revoke all on function private.player_portal_legacy_allowed(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function private.player_portal_login_internal(p_team_id uuid, p_player_id uuid, p_pin text) from public, anon, authenticated, service_role;
revoke all on function private.player_portal_token_valid(p_team_id uuid, p_portal_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.add_guest_player(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.add_player_quick(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid, p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.add_team_player(p_team_id uuid, p_first_name text, p_last_name text, p_date_of_birth date, p_reserve boolean, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.apply_monzo_payment(p_payment_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.apply_pending_team_access() from public, anon, authenticated, service_role;
revoke all on function public.apply_subs_credit(p_team_id uuid, p_player_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.apply_subs_min_minutes(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.assign_monzo_payment(p_payment_id uuid, p_player_id uuid, p_remember boolean) from public, anon, authenticated, service_role;
revoke all on function public.calculate_player_fixture_minutes(p_fixture_id uuid, p_player_id uuid, p_match_minutes integer) from public, anon, authenticated, service_role;
revoke all on function public.can_access_club(p_club_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_access_fixture(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_access_player(p_player_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_access_team(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_access(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_club(p_club_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_club_branding(p_club_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_fixtures(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_match(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_players(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_players_in_club(p_club_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_subs(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_team(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.can_manage_voting(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.cancel_team_access_invite(p_team_id uuid, p_pending_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.claim_team_invite_link(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.claim_team_invite_link_for_user(p_token text, p_user_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.create_team_invite_link(p_team_id uuid, p_access_level_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.delete_match_event(p_fixture_id uuid, p_event_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.delete_match_substitution(p_fixture_id uuid, p_substitution_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.delete_team_access_level(p_team_id uuid, p_level_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.dev_create_team(p_club_name text, p_team_name text, p_season_label text, p_age_group text, p_gender text, p_match_format text) from public, anon, authenticated, service_role;
revoke all on function public.finish_monzo_payment(p_payment_id uuid, p_status text, p_fixture_ids uuid[], p_leftover_pence integer) from public, anon, authenticated, service_role;
revoke all on function public.get_my_player_portal() from public, anon, authenticated, service_role;
revoke all on function public.get_my_player_portal_base() from public, anon, authenticated, service_role;
revoke all on function public.get_my_subs_credit() from public, anon, authenticated, service_role;
revoke all on function public.get_portal_limits(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_private_voting_season_report(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_subs_dashboard(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_subs_tracker_v2(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_team_access_context(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_team_availability(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_voting_centre(p_team_id uuid, p_season_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.get_voting_match_snapshot(p_team_id uuid, p_season_id uuid, p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.give_player_portal_access(p_team_id uuid, p_player_id uuid, p_date_of_birth date) from public, anon, authenticated, service_role;
revoke all on function public.grant_core_demo_access() from public, anon, authenticated, service_role;
revoke all on function public.guest_vote_data(p_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.guest_vote_submit(p_token uuid, p_guest_name text, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text) from public, anon, authenticated, service_role;
revoke all on function public.handle_new_user() from public, anon, authenticated, service_role;
revoke all on function public.is_platform_admin() from public, anon, authenticated, service_role;
revoke all on function public.list_monzo_payments(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.list_monzo_pot_transfers(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.list_portal_logins(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.list_subs_player_credits(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.list_team_access_management(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.list_team_guests(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.load_match_centre_state(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.load_match_centre_state_v2(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.monzo_normalise_name(p text) from public, anon, authenticated, service_role;
revoke all on function public.monzo_oauth_connections() from public, anon, authenticated, service_role;
revoke all on function public.monzo_payments_auto_apply_trg() from public, anon, authenticated, service_role;
revoke all on function public.monzo_payments_queue_pot_transfer_trg() from public, anon, authenticated, service_role;
revoke all on function public.monzo_store_initial_tokens(p_monzo_account_id text, p_access text, p_refresh text, p_expires_at timestamp with time zone) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_claim(p_connection_id uuid, p_holder uuid, p_limit integer) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_connections() from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_finish(p_transfer_id uuid, p_status text, p_ref text, p_error text) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_lease(p_connection_id uuid, p_holder uuid, p_seconds integer) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_reconcile_tx(p_connection_id uuid, p_holder uuid, p_tx jsonb) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_release(p_connection_id uuid, p_holder uuid, p_error text) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_save_tokens(p_connection_id uuid, p_holder uuid, p_access text, p_refresh text, p_expires_at timestamp with time zone) from public, anon, authenticated, service_role;
revoke all on function public.monzo_worker_transfer_label(p_transfer_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.peek_team_invite_link(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_availability(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_change_pin(p_token text, p_new_pin text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_dashboard(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_data(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_data_v2(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_first_time_setup_v2(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text, p_portal_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_list_players(p_team_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_list_players_v2(p_team_id uuid, p_portal_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_login_v2(p_team_id uuid, p_player_id uuid, p_pin text, p_portal_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_logout(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_payment_link(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_resolve_team(p_portal_token uuid) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_set_availability(p_token text, p_fixture_id uuid, p_available boolean) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text, p_paid_subs boolean) from public, anon, authenticated, service_role;
revoke all on function public.player_portal_subs_credit(p_token text) from public, anon, authenticated, service_role;
revoke all on function public.prepare_team_access_invite(p_team_id uuid, p_email text, p_role text, p_access_level_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.prevent_locked_training_attendance_change() from public, anon, authenticated, service_role;
revoke all on function public.preview_player_dashboard(p_team_id uuid, p_player_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.preview_player_portal(p_team_id uuid, p_player_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.record_monzo_payment(p_secret text, p_tx jsonb) from public, anon, authenticated, service_role;
revoke all on function public.record_subs_payment(p_team_id uuid, p_season_id uuid, p_player_id uuid, p_amount_pence integer, p_method text, p_note text) from public, anon, authenticated, service_role;
revoke all on function public.remove_monzo_payer_alias(p_alias_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.remove_team_staff_access(p_team_id uuid, p_user_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.reset_match_centre_state(p_fixture_id uuid, p_formation text, p_xi jsonb) from public, anon, authenticated, service_role;
revoke all on function public.rotate_team_public_token(p_team_id uuid, p_kind text) from public, anon, authenticated, service_role;
revoke all on function public.save_fixture_squad(p_fixture_id uuid, p_player_ids uuid[]) from public, anon, authenticated, service_role;
revoke all on function public.save_match_centre_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_home_score integer, p_away_score integer, p_formation text, p_xi jsonb, p_events jsonb, p_substitutions jsonb) from public, anon, authenticated, service_role;
revoke all on function public.save_match_lineup_positions(p_fixture_id uuid, p_positions jsonb) from public, anon, authenticated, service_role;
revoke all on function public.save_match_runtime_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_formation text, p_xi jsonb) from public, anon, authenticated, service_role;
revoke all on function public.save_subs_settings(p_team_id uuid, p_season_id uuid, p_charge_model text, p_amount_pence integer) from public, anon, authenticated, service_role;
revoke all on function public.save_team_access_level(p_team_id uuid, p_level_id uuid, p_name text, p_description text, p_permissions text[]) from public, anon, authenticated, service_role;
revoke all on function public.set_fixture_subs_paid(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_paid boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_match_starting_lineup(p_fixture_id uuid, p_formation text, p_xi jsonb) from public, anon, authenticated, service_role;
revoke all on function public.set_my_fixture_availability(p_fixture_id uuid, p_available boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_player_fixture_availability(p_fixture_id uuid, p_player_id uuid, p_available boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_player_guest(p_team_id uuid, p_player_id uuid, p_guest boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_player_portal_access(p_team_id uuid, p_player_id uuid, p_active boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_player_portal_limited(p_team_id uuid, p_player_id uuid, p_limited boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_portal_fixture_invite(p_team_id uuid, p_fixture_id uuid, p_player_id uuid, p_invited boolean) from public, anon, authenticated, service_role;
revoke all on function public.set_subs_match_status(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text) from public, anon, authenticated, service_role;
revoke all on function public.set_subs_match_status_with_credit(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text) from public, anon, authenticated, service_role;
revoke all on function public.set_team_staff_access(p_team_id uuid, p_user_id uuid, p_role text, p_access_level_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.set_updated_at() from public, anon, authenticated, service_role;
revoke all on function public.set_voting_open_event(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_open boolean) from public, anon, authenticated, service_role;
revoke all on function public.submit_voting_ballot(p_event_id uuid, p_answers jsonb) from public, anon, authenticated, service_role;
revoke all on function public.subs_credit_payment_undo_trg() from public, anon, authenticated, service_role;
revoke all on function public.subs_credit_squad_trg() from public, anon, authenticated, service_role;
revoke all on function public.subs_min_minutes_trg() from public, anon, authenticated, service_role;
revoke all on function public.subs_minutes_played(p_fixture_id uuid, p_player_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.subs_player_credit_snapshot(p_team uuid, p_player uuid) from public, anon, authenticated, service_role;
revoke all on function public.sync_match_event_score(p_fixture_id uuid) from public, anon, authenticated, service_role;
revoke all on function public.sync_team_domain_snapshot() from public, anon, authenticated, service_role;
revoke all on function public.team_has_capability(p_team_id uuid, p_capability text) from public, anon, authenticated, service_role;
revoke all on function public.touch_match_activity() from public, anon, authenticated, service_role;
revoke all on function public.update_club_branding(p_club_id uuid, p_primary_colour text, p_secondary_colour text) from public, anon, authenticated, service_role;
revoke all on function public.upsert_match_event(p_fixture_id uuid, p_event_id uuid, p_type text, p_player_id uuid, p_related_player_id uuid, p_minute integer, p_stoppage_minute integer, p_team_side text, p_zone text, p_details jsonb) from public, anon, authenticated, service_role;
revoke all on function public.upsert_match_substitutions(p_fixture_id uuid, p_substitutions jsonb) from public, anon, authenticated, service_role;
revoke all on function public.voting_guest_link(p_event_id uuid, p_regenerate boolean) from public, anon, authenticated, service_role;
revoke all on function public.voting_guest_voters(p_event_id uuid) from public, anon, authenticated, service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.club_memberships to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.club_memberships to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.club_memberships to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.clubs to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.clubs to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.clubs to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.competitions to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.competitions to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.competitions to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.fixture_availability_polls to anon;
grant REFERENCES, SELECT, TRIGGER, TRUNCATE on table public.fixture_availability_polls to authenticated;
grant REFERENCES, TRIGGER, TRUNCATE on table public.fixture_availability_polls to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.fixture_availability_responses to anon;
grant REFERENCES, SELECT, TRIGGER, TRUNCATE on table public.fixture_availability_responses to authenticated;
grant REFERENCES, TRIGGER, TRUNCATE on table public.fixture_availability_responses to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.fixtures to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.fixtures to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.fixtures to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_events to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_events to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_events to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_lineups to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_lineups to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_lineups to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_squads to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_squads to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_squads to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_states to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_states to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.match_states to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.monzo_connections to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.monzo_oauth_tokens to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.monzo_payer_aliases to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.monzo_payments to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.monzo_pot_transfers to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.pending_team_access to service_role;
grant SELECT on table public.platform_admins to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.platform_admins to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.player_portal_credentials to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.player_portal_sessions to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.player_season_snapshots to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.players to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.players to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.players to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.portal_fixture_invites to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.portal_player_limits to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.profiles to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.profiles to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.profiles to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.seasons to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.seasons to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.seasons to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.subs_credit_ledger to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_fixture_statuses to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_fixture_statuses to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_payments to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_payments to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_payments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_settings to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_settings to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.subs_settings to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.substitutions to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.substitutions to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.substitutions to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.team_access_levels to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_domains to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_domains to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_domains to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_features to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_features to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_features to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.team_guest_players to service_role;
grant REFERENCES, TRIGGER, TRUNCATE on table public.team_invite_links to anon;
grant REFERENCES, TRIGGER, TRUNCATE on table public.team_invite_links to authenticated;
grant REFERENCES, TRIGGER, TRUNCATE on table public.team_invite_links to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_memberships to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_memberships to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_memberships to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_players to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_players to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_players to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_settings to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_settings to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.team_settings to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.teams to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.teams to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.teams to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_attendance to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_attendance to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_attendance to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_sessions to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_sessions to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.training_sessions to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_ballots to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_ballots to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_ballots to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_events to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_events to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_events to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_questions to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_questions to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_questions to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_selections to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_selections to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_selections to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_templates to anon;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_templates to authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on table public.voting_templates to service_role;
grant execute on function private.assert_fixture_integrity() to anon;
grant execute on function private.assert_fixture_integrity() to authenticated;
grant execute on function private.assert_fixture_integrity() to service_role;
grant execute on function private.assert_match_event_integrity() to anon;
grant execute on function private.assert_match_event_integrity() to authenticated;
grant execute on function private.assert_match_event_integrity() to service_role;
grant execute on function private.assert_match_lineup_integrity() to anon;
grant execute on function private.assert_match_lineup_integrity() to authenticated;
grant execute on function private.assert_match_lineup_integrity() to service_role;
grant execute on function private.assert_match_squad_integrity() to anon;
grant execute on function private.assert_match_squad_integrity() to authenticated;
grant execute on function private.assert_match_squad_integrity() to service_role;
grant execute on function private.assert_portal_credential_integrity() to anon;
grant execute on function private.assert_portal_credential_integrity() to authenticated;
grant execute on function private.assert_portal_credential_integrity() to service_role;
grant execute on function private.assert_subs_payment_integrity() to anon;
grant execute on function private.assert_subs_payment_integrity() to authenticated;
grant execute on function private.assert_subs_payment_integrity() to service_role;
grant execute on function private.assert_subs_status_integrity() to anon;
grant execute on function private.assert_subs_status_integrity() to authenticated;
grant execute on function private.assert_subs_status_integrity() to service_role;
grant execute on function private.assert_substitution_integrity() to anon;
grant execute on function private.assert_substitution_integrity() to authenticated;
grant execute on function private.assert_substitution_integrity() to service_role;
grant execute on function private.assert_team_membership_integrity() to anon;
grant execute on function private.assert_team_membership_integrity() to authenticated;
grant execute on function private.assert_team_membership_integrity() to service_role;
grant execute on function private.assert_team_player_integrity() to anon;
grant execute on function private.assert_team_player_integrity() to authenticated;
grant execute on function private.assert_team_player_integrity() to service_role;
grant execute on function private.assert_training_attendance_integrity() to anon;
grant execute on function private.assert_training_attendance_integrity() to authenticated;
grant execute on function private.assert_training_attendance_integrity() to service_role;
grant execute on function private.assert_voting_event_integrity() to anon;
grant execute on function private.assert_voting_event_integrity() to authenticated;
grant execute on function private.assert_voting_event_integrity() to service_role;
grant execute on function public.add_guest_player(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid) to authenticated;
grant execute on function public.add_player_quick(p_team_id uuid, p_first_name text, p_last_name text, p_season_id uuid, p_fixture_id uuid) to authenticated;
grant execute on function public.add_team_player(p_team_id uuid, p_first_name text, p_last_name text, p_date_of_birth date, p_reserve boolean, p_season_id uuid) to authenticated;
grant execute on function public.apply_pending_team_access() to service_role;
grant execute on function public.assign_monzo_payment(p_payment_id uuid, p_player_id uuid, p_remember boolean) to authenticated;
grant execute on function public.can_access_club(p_club_id uuid) to authenticated;
grant execute on function public.can_access_club(p_club_id uuid) to service_role;
grant execute on function public.can_access_fixture(p_fixture_id uuid) to authenticated;
grant execute on function public.can_access_fixture(p_fixture_id uuid) to service_role;
grant execute on function public.can_access_player(p_player_id uuid) to authenticated;
grant execute on function public.can_access_player(p_player_id uuid) to service_role;
grant execute on function public.can_access_team(p_team_id uuid) to anon;
grant execute on function public.can_access_team(p_team_id uuid) to authenticated;
grant execute on function public.can_access_team(p_team_id uuid) to service_role;
grant execute on function public.can_manage_access(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_club(p_club_id uuid) to authenticated;
grant execute on function public.can_manage_club(p_club_id uuid) to service_role;
grant execute on function public.can_manage_club_branding(p_club_id uuid) to authenticated;
grant execute on function public.can_manage_club_branding(p_club_id uuid) to service_role;
grant execute on function public.can_manage_fixtures(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_fixtures(p_team_id uuid) to service_role;
grant execute on function public.can_manage_match(p_fixture_id uuid) to authenticated;
grant execute on function public.can_manage_match(p_fixture_id uuid) to service_role;
grant execute on function public.can_manage_players(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_players(p_team_id uuid) to service_role;
grant execute on function public.can_manage_players_in_club(p_club_id uuid) to authenticated;
grant execute on function public.can_manage_players_in_club(p_club_id uuid) to service_role;
grant execute on function public.can_manage_subs(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_subs(p_team_id uuid) to service_role;
grant execute on function public.can_manage_team(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_team(p_team_id uuid) to service_role;
grant execute on function public.can_manage_voting(p_team_id uuid) to authenticated;
grant execute on function public.can_manage_voting(p_team_id uuid) to service_role;
grant execute on function public.cancel_team_access_invite(p_team_id uuid, p_pending_id uuid) to authenticated;
grant execute on function public.claim_team_invite_link(p_token text) to authenticated;
grant execute on function public.claim_team_invite_link_for_user(p_token text, p_user_id uuid) to service_role;
grant execute on function public.create_team_invite_link(p_team_id uuid, p_access_level_id uuid) to authenticated;
grant execute on function public.delete_match_event(p_fixture_id uuid, p_event_id uuid) to authenticated;
grant execute on function public.delete_match_substitution(p_fixture_id uuid, p_substitution_id uuid) to authenticated;
grant execute on function public.delete_team_access_level(p_team_id uuid, p_level_id uuid) to authenticated;
grant execute on function public.dev_create_team(p_club_name text, p_team_name text, p_season_label text, p_age_group text, p_gender text, p_match_format text) to authenticated;
grant execute on function public.dev_create_team(p_club_name text, p_team_name text, p_season_label text, p_age_group text, p_gender text, p_match_format text) to service_role;
grant execute on function public.finish_monzo_payment(p_payment_id uuid, p_status text, p_fixture_ids uuid[], p_leftover_pence integer) to authenticated;
grant execute on function public.get_my_player_portal() to authenticated;
grant execute on function public.get_my_player_portal_base() to service_role;
grant execute on function public.get_my_subs_credit() to authenticated;
grant execute on function public.get_portal_limits(p_team_id uuid) to authenticated;
grant execute on function public.get_private_voting_season_report(p_team_id uuid, p_season_id uuid) to authenticated;
grant execute on function public.get_private_voting_season_report(p_team_id uuid, p_season_id uuid) to service_role;
grant execute on function public.get_subs_dashboard(p_team_id uuid, p_season_id uuid) to authenticated;
grant execute on function public.get_subs_dashboard(p_team_id uuid, p_season_id uuid) to service_role;
grant execute on function public.get_subs_tracker_v2(p_team_id uuid, p_season_id uuid) to authenticated;
grant execute on function public.get_subs_tracker_v2(p_team_id uuid, p_season_id uuid) to service_role;
grant execute on function public.get_team_access_context(p_team_id uuid) to authenticated;
grant execute on function public.get_team_access_context(p_team_id uuid) to service_role;
grant execute on function public.get_team_availability(p_team_id uuid, p_season_id uuid) to anon;
grant execute on function public.get_team_availability(p_team_id uuid, p_season_id uuid) to authenticated;
grant execute on function public.get_voting_centre(p_team_id uuid, p_season_id uuid) to authenticated;
grant execute on function public.get_voting_centre(p_team_id uuid, p_season_id uuid) to service_role;
grant execute on function public.get_voting_match_snapshot(p_team_id uuid, p_season_id uuid, p_fixture_id uuid) to authenticated;
grant execute on function public.get_voting_match_snapshot(p_team_id uuid, p_season_id uuid, p_fixture_id uuid) to service_role;
grant execute on function public.give_player_portal_access(p_team_id uuid, p_player_id uuid, p_date_of_birth date) to authenticated;
grant execute on function public.grant_core_demo_access() to service_role;
grant execute on function public.guest_vote_data(p_token uuid) to anon;
grant execute on function public.guest_vote_data(p_token uuid) to authenticated;
grant execute on function public.guest_vote_submit(p_token uuid, p_guest_name text, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text) to anon;
grant execute on function public.guest_vote_submit(p_token uuid, p_guest_name text, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text) to authenticated;
grant execute on function public.handle_new_user() to service_role;
grant execute on function public.is_platform_admin() to authenticated;
grant execute on function public.is_platform_admin() to service_role;
grant execute on function public.list_monzo_payments(p_team_id uuid) to authenticated;
grant execute on function public.list_monzo_pot_transfers(p_team_id uuid) to authenticated;
grant execute on function public.list_portal_logins(p_team_id uuid) to authenticated;
grant execute on function public.list_subs_player_credits(p_team_id uuid) to authenticated;
grant execute on function public.list_team_access_management(p_team_id uuid) to authenticated;
grant execute on function public.list_team_guests(p_team_id uuid) to authenticated;
grant execute on function public.load_match_centre_state(p_fixture_id uuid) to authenticated;
grant execute on function public.load_match_centre_state(p_fixture_id uuid) to service_role;
grant execute on function public.load_match_centre_state_v2(p_fixture_id uuid) to authenticated;
grant execute on function public.monzo_oauth_connections() to service_role;
grant execute on function public.monzo_store_initial_tokens(p_monzo_account_id text, p_access text, p_refresh text, p_expires_at timestamp with time zone) to service_role;
grant execute on function public.monzo_worker_claim(p_connection_id uuid, p_holder uuid, p_limit integer) to service_role;
grant execute on function public.monzo_worker_connections() to service_role;
grant execute on function public.monzo_worker_finish(p_transfer_id uuid, p_status text, p_ref text, p_error text) to service_role;
grant execute on function public.monzo_worker_lease(p_connection_id uuid, p_holder uuid, p_seconds integer) to service_role;
grant execute on function public.monzo_worker_reconcile_tx(p_connection_id uuid, p_holder uuid, p_tx jsonb) to service_role;
grant execute on function public.monzo_worker_release(p_connection_id uuid, p_holder uuid, p_error text) to service_role;
grant execute on function public.monzo_worker_save_tokens(p_connection_id uuid, p_holder uuid, p_access text, p_refresh text, p_expires_at timestamp with time zone) to service_role;
grant execute on function public.monzo_worker_transfer_label(p_transfer_id uuid) to service_role;
grant execute on function public.peek_team_invite_link(p_token text) to anon;
grant execute on function public.peek_team_invite_link(p_token text) to authenticated;
grant execute on function public.peek_team_invite_link(p_token text) to service_role;
grant execute on function public.player_portal_availability(p_token text) to anon;
grant execute on function public.player_portal_availability(p_token text) to authenticated;
grant execute on function public.player_portal_change_pin(p_token text, p_new_pin text) to anon;
grant execute on function public.player_portal_change_pin(p_token text, p_new_pin text) to authenticated;
grant execute on function public.player_portal_change_pin(p_token text, p_new_pin text) to service_role;
grant execute on function public.player_portal_dashboard(p_token text) to anon;
grant execute on function public.player_portal_dashboard(p_token text) to authenticated;
grant execute on function public.player_portal_dashboard(p_token text) to service_role;
grant execute on function public.player_portal_data(p_token text) to anon;
grant execute on function public.player_portal_data(p_token text) to authenticated;
grant execute on function public.player_portal_data(p_token text) to service_role;
grant execute on function public.player_portal_data_v2(p_token text) to anon;
grant execute on function public.player_portal_data_v2(p_token text) to authenticated;
grant execute on function public.player_portal_data_v2(p_token text) to service_role;
grant execute on function public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text) to anon;
grant execute on function public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text) to authenticated;
grant execute on function public.player_portal_first_time_setup(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text) to service_role;
grant execute on function public.player_portal_first_time_setup_v2(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text, p_portal_token uuid) to anon;
grant execute on function public.player_portal_first_time_setup_v2(p_team_id uuid, p_player_id uuid, p_date_of_birth date, p_new_pin text, p_portal_token uuid) to authenticated;
grant execute on function public.player_portal_list_players(p_team_id uuid) to anon;
grant execute on function public.player_portal_list_players(p_team_id uuid) to authenticated;
grant execute on function public.player_portal_list_players(p_team_id uuid) to service_role;
grant execute on function public.player_portal_list_players_v2(p_team_id uuid, p_portal_token uuid) to anon;
grant execute on function public.player_portal_list_players_v2(p_team_id uuid, p_portal_token uuid) to authenticated;
grant execute on function public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text) to anon;
grant execute on function public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text) to authenticated;
grant execute on function public.player_portal_login(p_team_id uuid, p_player_id uuid, p_pin text) to service_role;
grant execute on function public.player_portal_login_v2(p_team_id uuid, p_player_id uuid, p_pin text, p_portal_token uuid) to anon;
grant execute on function public.player_portal_login_v2(p_team_id uuid, p_player_id uuid, p_pin text, p_portal_token uuid) to authenticated;
grant execute on function public.player_portal_logout(p_token text) to anon;
grant execute on function public.player_portal_logout(p_token text) to authenticated;
grant execute on function public.player_portal_logout(p_token text) to service_role;
grant execute on function public.player_portal_payment_link(p_token text) to anon;
grant execute on function public.player_portal_payment_link(p_token text) to authenticated;
grant execute on function public.player_portal_payment_link(p_token text) to service_role;
grant execute on function public.player_portal_resolve_team(p_portal_token uuid) to anon;
grant execute on function public.player_portal_resolve_team(p_portal_token uuid) to authenticated;
grant execute on function public.player_portal_resolve_team(p_portal_token uuid) to service_role;
grant execute on function public.player_portal_set_availability(p_token text, p_fixture_id uuid, p_available boolean) to anon;
grant execute on function public.player_portal_set_availability(p_token text, p_fixture_id uuid, p_available boolean) to authenticated;
grant execute on function public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text, p_paid_subs boolean) to anon;
grant execute on function public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text, p_paid_subs boolean) to authenticated;
grant execute on function public.player_portal_submit_vote(p_token text, p_event_id uuid, p_rank1 uuid, p_rank2 uuid, p_rank3 uuid, p_fun uuid, p_reason text, p_paid_subs boolean) to service_role;
grant execute on function public.player_portal_subs_credit(p_token text) to anon;
grant execute on function public.player_portal_subs_credit(p_token text) to authenticated;
grant execute on function public.prepare_team_access_invite(p_team_id uuid, p_email text, p_role text, p_access_level_id uuid) to authenticated;
grant execute on function public.prevent_locked_training_attendance_change() to service_role;
grant execute on function public.preview_player_dashboard(p_team_id uuid, p_player_id uuid) to authenticated;
grant execute on function public.preview_player_portal(p_team_id uuid, p_player_id uuid) to authenticated;
grant execute on function public.preview_player_portal(p_team_id uuid, p_player_id uuid) to service_role;
grant execute on function public.record_monzo_payment(p_secret text, p_tx jsonb) to service_role;
grant execute on function public.record_subs_payment(p_team_id uuid, p_season_id uuid, p_player_id uuid, p_amount_pence integer, p_method text, p_note text) to authenticated;
grant execute on function public.record_subs_payment(p_team_id uuid, p_season_id uuid, p_player_id uuid, p_amount_pence integer, p_method text, p_note text) to service_role;
grant execute on function public.remove_monzo_payer_alias(p_alias_id uuid) to authenticated;
grant execute on function public.remove_team_staff_access(p_team_id uuid, p_user_id uuid) to authenticated;
grant execute on function public.reset_match_centre_state(p_fixture_id uuid, p_formation text, p_xi jsonb) to authenticated;
grant execute on function public.rotate_team_public_token(p_team_id uuid, p_kind text) to authenticated;
grant execute on function public.save_fixture_squad(p_fixture_id uuid, p_player_ids uuid[]) to authenticated;
grant execute on function public.save_match_centre_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_home_score integer, p_away_score integer, p_formation text, p_xi jsonb, p_events jsonb, p_substitutions jsonb) to authenticated;
grant execute on function public.save_match_centre_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_home_score integer, p_away_score integer, p_formation text, p_xi jsonb, p_events jsonb, p_substitutions jsonb) to service_role;
grant execute on function public.save_match_lineup_positions(p_fixture_id uuid, p_positions jsonb) to authenticated;
grant execute on function public.save_match_runtime_state(p_fixture_id uuid, p_phase text, p_elapsed_seconds integer, p_running boolean, p_formation text, p_xi jsonb) to authenticated;
grant execute on function public.save_subs_settings(p_team_id uuid, p_season_id uuid, p_charge_model text, p_amount_pence integer) to authenticated;
grant execute on function public.save_subs_settings(p_team_id uuid, p_season_id uuid, p_charge_model text, p_amount_pence integer) to service_role;
grant execute on function public.save_team_access_level(p_team_id uuid, p_level_id uuid, p_name text, p_description text, p_permissions text[]) to authenticated;
grant execute on function public.set_fixture_subs_paid(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_paid boolean) to authenticated;
grant execute on function public.set_fixture_subs_paid(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_paid boolean) to service_role;
grant execute on function public.set_match_starting_lineup(p_fixture_id uuid, p_formation text, p_xi jsonb) to authenticated;
grant execute on function public.set_match_starting_lineup(p_fixture_id uuid, p_formation text, p_xi jsonb) to service_role;
grant execute on function public.set_my_fixture_availability(p_fixture_id uuid, p_available boolean) to authenticated;
grant execute on function public.set_player_fixture_availability(p_fixture_id uuid, p_player_id uuid, p_available boolean) to authenticated;
grant execute on function public.set_player_guest(p_team_id uuid, p_player_id uuid, p_guest boolean) to authenticated;
grant execute on function public.set_player_portal_access(p_team_id uuid, p_player_id uuid, p_active boolean) to authenticated;
grant execute on function public.set_player_portal_limited(p_team_id uuid, p_player_id uuid, p_limited boolean) to authenticated;
grant execute on function public.set_portal_fixture_invite(p_team_id uuid, p_fixture_id uuid, p_player_id uuid, p_invited boolean) to authenticated;
grant execute on function public.set_subs_match_status(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text) to authenticated;
grant execute on function public.set_subs_match_status(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text) to service_role;
grant execute on function public.set_subs_match_status_with_credit(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_player_id uuid, p_status text) to authenticated;
grant execute on function public.set_team_staff_access(p_team_id uuid, p_user_id uuid, p_role text, p_access_level_id uuid) to authenticated;
grant execute on function public.set_updated_at() to service_role;
grant execute on function public.set_voting_open_event(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_open boolean) to authenticated;
grant execute on function public.set_voting_open_event(p_team_id uuid, p_season_id uuid, p_fixture_id uuid, p_open boolean) to service_role;
grant execute on function public.submit_voting_ballot(p_event_id uuid, p_answers jsonb) to authenticated;
grant execute on function public.submit_voting_ballot(p_event_id uuid, p_answers jsonb) to service_role;
grant execute on function public.sync_team_domain_snapshot() to service_role;
grant execute on function public.team_has_capability(p_team_id uuid, p_capability text) to authenticated;
grant execute on function public.team_has_capability(p_team_id uuid, p_capability text) to service_role;
grant execute on function public.update_club_branding(p_club_id uuid, p_primary_colour text, p_secondary_colour text) to authenticated;
grant execute on function public.update_club_branding(p_club_id uuid, p_primary_colour text, p_secondary_colour text) to service_role;
grant execute on function public.upsert_match_event(p_fixture_id uuid, p_event_id uuid, p_type text, p_player_id uuid, p_related_player_id uuid, p_minute integer, p_stoppage_minute integer, p_team_side text, p_zone text, p_details jsonb) to authenticated;
grant execute on function public.upsert_match_substitutions(p_fixture_id uuid, p_substitutions jsonb) to authenticated;
grant execute on function public.voting_guest_link(p_event_id uuid, p_regenerate boolean) to authenticated;
grant execute on function public.voting_guest_voters(p_event_id uuid) to authenticated;


-- 7. Scheduled job (pg_cron) ----------------------------------------------------------------------------

-- monzo-pot-transfer
select cron.schedule('monzo-pot-transfer', '* * * * *', '
  select net.http_post(
    url := ''https://hennzggqaquevqgiucqn.supabase.co/functions/v1/monzo-pot-transfer'',
    headers := jsonb_build_object(
      ''Content-Type'', ''application/json'',
      ''x-worker-secret'', (select decrypted_secret from vault.decrypted_secrets where name = ''monzo_worker_secret'')
    ),
    body := ''{}''::jsonb,
    timeout_milliseconds := 120000
  );
  ');


commit;

- **In review (5 Dec)**: League Model refreshed with verified Division 1 West results through 28 Nov 2026. Corrected four cup matches that had been mistakenly included in the league trajectory (Perranporth–Illogan 5 Sep, Mawnan–Porthleven 12 Sep, Goonhavern–Frogpool 26 Sep, Probus–St Buryan 17 Oct). Recalculated neutral strength ratings and a reproducible 50,000-run remaining-season simulation. Current top three: Mawnan 75.4% title chance, Holman 20.4%, Perranporth 4.0%; Perranporth central finish 3rd, 2nd–4th band. No database change; Perranporth 1st Team admin only.\n# Football PA Core: STATUS

Read this file and AI_WORKING_RULES.md at the start of every session. Anything not written here counts as forgotten.

## Where we are (6 Oct 2026)

- **In review (14 Dec)**: League Model refreshed through 12 Dec 2026 using verified Division 1 West results only. Added the three 5 Dec league games and six 12 Dec league games; explicitly excluded 5 Dec cup ties (West Cornwall–Frogpool and Culdrose–Probus) and Mawnan's 12 Dec Intermediate Cup tie. Re-ran the neutral 50,000-season simulation from the cleaned league result set. Current top three title chances: Mawnan 61.4%, Holman 26.2%, Perranporth 11.9%; Perranporth central finish 3rd, 1st–4th band. No database change; Perranporth 1st Team admin only.

- **In review (14 Dec)**: Live Score now knows the three 9-a-side formations added to Match Centre in #63 (3-4-1, 2-4-2, 4-3-1), so it can place players on the public pitch for them. New smoke check fails if the two formation lists ever differ. Edge function `team-scoreboard` must be redeployed to take effect (owner approval). No database change. Teams playing 9-a-side.

- **In review (14 Dec)**: Match page (match-hub) has a "change game" dropdown next to "All matches": it lists the team's games (date, opponent, H/A, score once played) and opens the chosen one on the same tab. Page change only, no database change. All teams.

- **In review (14 Dec)**: On a phone, the Match tab no longer shows the Live Score / Share link / Copy link bar, so the pitch and buttons get the room (Adam, after testing on his phone). The bar still shows on the other tabs (Overview, Squad, Votes, Subs). Page change only. All teams.

- **In review (14 Dec)**: PR #62 (mobile pre-match layout, match ordering, share bar on Overview only) was merged straight into `main` on 9 Dec, so the 14 Dec release was refused (main had changes dev did not). This brings #62 into dev. Two clashes in match-centre.html, both kept from each side: the 9-a-side pitch sizing (#63) and the pre-match planning layout (#62); and the lineup hint wording from #63 plus #62's pre-match switch. Rule reminder: PRs go to `dev`, never `main`.

- **In review (14 Dec)**: Release workflow tidy-up. (1) The rollback tag now includes the time (`prod-YYYY-MM-DD-HHMM`), so more than one release a day is allowed (before, a second release on the same day was refused). (2) Removed the old "Manual Production Release" (capital R) workflow, which only printed instructions and did not release anything; the real one is "Manual production release". (3) RELEASE.md rewritten to match how releases actually work. No app or database change.

- **In review (6 Dec)**: Restore the production commit history on a branch from dev while keeping the reviewed #60 code exactly as-is. This unblocks the fast-forward gate once the owner merges using a merge commit and verifies the exact dev tip. No live change or Supabase deployment. Release includes prior work for Perranporth 1st Team and Dynamos Girls U10.

- **In review (14 Dec)**: Match Centre keeps unsaved goals, cards and subs on the phone as well as on screen, and sends them when Match Centre is opened again, so they survive the phone closing the page with no signal. Deleting a goal or sub that never saved now removes it for good (before, the automatic retry could bring it back). New test `scripts/save-guard-test.mjs` runs with the smoke checks. Needs the owner's dummy match on dev, including one goal with the phone in flight mode, then close and reopen. No database change. All teams using Match Centre.

- **In review (6 Dec)**: Reconciled the direct-to-main Live Score sharing/starting-lineup fixes back onto dev while preserving the Dynamos/all-team public lineup change. This supersedes conflicted PR #59. No database schema change.

- **In review (14 Dec)**: Every page now loads one exact version of the Supabase library (2.117.3, the version the HybridOne rebuild is tested on) instead of "the latest 2.x", so a new Supabase release can't change the live app without a release of ours. New smoke check enforces it. Needs the owner's dummy match on dev before release. No database change. All teams.

- **In review (6 Dec)**: Public Live Score lineup is no longer restricted to Perranporth. Any team can publish a saved/confirmed lineup, and an already-live match can fall back to the Match Centre `current_xi` if the formal starter rows are empty. This specifically fixes Dynamos Girls U10 live lineup visibility for the Redruth game. No scoring logic or database schema change.

- **In review (14 Nov)**: V3.1 League Model visual dashboard added as `league-model.html` for Perranporth 1st Team. It is a dated, read-only model snapshot (strength chart, title probabilities, finishing bands, result-impact view and forecast trajectory). No database change. The page is now restricted to users with team-management access and appears as **League Model** in the Perranporth admin navigation only.
- **In review (15 Nov)**: League Model trajectory now separates evidence from forecast visually: solid lines/dots are historical checkpoints based on completed league results; a dotted segment runs from each team's latest completed checkpoint to today's central projected finish at the end of the season. No model weighting or database change. Perranporth 1st Team admin only.

- Work is now done with Claude only. ChatGPT has stopped working on Football PA.
- Release gate live on `main` (PR #16, merged 2 Oct). `dev` brought level with `main` (PR #18).
- Save fix (`match-save-guard.js`, PR #17) released to production 3 Oct (rollback tag `prod-2026-10-03`).
- Invite staff by text/WhatsApp: shareable single-use link. Database table/functions and edge function are live; `join.html` and the Access Management button shipped in PR `feat/invite-link-by-text`.
- **In progress**: lineup confirmation workflow (two-phase: "Confirm starting lineup" pre-match, "Edit starting lineup" during match with warning). Edge function `confirm-starting-lineup` created, Match Centre UI updated (PR `feat/lineup-confirmation`).
- Live addresses (Vercel project `football-pa-core-web`): footballpa.com, app.footballpa.com, core.footballpa.com. Vercel deploys every change to `main`.
- **In review (14 Dec)**: The live database's functions, security rules, triggers and permissions are now in the repo: `supabase/migrations/20261214120000_live_database_snapshot.sql`, taken read-only from live on 14 Dec (153 functions, 63 policies, 46 tables with RLS, 38 triggers, permissions, Monzo scheduled job; 4 QuarryHQ storage policies left out). Proven by rebuilding a local database from the repo and comparing it with live: every function, policy, trigger and RLS switch matches, and all 153 function definitions are word-for-word identical. Not to be run on live (live already matches it). Tables still come from the older baseline, which cannot rebuild on its own; export part 2 will replace it. No live change.

- Database: Supabase project "Football PA Core" (`hennzggqaquevqgiucqn`). It also holds the old Perranporth app data (`perranporth` schema) and QuarryHQ tables.

- **In review (14 Dec), SECURITY**: Player portal PIN lockout fixed. Before: a wrong PIN's failed-attempt count was undone by the error it raised, so 5 wrong PINs never locked anything (a 4-digit PIN could be guessed), and "first-time setup" let anyone with a player's date of birth replace a PIN the player had already chosen, with no limit on guesses. Now: 5 wrong PINs or dates of birth lock that player's login for 15 minutes, and first-time setup only works until the player chooses a PIN (a manager giving portal access again resets that, as before). Migration `20261214130000_player_portal_pin_lockout.sql` (owner runs it in the SQL Editor after releasing `player-portal.html`); rollback is the two functions in the 14 Dec snapshot. Proven on a local rebuild in 6 scenarios. All teams with the player portal (Perranporth).

- **In review (14 Dec)**: Managers can give a player a temporary PIN: Players, then Reset login, then "Give a temporary PIN instead". It shows a random 4-digit PIN once (with a Copy message button), unlocks the login, signs the player out of other phones and keeps their date of birth on file; after logging in with it the portal asks them to choose their own PIN. The "Reset login" box is also readable in the dark theme now. Migration `20261214150000_player_portal_temporary_pin.sql` (owner runs it in the SQL Editor before releasing players.html); rollback: drop the function. Teams with the player portal (Perranporth).

- **In review (3 Nov)**: Monzo payments into the Subs Tracker (branch `claude/project-thread-cggm03`). New tables/functions in migration `20261103210000_monzo_subs_payments.sql`, edge function `monzo-webhook`, Monzo panel on `subs.html`. Live 3 Nov: Monzo payments mark games paid automatically (see log). The Monzo panel on the Subs Tracker appears after the next production release. Affects any team with a Monzo connection; Perranporth 1st Team first.

- **In review (4 Nov)**: No subs for under 20 minutes. Finished matches automatically mark players with fewer than `subs_settings.min_minutes` (20) minutes as N/A, unless already paid or a manager set a status. Migration `20261104120000_subs_min_minutes.sql`. Perranporth 1st Team (any team with subs).
- **In review (4 Nov)**: Monzo pot transfers within about a minute (Adam: "should be automatic"): hold 0, worker every minute, retry backoff. Branch `claude/project-thread-cggm03`.
- **In review (3 Nov)**: Monzo pot transfers (branch `claude/project-thread-cggm03`). Moves subs that Football PA has marked paid into the "Perranporth Subs" pot, as a separate process. Switched on 3 Nov 23:31 UTC (see log). See MONZO-SETUP.md "Pot transfers". Perranporth 1st Team only.

- **In review (3 Nov)**: the match hub (Matches list, then one hub per match) is now the only Match Centre. The separate "Match Centre" menu item is gone; opening `match-centre.html` on its own sends you to the hub's Match tab (or the Matches list). `match-centre.html` stays because it powers the hub's Match tab. Saved menu orders that had "Match Centre" now place Matches there.

- **In review (5 Nov)**: Squad announcement message on the Availability page (Pick squad, then Squad announcement). Separate from Share squad: your note at the top, match info plus kit colour, the ticked squad, a shout and the Monzo subs link from the Subs Tracker. Kit colour is remembered per team, note and shout per fixture, on that device only. Also fixes reserve players being left out of Share squad. Page change only, no database change. Any team with availability (Perranporth 1st Team first).

## Teams using the app

- Perranporth 1st Team: Saturdays (next: Falmouth United away, Sat 10 Oct, 2:30pm).
- Dynamos Girls U10: not using the app yet. Adam is trialling it before handing it to the coaches. Player Portal stays off. Kick-off times are confirmed week by week and edited on the Fixtures page. Palm Beach is a demo fixture kept for final testing.
- Harbour Athletic FC: demo club. Use its Coastline Athletic fixture for testing.
- No matchday freeze (removed 2 Oct at Adam's request). If something breaks mid-match, roll back in Vercel.

## Live changes log (with rollback)

| Date | Change | Who | Rollback |
|---|---|---|---|
| 2 Oct 2026 | Disabled "Hourly production release" workflow (Football-PA-Core-Web) | Adam | Re-enable in Actions tab |
| 2 Oct 2026 | Disabled "Sync Perranporth app" workflow (Football-PA website repo) | Adam | Re-enable in Actions tab |
| 2 Oct 2026 | Release gate merged to `main` (PR #16); Vercel redeployed, app unchanged | Adam | Vercel Instant Rollback |
| 3 Oct 2026 | First release via Release button: save fix live | Adam | Tag `prod-2026-10-03` / Vercel Instant Rollback |
| 4 Oct 2026 | Migration `team_invite_links` applied (new table + 4 functions, additive) | Claude, approved by Adam | Drop the table and the four `*team_invite_link*` functions |
| 4 Oct 2026 | Edge function `team-invite-link-signup` deployed (verify_jwt off; the invite token is the check) | Claude, approved by Adam | Delete the function in Supabase |
| 4 Oct 2026 | Dynamos: deleted 5 demo fixtures (Demo United, Test Town, Sample City, Trial Athletic, Practice Rovers) and their events/subs; Falmouth 20 Sep set to completed, 1-10 | Claude, approved by Adam | None for the deletes (demo data); Falmouth score editable on Fixtures page |
| 9 Oct 2026 | Stage 2 database extraction: baseline_schema.sql created (37 tables, 240+ columns); RLS/functions/grants migration skeletons; SUPABASE_SCHEMA.md documentation | Claude | None yet (migrations are skeletons, pending function extraction) |
| 3 Nov 2026 | Monzo: migration `monzo_short_name_match` applied, `monzo-webhook` v2 deployed; connection moved to current account `acc_00009V8Q…` (first id was a closed prepaid account) | ChatGPT, approved by Adam | Re-run previous `record_monzo_payment`; point connection back |
| 3 Nov 2026 | Monzo: migrations `monzo_auto_apply` (trigger marks games paid, method 'Monzo') and `monzo_player_link_reference` applied; Dan Gilbert £3 auto-paid Porthleven 2nd | ChatGPT, approved by Adam | Rollbacks in each migration header; "Undo paid" on the Subs Tracker |
| 4 Nov 2026 | Monzo pot transfers within a minute: migration `monzo_pot_retry_backoff` applied; `monzo-pot-transfer` v5 deployed; `hold_minutes` = 0; cron `monzo-pot-transfer` every minute | ChatGPT, approved by Adam | `update monzo_connections set hold_minutes = 30`; `cron.alter_job(..., schedule := '*/10 * * * *')`; redeploy v4 |
| 3 Nov 2026 | Monzo: migration `monzo_pot_transfer_label` applied; `monzo-pot-transfer` v4 deployed (adds a note with the player's name to each pot transfer, best effort) | ChatGPT, approved by Adam | Redeploy previous worker; drop the function |
| 3 Nov 2026 | Monzo: first pot transfer completed, Dan Gilbert £3 (released from dry_run by Adam) moved to Perranporth Subs | Adam | Move £3 back in the Monzo app |
| 3 Nov 2026 | Monzo pot transfers **switched on**: pot `pot_0000AYaKwSVTQWIEKs8vrd` (Perranporth Subs), `transfers_from` 23:31 UTC, 30 min hold; pg_cron job `monzo-pot-transfer` (every 10 min, secret in Vault `monzo_worker_secret`); `MONZO_TRANSFERS_ENABLED=true` | ChatGPT + Adam, approved by Adam | Remove `MONZO_TRANSFERS_ENABLED`, or `update monzo_connections set transfers_from = null`; `select cron.unschedule('monzo-pot-transfer')`; move money back in the Monzo app |
| 3 Nov 2026 | Monzo: migration `monzo_oauth_status` applied (read-only `monzo_oauth_connections()`); `monzo-oauth` v3 deployed. Monzo login done for `acc_00009V8Q…` | ChatGPT, approved by Adam | Drop the function; redeploy previous `monzo-oauth` |
| 3 Nov 2026 | Monzo pot transfers installed, switched off: migration `monzo_pot_transfers` applied (1 existing payment got a `dry_run` row); edge functions `monzo-pot-transfer` v1 and `monzo-oauth` v1 deployed (verify_jwt off). No pot, start time, cron job or `MONZO_TRANSFERS_ENABLED` set, so no money can move | ChatGPT, approved by Adam | Delete both functions; run the rollback in the migration header |
| 3 Nov 2026 | Migration `monzo_subs_payments` applied (3 new tables + functions, additive); edge function `monzo-webhook` deployed (verify_jwt off, secret in URL); Monzo account linked to Perranporth 1st Team (`monzo_connections`) | ChatGPT, approved by Adam | Monzo Playground `DELETE /webhooks/<id>`; delete the function; run the rollback in the migration header |

## Culdrose (26 Sep) findings

- Match Centre then saved the whole match every few seconds, deleting and re-inserting all events and subs.
- Two changes were applied to the live database during the first half (14:54 clock, 15:13 event protection). The 15:13 change rejected every later save from the open Match Centre, so nothing saved from 15:13 until after the match. It also reverted the 14:54 clock change.
- On 27 Sep Match Centre was rebuilt to save each event individually (`upsert_match_event`). The old whole-match function `save_match_centre_state` still exists in the database but the current app no longer calls it.

## Known risks

1. Fixed and released (PR #17): failed saves now stay on screen marked NOT SAVED, with a banner and automatic retry.
2. The only automated check (`Core smoke checks`) searches source files for text. It does not test real behaviour. Until the browser test exists, the release requires a manual dummy match on the dev preview.
3. Database changes are not yet in the repo (Stage 2). New changes now go in `supabase/migrations/` and `supabase/functions/`.
4. A "MATCHDAY TEST - DELETE" fixture sits in Perranporth's live data.
5. The old Perranporth copy on the Football PA website is frozen at `5f475da` and its sync workflow is disabled. It uses the same live database, so it must not be used to run a match. Adam prefers its layout; bring that layout into Football PA after stabilisation.

## Plan

- Stage 1: release gate (PR #16, done), GitHub branch protection on `main` and `dev` (PR #22, in review).
- Fix: failed-save warning and retry in Match Centre (PR #17, released).
- Dynamos handover: demo fixtures deleted and Falmouth result recorded (done 4 Oct); invite-by-text for coaches (PR #19, live).
- Multi-team users have no team switcher in the menu; they switch with `index.html?team=<id>`. Candidate improvement.
- **Stage 2 database in repo** (in progress): baseline schema extracted, RLS/functions/roles migration skeletons created, SUPABASE_SCHEMA.md documentation written. Next: populate function and policy definitions, rebuild test, PR #23.
- Stage 3 Match Centre browser test, Stage 4 refactor (clock/events state machine).

## How to release

1. Run a dummy match on the dev preview with the current dev version.
2. Actions → "Manual production release" → Run workflow → paste the dev SHA → tick the rehearsal box.
3. If the live site misbehaves: Vercel → football-pa-core-web → Deployments → previous production deployment → Instant Rollback.

- **In review (13 Dec 2026):** Nine-a-side Match Centre formation fix (CC-008/009). Add 3-4-1, 2-4-2 and 4-3-1, retain existing presets, use compact 9-a-side pitch sizing and clarify that confirmed lineups must be unlocked before editing. Commit 23c70542. Static check: six presets each contain nine unique slots; 5/7/11 presets unchanged. Full smoke and owner dummy-match E2E pending. No live data or production changes.

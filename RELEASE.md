# Production release process

Football PA Core reaches the live site (footballpa.com) only through the **Manual production release** workflow
(`.github/workflows/production-release.yml`). Nothing is released automatically, and nobody merges into `main` directly.

## Before you release

1. Every change is merged into `dev` through a pull request.
2. The dev app has the latest version: Actions, **Dev preview**, latest run is green.
   Dev app: https://perranporthafcmens.github.io/Football-PA-Core-Web/
3. **Dummy match** on the dev app, on a phone, for any change that touches Match Centre: confirm a lineup, start,
   goal for, goal against, sub, card, half-time, second half, full time, reload and check everything is still there.
   Use a game that has not been played yet, and press **Reset match** afterwards. Reset match clears the match only:
   availability, squad, lineup and any voting round made during the test stay and need clearing separately.

## Release

1. GitHub, **Actions**, **Manual production release**, **Run workflow** (branch: dev).
2. **dev_sha**: the full 40-character SHA of the current `dev` head (ask Claude, or copy it from the latest commit on `dev`).
3. Tick **"I have run a dummy match on the dev preview with this exact version and it worked"**.
4. **Run workflow** and wait for the green tick.

The workflow refuses to release unless:
- the SHA is exactly the current `dev` head,
- **Core smoke checks** passed on that exact SHA,
- `main` has nothing that `dev` does not (anything merged straight into `main` must first be brought into `dev`).

Then it saves a rollback point (tag `prod-YYYY-MM-DD-HHMM`, UK time) on what was live, and moves `main` to the
tested SHA. Vercel puts `main` live within a minute or two. More than one release a day is fine.

If it goes red: open the run, click the red step and read the message (or send a screenshot to Claude).

## Database changes

Merging or releasing never changes the database. Each database change is a file in `supabase/migrations/`, which the
owner runs by hand in the Supabase SQL Editor after approving its exact text. The pull request says whether to run it
before or after the release.

## Edge Functions

Edge Functions (`supabase/functions/`) are not deployed by a release either. Redeploy the changed function in
Supabase after merging, as the pull request says.

## Rolling back

If something breaks on the live site (especially on a matchday), roll back first and investigate afterwards:
Vercel, the football-pa-core-web project, **Deployments**, choose the previous good deployment, **Instant Rollback**.
The `prod-...` tag shows which commit was live before each release.

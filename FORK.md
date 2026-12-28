# Fork notes

This is `spatie/Mailcoach`, deployed with Coolify (see `docs/coolify-deployment.md`).
Keep upstream files as they are, so that syncing upstream stays a clean merge. Put our changes
in files of our own, and list every edit to an upstream file below.

## How it stays up to date

Every update is a pull request; CI tests it and merges it when it passes, with no human step.
At build time only Alpine packages (`apk`, for PHP extensions and image tools) and npm (3-day
window, below) are resolved afresh, so Coolify's build can differ slightly from CI's.

| What | How | When (UTC) |
|---|---|---|
| Upstream (`spatie/Mailcoach` main) | `.github/workflows/auto-update.yml`, job `upstream`: merges into `auto/upstream` | daily 02:30 |
| Composer packages, indirect ones included | same workflow, job `composer` (`auto/composer-update`): `composer update` with the 3-day cooldown set in `composer.json`; a package with a security advisory gets its fix at once (`--no-cooldown`), also in its own PR (`auto/composer-security`) | daily 02:30 |
| Composer majors | job `composer-major` (`auto/major/<package>`, one PR per package): raises the constraint in `composer.json` of each direct package with a new stable major at least 3 days old that installs | daily 02:30 |
| PHP version (8.5 → 8.6 → 9.0) | job `php` (`auto/php`): moves the base image to the newest PHP tag, using a release image (`…-v5.x.y`) at least 3 days old | daily 02:30 |
| Base image digest (security rebuilds of the current PHP tag) | Dependabot (`.github/dependabot.yml`), 3-day cooldown | daily 03:00 |
| GitHub Actions, majors included | Dependabot, 3-day cooldown, one grouped PR | Mondays 03:00 |
| npm packages (no lock file) | `npm install --before` = 3 days ago, at image build | each build |

`.github/workflows/ci.yml` tests each PR merged into `main` as `main` is at that moment: it
builds the production image from `docker-compose.prod.yml`, boots web, Horizon, scheduler, MySQL and
Redis, runs the post-deployment command (which migrates an empty database), and requires
`/login` 200 and Horizon running. On a bot PR its `merge` job then pushes that exact tested
merge to `main` with the deploy key `AUTOMERGE_DEPLOY_KEY` (a repository secret for both
Actions and Dependabot), which also pushes the bot branches. `GITHUB_TOKEN` cannot do this: it
may not push workflow changes (Actions updates, or a bot branch rebuilt after one), and its
pushes start no CI. If `main` moved in the meantime, the PR is tested again, and after each
merge Auto-update rebuilds the other bot branches on the new `main`. A bot branch with a human
commit is never merged automatically, except automated migration-fix commits on `auto/*`
branches that only touch `database/migrations/` and `.github/mailcoach-migrations.sha256`.
A push to `main` deploys through Coolify's GitHub webhook. A failing update never reaches
`main`: Coolify keeps running the last good image. An external deploy monitor
alerts on failed deploys, undeployed commits, failed update or bot-PR CI runs, and update PRs
open for more than 30 hours.

A bot PR that stays open means CI failed: read its CI run. The usual causes:

- **A new PHP version or a Composer major that the app does not support yet:** nothing to do
  (it is rebuilt and tested daily and merges when it passes), or fix it on that branch and
  merge by hand. PHP 8.6 is such a case as of 2026-12-17: Laravel 12 floods it with
  deprecations and the smoke test fails.
- **Majors that need each other** are tried together (`auto/major/together`); one that cannot
  install at all only shows as a warning in the Auto-update run.
- **New Mailcoach migrations:** Mailcoach ships schema changes as stubs in
  `vendor/spatie/laravel-mailcoach/database/migrations`, which are not published on update.
  When they change, CI stops. An external automation detects the migration-check failure,
  generates an idempotent migration under `database/migrations/` (following the pattern in
  `2026_09_23_000000_update_mailcoach_tables_to_v10_5.php`), updates
  `.github/mailcoach-migrations.sha256` (`sha256sum *` in that folder), verifies the migration
  against a fresh MySQL database, pushes the commit to the `auto/*` branch under the fixed
  identity `Mailcoach migration fix <migration-fix@users.noreply.github.com>`, and re-runs CI.
  CI's `merge` job accepts commits from that identity on `auto/*` branches only if every file
  they touch is under `database/migrations/` or is `.github/mailcoach-migrations.sha256`; any
  other path or a manual upgrade step still blocks auto-merge for human review.
- **Upstream conflict:** the `upstream` job fails and names the files. Merge
  `spatie/Mailcoach` main by hand, keeping the edits listed below. If upstream changed
  `composer.json`, run `composer update` too, so that `composer.lock` matches.

The workflow never overwrites a human commit on an `auto/*` branch: that update pauses until
the branch is merged or deleted. Closing a bot PR does not stop an update; to hold a package
back, constrain it in `composer.json` without `^` (for example `"vendor/package": "1.2.*"`):
the major job only raises `^` constraints.

## Divergence from upstream

Files only we have:

- `FORK.md` (this file) and `docs/coolify-deployment.md` (Coolify setup notes, formerly our README).
- `config/mailcoach.php`: only the Mailcoach keys we set (Turnstile on the sign-up form, from
  `MAILCOACH_TURNSTILE_KEY` and `MAILCOACH_TURNSTILE_SECRET`); the package supplies the rest.
- `tests/Feature/TurnstileTest.php`.
- `Dockerfile`, `docker-compose.prod.yml`: the production image and stack Coolify builds.
  `docker-compose.yml` is a Laravel Sail file for local use.
- `.github/`: CI, auto-update, Dependabot, and the Mailcoach migration checksums.
- Deploy key "CI automerge" (repository settings) with write access, private half in the
  `AUTOMERGE_DEPLOY_KEY` secret: used only by the `merge` job of `ci.yml`.
- `composer.lock`: upstream ignores it because it is a `create-project` template; a deployed
  app needs it so that CI tests exactly what production installs. It is tracked despite the
  upstream `.gitignore` entry, which therefore needs no change.
- `database/migrations/2024_01_00_00000{1,2,3}_*`, `2026_02_17_*`, `2026_09_23_*`: the
  published Mailcoach migrations and the ones we wrote for later Mailcoach versions.
  `2024_01_00_000001` skips `users.welcome_valid_until` when it exists, so a new
  database can migrate; production ran it long before that check was added.

Upstream files we edit:

- `composer.json`: production requirements and PHP extensions, `predeploy`/`postdeploy`
  scripts (Coolify runs `composer run-script postdeploy` after each deploy), the cooldown
  policy, and `require-published-time: false` for Satis (it publishes no release times).
- `.gitignore`: tracks `database/migrations`; ignores `.phpunit.result.cache`.
- `.env.example`: `COMPOSER_AUTH` (Satis license, a build argument in Coolify) and the two
  Turnstile variables.
- `bootstrap/app.php`: `trustProxies('*')`, as the app runs behind Coolify's proxy.
- `database/migrations/0001_01_01_00000{0,2,3}_*`: `hasTable` guards, because production's
  tables were created by older migrations.

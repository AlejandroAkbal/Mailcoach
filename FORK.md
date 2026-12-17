# Fork notes

This is `spatie/Mailcoach`, deployed by Coolify (app `rockcso`) at https://mailcoach.akbal.dev.
Keep upstream files as they are, so that syncing upstream stays a clean merge. Put our changes
in files of our own, and list every edit to an upstream file below.

## How it stays up to date

| What | How | When (UTC) |
|---|---|---|
| Upstream (`spatie/Mailcoach` main) | `.github/workflows/auto-update.yml`, job `upstream`: merges into `auto/upstream` | daily 02:30 |
| Composer packages, indirect ones included | same workflow, job `composer`: `composer update` with the 3-day cooldown set in `composer.json`; a package with a security advisory gets its fix at once (`--no-cooldown`) | daily 02:30 |
| Docker base image (pinned by digest) | Dependabot (`.github/dependabot.yml`), 3-day cooldown | daily 03:00 |
| GitHub Actions | Dependabot, 3-day cooldown; merged by hand, since `GITHUB_TOKEN` may not merge workflow changes | monthly |
| npm packages (no lock file) | `npm install --before` = 3 days ago, at image build | each build |

Each update arrives as a pull request. `.github/workflows/ci.yml` builds the production image
from `docker-compose.prod.yml`, boots web, Horizon, MySQL and Redis, runs the post-deployment
command (which migrates an empty database), requires `/login` 200 and Horizon running, and
then merges the bot's PR, but only if it is up to date with `main` (otherwise it waits for
a rebase or the next daily run). A merge to `main` deploys through Coolify's GitHub webhook.
Majors (Composer constraints, PHP version, Actions majors) stay manual. The Hermes job
"Mailcoach deploy monitor" alerts on failed deploys, undeployed commits, failed update runs
and update PRs open for more than 30 hours.

Apart from Dependabot's Actions PRs (always merged by hand), a bot PR that stays open means CI
failed or the PR fell behind `main`: read its CI run. The usual causes:

- **New Mailcoach migrations:** Mailcoach ships schema changes as stubs in
  `vendor/spatie/laravel-mailcoach/database/migrations`, which are not published on update.
  When they change, CI stops. On the `auto/composer-update` branch, write a migration in
  `database/migrations` with the schema change (see
  `2026_09_23_000000_update_mailcoach_tables_to_v10_5.php`), update
  `.github/mailcoach-migrations.sha256` (`sha256sum *` in that folder), push, and merge the
  PR by hand once CI passes. The branch is then deleted and updates resume.
- **Upstream conflict:** the `upstream` job fails and names the files. Merge
  `spatie/Mailcoach` main by hand, keeping the edits listed below. If upstream changed
  `composer.json`, run `composer update` too, so that `composer.lock` matches. If upstream adds
  workflow files, the bot cannot push them (`GITHUB_TOKEN` may not change workflows): merge
  by hand, and delete upstream workflows that should not run here.

The workflow never overwrites a human commit on an `auto/*` branch: that update pauses until
the branch is merged or deleted. Closing a bot PR does not stop an update; to hold a package
back, constrain it in `composer.json` (for example `"vendor/package": "1.2.*"`).

## Divergence from upstream

Files only we have:

- `FORK.md` (this file) and `docs/coolify-deployment.md` (Coolify setup notes, formerly our README).
- `Dockerfile`, `docker-compose.prod.yml`: the production image and stack Coolify builds.
  `docker-compose.yml` is a Laravel Sail file for local use.
- `.github/`: CI, auto-update, Dependabot, and the Mailcoach migration checksums.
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
- `.env.example`: `COMPOSER_AUTH` (Satis license, a build argument in Coolify).
- `bootstrap/app.php`: `trustProxies('*')`, as the app runs behind Coolify's proxy.
- `database/migrations/0001_01_01_00000{0,2,3}_*`: `hasTable` guards, because production's
  tables were created by older migrations.
